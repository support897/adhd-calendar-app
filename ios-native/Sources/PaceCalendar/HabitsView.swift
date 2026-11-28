import SwiftUI

/// HABITS — designed icons, a large daily tick, seven day
/// dots, and a streak counted by PaceEngine with one shield.
/// The tick writes habits[i].days[today] through the ruled
/// door. Steps use the live Pace estimate.
struct HabitsView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var extras: ExtrasStore
    @State private var draft: String = ""
    @State private var showAdd = false
    @State private var showWizard = false
    @State private var bump = 0

    private var todayKey: String { PaceState.todayString }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let state = session.state {
                    let doneToday = state.habits.filter { $0.days[todayKey] == true }.count
                    let values: [Double] = (0..<7).map { offset in
                        let key = HabitsView.addDays(todayKey, offset - 6)
                        let done = state.habits.filter { $0.days[key] == true }.count
                        return Double(done) / Double(max(state.habits.count, 1))
                    }
                    HeroCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image("SkipFront")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 42, height: 42)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(doneToday) of \(state.habits.count) today")
                                        .font(.paceHeading(20))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(PaceColor.white)
                                    Text("Showing up counts")
                                        .font(.paceBody(13))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(PaceColor.white)
                                }
                                Spacer(minLength: 0)
                            }
                            WeekBars(values: values, labels: HabitExtras.weekLabels(today: todayKey), height: 36)
                            HStack(spacing: 6) {
                                Image(systemName: "shield.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(PaceColor.waterLight)
                                Text("Never miss twice")
                                    .font(.paceBody(12))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(PaceColor.white)
                            }
                        }
                    }
                    .accessibilityIdentifier("habits.hero")

                    if state.habits.isEmpty {
                        Text("Nothing here yet")
                            .font(.paceBody(15))
                            .foregroundStyle(theme.secondaryOnBackground)
                            .padding(.vertical, 4)
                    }
                    ForEach(state.habits) { habit in
                        habitCard(habit, state: state)
                    }
                }

                if showAdd {
                    HStack(spacing: 10) {
                        TextField("Name", text: $draft)
                            .font(.paceBody(16))
                            .foregroundStyle(PaceColor.pine)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(PaceColor.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(PaceColor.waterMid, lineWidth: 1))
                            .accessibilityIdentifier("habits.nameField")
                        Button("Add") {
                            let name = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !name.isEmpty else { return }
                            draft = ""
                            showAdd = false
                            session.addHabit(name: name)
                        }
                        .font(.paceBody(16))
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.accentOnBackground)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("habits.addSave")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .background(ThemedBackground())
        .navigationTitle("Habits")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showWizard = true
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .accessibilityIdentifier("habits.add")
            }
        }
        .sheet(isPresented: $showWizard) {
            NavigationStack { HabitWizard() }
        }
        .accessibilityIdentifier("habits.list")
    }

    private func habitCard(_ habit: PaceHabit, state: PaceState) -> some View {
        let ticked = habit.days[todayKey] == true
        let week = HabitExtras.week(days: habit.days, today: todayKey)
        let streak = PaceEngine.streak(week, shield: true)
        let guess = HabitExtras.guessMinutes(for: habit, tasks: state.tasks)
        let mood = PaceMood(feeling: state.feelings[todayKey])

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol(for: habit.icon))
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(PaceColor.pine)
                    .frame(width: 46, height: 46)
                    .background(PaceColor.sage)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(habit.name)
                        .font(.paceBody(16))
                        .fontWeight(.bold)
                        .foregroundStyle(theme.inkOnCard)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        HabitScheduleChip(habit: habit)
                        if let category = CategoryStore.find(habit.cat) {
                            Text(category.label)
                                .font(.paceBody(11))
                                .fontWeight(.semibold)
                                .foregroundStyle(PaceColor.pine)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(PaceColor.waterLight.opacity(0.35))
                                .clipShape(Capsule())
                        }
                        if habit.remind, let time = habit.times.first {
                            HStack(spacing: 4) {
                                Image(systemName: "bell.fill")
                                Text(time)
                            }
                            .font(.paceBody(10))
                            .foregroundStyle(PaceColor.softInk)
                        }
                    }
                    .accessibilityIdentifier("habits.meta.\(habit.id)")
                }
                Spacer(minLength: 2)
                tickButton(habit, ticked: ticked)
            }

            HStack(spacing: 7) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PaceColor.green)
                    .accessibilityHidden(true)
                Text("\(streak) in a row")
                    .font(.paceBody(13))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.secondaryOnCard)
                Spacer(minLength: 4)
                HabitDotRow(week: week)
            }

            HabitStepPicker(habit: habit, guess: guess, mood: mood) { selected, minutes in
                addHabitStep(habit, mood: selected, minutes: minutes)
            }
        }
        .padding(14)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(PaceColor.waterMid, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("habits.row.\(habit.id)")
    }

    private func tickButton(_ habit: PaceHabit, ticked: Bool) -> some View {
        Button {
            toggleHabit(habit, ticked: ticked)
        } label: {
            ZStack {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 42, weight: .regular))
                    .foregroundStyle(ticked ? PaceColor.green : PaceColor.waterMid)
                if habit.freq == "perday", habit.perDay > 1, !ticked {
                    Text("\(UserDefaults.standard.integer(forKey: "pace.hcount.\(habit.id).\(todayKey)"))/\(habit.perDay)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(PaceColor.pine)
                        .id(bump)
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(minWidth: 48, minHeight: 48)
        .accessibilityLabel(ticked ? "Completed" : "Mark done")
        .accessibilityIdentifier("habits.tick.\(habit.id)")
    }

    private func toggleHabit(_ habit: PaceHabit, ticked: Bool) {
        if habit.freq == "perday", habit.perDay > 1 {
            let key = "pace.hcount.\(habit.id).\(todayKey)"
            let count = UserDefaults.standard.integer(forKey: key)
            if ticked {
                UserDefaults.standard.set(0, forKey: key)
                session.setHabitDay(habitId: habit.id, dayKey: todayKey, on: false)
                return
            }
            UserDefaults.standard.set(count + 1, forKey: key)
            bump += 1
            if count + 1 < habit.perDay { return }
        } else if ticked {
            session.setHabitDay(habitId: habit.id, dayKey: todayKey, on: false)
            return
        }

        session.setHabitDay(habitId: habit.id, dayKey: todayKey, on: true)
        var updatedDays = habit.days
        updatedDays[todayKey] = true
        if Streak.milestones.contains(HabitExtras.streak(days: updatedDays, today: todayKey)) {
            extras.celebrate()
        }
    }

    private func addHabitStep(_ habit: PaceHabit, mood: PaceMood, minutes: Int) {
        let title: String
        if mood == .bad, !habit.tiny.isEmpty {
            title = habit.tiny
        } else if mood == .ok, !habit.plan.isEmpty {
            title = habit.plan
        } else {
            title = habit.name
        }
        var task = PaceTaskFactory.make(title: title, date: todayKey, time: nil,
                                        durationMin: max(minutes, 1),
                                        category: habit.cat.isEmpty ? "other" : habit.cat,
                                        color: habit.color, source: "habit")
        task["habitId"] = habit.id
        task["icon"] = Self.symbol(for: habit.icon)
        session.addTask(task)
    }

    /// HABIT_ICONS of record -> designed SF Symbols.
    static func symbol(for key: String) -> String {
        switch key {
        case "drop": return "drop.fill"
        case "sun": return "sun.max.fill"
        case "moon": return "moon.fill"
        case "heart": return "heart.fill"
        case "book": return "book.fill"
        case "coffee": return "cup.and.saucer.fill"
        case "music": return "music.note"
        case "zap": return "bolt.fill"
        case "smile": return "face.smiling"
        case "wind": return "wind"
        case "activity": return "waveform.path.ecg"
        default: return (key.isEmpty || key == "star") ? "star.fill" : key
        }
    }

    static func addDays(_ key: String, _ n: Int) -> String {
        guard let date = PaceState.date(fromKey: key),
              let shifted = Calendar.current.date(byAdding: .day, value: n, to: date) else { return key }
        return PaceState.dayKey(for: shifted)
    }
}
