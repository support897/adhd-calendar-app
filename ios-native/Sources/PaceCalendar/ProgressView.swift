import SwiftUI

/// PROGRESS — a seven-day picture, today's pace ring, and
/// goal rings. Completion stays tied to the real adapted plan.
struct ProgressView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let state = session.state {
                    let today = PaceState.todayString
                    let adapted = DayAdapter.adaptDay(on: today, state: state)
                    let score = DayAdapter.dayScore(adapted)
                    let week = weekDots(state)

                    PaceCard {
                        WeekPicture(title: "You showed up",
                                    days: week.map { $0.done },
                                    labels: HabitExtras.weekLabels(today: today))
                    }
                    .accessibilityIdentifier("progress.week")

                    HStack(spacing: 18) {
                        ZStack {
                            RingMeter(progress: score, size: 96, line: 10)
                            Image("Mark")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 34, height: 34)
                                .opacity(0.9)
                        }
                        .accessibilityIdentifier("progress.ring")

                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(adapted.done.count) done today")
                                .font(.paceHeading(20))
                                .fontWeight(.semibold)
                                .foregroundStyle(theme.inkOnCard)
                                .accessibilityIdentifier("progress.line")
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PaceColor.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(PaceColor.waterMid, lineWidth: 1))

                    if !state.goals.isEmpty {
                        Text("Goals")
                            .font(.paceHeading(21))
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.inkOnBackground)
                            .padding(.top, 2)
                        ForEach(state.goals) { goal in
                            goalRing(goal, state: state, today: today)
                        }
                    }
                } else {
                    Text("Nothing here yet")
                        .font(.paceBody(16))
                        .foregroundStyle(theme.secondaryOnBackground)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .background(ThemedBackground())
        .navigationTitle("Progress")
        .accessibilityIdentifier("progress.screen")
    }

    private func goalRing(_ goal: PaceGoal, state: PaceState, today: String) -> some View {
        let progress = GoalPlanner.progress(goal: goal, tasks: state.tasks, today: today)
        let fraction = progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0
        let tint = HabitExtras.color(for: CategoryStore.find(goal.category)?.colour)
        return HStack(spacing: 12) {
            RingMeter(progress: fraction, size: 50, line: 5, fill: tint)
                .accessibilityLabel("\(progress.done) of \(progress.total) goal steps")
            VStack(alignment: .leading, spacing: 3) {
                Text(goal.shortName)
                    .font(.paceBody(15))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.inkOnCard)
                    .lineLimit(1)
                if progress.complete {
                    Text("All done")
                        .font(.paceBody(12))
                        .foregroundStyle(theme.secondaryOnCard)
                } else if let next = progress.next {
                    Text(next.title)
                        .font(.paceBody(12))
                        .foregroundStyle(theme.secondaryOnCard)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Text("\(progress.done)/\(progress.total)")
                .font(.paceBody(13))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.waterDeep)
        }
        .padding(14)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(tint.opacity(0.55), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress.goal.\(goal.id)")
    }

    /// Seven days ending today: a dot is filled when anything
    /// stands done that day (a done task, a doneDates day, or
    /// a ticked habit).
    private func weekDots(_ state: PaceState) -> [(key: String, done: Bool)] {
        (0..<7).reversed().map { back in
            let key = HabitsView.addDays(PaceState.todayString, -back)
            let taskDone = state.tasks.contains {
                ($0.status == "done" && ($0.doneOn == key || $0.date == key)) || $0.doneDates.contains(key)
            }
            let habitDone = state.habits.contains { $0.days[key] == true }
            return (key, taskDone || habitDone)
        }
    }
}
