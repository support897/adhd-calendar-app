import SwiftUI

/// ONE GOAL — its steps, sized for today, with the same
/// shared-goal link and calendar tools the real app already uses.
struct GoalDetailView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismissGoal
    @StateObject private var goalExtras = GoalExtras.shared
    @State private var confirmDeleteGoal = false
    @State private var showShare = false

    let goal: PaceGoal

    private var steps: [PaceTask] {
        (session.state?.tasks ?? [])
            .filter { $0.goalId == goal.id }
            .sorted { $0.date < $1.date }
    }

    private var progress: (total: Int, done: Int, next: PaceTask?, complete: Bool) {
        GoalPlanner.progress(goal: goal, tasks: session.state?.tasks ?? [], today: PaceState.todayString)
    }

    private var colour: Color { GoalsView.colour(for: goal) }
    private var why: String { goalExtras.value(for: goal.id)?.why ?? "" }
    private var percent: Double {
        progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0
    }

    private struct WeekGroup: Identifiable {
        var start: String
        var steps: [PaceTask]
        var id: String { start }
    }

    private var weeks: [WeekGroup] {
        var order: [String] = []
        var byWeek: [String: [PaceTask]] = [:]
        for step in steps {
            let week = step.weekStart ?? GoalPlanner.mondayOf(step.date)
            if byWeek[week] == nil { order.append(week) }
            byWeek[week, default: []].append(step)
        }
        return order.map { WeekGroup(start: $0, steps: byWeek[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                goalHero

                if let next = progress.next {
                    Text("Today's step, sized for your day")
                        .font(.paceBody(13)).fontWeight(.bold)
                        .foregroundStyle(theme.secondaryOnBackground)
                        .textCase(.uppercase)
                        .padding(.top, 2)
                    GoalStepSizer(goal: goal, step: next)
                }

                if steps.isEmpty {
                    Text("Nothing here yet")
                        .font(.paceBody(16)).foregroundStyle(theme.secondaryOnBackground)
                }

                ForEach(weeks) { week in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(weekTitle(week.start))
                            .font(.paceBody(12)).fontWeight(.bold)
                            .foregroundStyle(theme.secondaryOnBackground)
                            .textCase(.uppercase)
                        ForEach(week.steps) { step in stepRow(step) }
                    }
                    .padding(.top, 4)
                }

                NavigationLink {
                    CalendarView(goalFilter: goal.id, goalName: goal.shortName)
                } label: {
                    Label("Calendar", systemImage: "calendar")
                        .font(.paceBody(15)).fontWeight(.semibold)
                        .foregroundStyle(theme.accentOnBackground)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(PaceColor.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("goal.openCalendar")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(ThemedBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showShare = true } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("goal.share")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { session.archiveGoal(goal.id); dismissGoal() } label: {
                        Label("Archive goal", systemImage: "archivebox")
                    }
                    Button(role: .destructive) { confirmDeleteGoal = true } label: {
                        Label("Delete goal", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityIdentifier("goal.menu")
            }
        }
        .sheet(isPresented: $showShare) { ShareGoalView(goal: goal, steps: steps) }
        .confirmationDialog("Delete this goal and its steps?", isPresented: $confirmDeleteGoal) {
            Button("Delete", role: .destructive) {
                session.deleteGoal(goal.id)
                dismissGoal()
            }
        }
        .task(id: session.userID) {
            if let uid = session.userID { await goalExtras.load(uid: uid) }
            else { goalExtras.reset() }
        }
        .accessibilityIdentifier("goal.detail")
    }

    private var goalHero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                GoalProgressRing(progress: percent, size: 76, colour: colour,
                                 onColourBackground: true)
                    .accessibilityIdentifier("goal.percent")
                VStack(alignment: .leading, spacing: 4) {
                    Text(goal.title)
                        .font(.paceHeading(21)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.white)
                    Text("\(progress.done) of \(steps.count) steps · \(dueLabel)")
                        .font(.paceBody(12)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.white.opacity(0.9))
                }
                Spacer(minLength: 0)
            }
            if !why.isEmpty {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "heart.fill").font(.system(size: 12))
                    Text(why).font(.paceBody(12)).fontWeight(.semibold)
                }
                .foregroundStyle(PaceColor.white)
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            progressTrack
        }
        .padding(16)
        .background(LinearGradient(colors: [colour, colour.opacity(0.72)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .accessibilityIdentifier("goal.title")
    }

    private var progressTrack: some View {
        VStack(spacing: 5) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.28))
                    Capsule().fill(PaceColor.white)
                        .frame(width: geometry.size.width * CGFloat(percent))
                }
            }
            .frame(height: 5)
            HStack(spacing: 0) {
                ForEach(steps.indices, id: \.self) { index in
                    Circle()
                        .fill(steps[index].status == "done" ? PaceColor.white : Color.white.opacity(0.55))
                        .frame(width: steps[index].status == "done" ? 8 : 6,
                               height: steps[index].status == "done" ? 8 : 6)
                    if index < steps.count - 1 { Spacer(minLength: 0) }
                }
            }
        }
        .padding(.top, 1)
    }

    private var dueLabel: String {
        guard let key = goal.end, let date = PaceState.date(fromKey: key) else { return "No date" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_AU")
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }

    private func stepRow(_ step: PaceTask) -> some View {
        let mood = PaceMood(feeling: session.state?.feelings[PaceState.todayString])
        return HStack(alignment: .top, spacing: 9) {
            Button {
                session.setTaskDone(taskId: step.id, dayKey: step.date, done: step.status != "done")
            } label: {
                Image(systemName: step.status == "done" ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(step.status == "done" ? PaceColor.green : PaceColor.waterDeep)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 40)
            .accessibilityIdentifier("goal.tick.\(step.id)")

            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(.paceBody(13)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                    .strikethrough(step.status == "done")
                Text("\(dateLabel(step.date)) · \(Int(step.durationMin.rounded())) min")
                    .font(.paceBody(11)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.softInk)
                if mood == .bad && step.status != "done", let smallest = step.minVersion {
                    Text("Smallest: \(smallest)")
                        .font(.paceBody(11)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.waterDeep)
                }
            }
            Spacer(minLength: 0)
            Button { addStepToToday(step, mood: mood) } label: {
                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(PaceColor.waterDeep)
                    .frame(width: 38, height: 38)
                    .background(PaceColor.white)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add step to today")
            .accessibilityIdentifier("goal.addToday.\(step.id)")
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(step.status == "done" ? 0.6 : 1)
    }

    private func addStepToToday(_ step: PaceTask, mood: PaceMood) {
        let regular = max(1, Int(step.durationMin.rounded()))
        let size = PaceEngine.size(regular, mood: mood)
        let real = PaceEngine.realMinutes(size)
        let title: String
        switch mood {
        case .bad: title = step.minVersion ?? "Just open it"
        case .ok: title = step.title
        case .great: title = step.fullVersion ?? "A big step"
        }
        let category = goal.category ?? "other"
        var task = PaceTaskFactory.make(title: title, date: PaceState.todayString, time: nil,
                                        durationMin: real, category: category,
                                        color: GoalsView.categoryColours[category] ?? "#5B6BD5",
                                        source: "goal-step")
        task["icon"] = goal.icon ?? GoalsView.symbol(for: category)
        task["goalSourceId"] = goal.id
        task["goalSourceStepId"] = step.id
        task["sizeMood"] = mood.rawValue
        task["sizeMinutes"] = size
        session.addTask(task)
    }

    private func dateLabel(_ key: String) -> String {
        if key == PaceState.todayString { return "Today" }
        if key == GoalPlanner.addDays(PaceState.todayString, 1) { return "Tomorrow" }
        guard let date = PaceState.date(fromKey: key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_AU")
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
    }

    private func weekTitle(_ key: String) -> String {
        guard let date = PaceState.date(fromKey: key) else { return "Week of \(key)" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_AU")
        formatter.dateFormat = "'Week of' d MMM"
        return formatter.string(from: date)
    }
}
