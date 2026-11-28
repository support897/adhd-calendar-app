import SwiftUI

enum HabitExtras {
    static func week(days: [String: Bool], today: String) -> [Bool] {
        (0..<7).map { offset in
            days[HabitsView.addDays(today, offset - 6)] == true
        }
    }

    static func streak(days: [String: Bool], today: String) -> Int {
        PaceEngine.streak(week(days: days, today: today), shield: true)
    }

    static func weekLabels(today: String) -> [String] {
        (0..<7).map { offset in
            let key = HabitsView.addDays(today, offset - 6)
            guard let date = PaceState.date(fromKey: key) else { return "" }
            return date.formatted(.dateTime.weekday(.narrow))
        }
    }

    static func guessMinutes(for habit: PaceHabit, tasks: [PaceTask]) -> Int {
        if let recent = tasks.last(where: { $0.habitId == habit.id }) {
            return max(Int(recent.durationMin.rounded()), 1)
        }
        return 10
    }

    static func color(for hex: String?) -> Color {
        guard let key = hex?.uppercased() else { return PaceColor.steady }
        switch key {
        case "#21392E": return PaceColor.pine
        case "#35704E": return PaceColor.green
        case "#8CC5B0": return PaceColor.steady
        case "#8B99E4": return PaceColor.steady
        case "#AEB8EC": return PaceColor.waterLight
        default: return PaceColor.steady
        }
    }
}

struct WeekPicture: View {
    let title: String
    let days: [Bool]
    let labels: [String]

    private var showedUp: Int { days.filter { $0 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.paceHeading(19))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.pine)
                Spacer(minLength: 8)
                Text("\(showedUp)/7")
                    .font(.paceHeading(25))
                    .fontWeight(.bold)
                    .foregroundStyle(PaceColor.waterDeep)
            }
            HStack(spacing: 4) {
                ForEach(0..<min(7, min(days.count, labels.count)), id: \.self) { index in
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(days[index] ? PaceColor.green : PaceColor.porcelain)
                            Circle()
                                .stroke(index == days.count - 1 ? PaceColor.waterMid : PaceColor.lineMist,
                                        lineWidth: index == days.count - 1 ? 2 : 1)
                            if days[index] {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(PaceColor.white)
                            }
                        }
                        .frame(width: 28, height: 28)
                        Text(labels[index])
                            .font(.paceBody(10))
                            .fontWeight(.semibold)
                            .foregroundStyle(PaceColor.softInk)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(showedUp) of 7 days")
    }
}

struct HabitDotRow: View {
    let week: [Bool]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(7, week.count), id: \.self) { index in
                Circle()
                    .fill(week[index] ? PaceColor.green : PaceColor.porcelain)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(week[index] ? Color.clear : PaceColor.waterMid, lineWidth: 1))
            }
        }
        .accessibilityLabel("\(week.filter { $0 }.count) of 7 days shown")
    }
}

struct HabitScheduleChip: View {
    let habit: PaceHabit
    @State private var revision = 0

    private var rule: (kind: String, count: Int) { HabitRule.get(habit.id) }

    private var label: String {
        guard UserDefaults.standard.string(forKey: "pace.habitRule.\(habit.id)") != nil else {
            return habit.freqLabel
        }
        switch rule.kind {
        case "weekly": return "\(rule.count) / week"
        case "monthly": return "\(rule.count) / month"
        default: return "Every day"
        }
    }

    var body: some View {
        Menu {
            Button("Every day") { set(kind: "daily", count: 1) }
            ForEach([2, 3, 4, 5], id: \.self) { count in
                Button("\(count) times a week") { set(kind: "weekly", count: count) }
            }
            ForEach([4, 8, 12], id: \.self) { count in
                Button("\(count) times a month") { set(kind: "monthly", count: count) }
            }
        } label: {
            Text(label)
                .font(.paceBody(11))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(PaceColor.waterLight.opacity(0.35))
                .clipShape(Capsule())
        }
        .id(revision)
        .accessibilityIdentifier("habits.rule.\(habit.id)")
    }

    private func set(kind: String, count: Int) {
        HabitRule.set(habit.id, kind: kind, count: count)
        revision += 1
    }
}

struct HabitStepPicker: View {
    let habit: PaceHabit
    let guess: Int
    let mood: PaceMood
    let onToday: (PaceMood, Int) -> Void
    @State private var selected: PaceMood

    init(habit: PaceHabit, guess: Int, mood: PaceMood, onToday: @escaping (PaceMood, Int) -> Void) {
        self.habit = habit
        self.guess = max(guess, 1)
        self.mood = mood
        self.onToday = onToday
        _selected = State(initialValue: mood)
    }

    private var sizes: (bad: Int, ok: Int, great: Int) {
        PaceEngine.taskSizes(guess: guess)
    }

    private var selectedGuess: Int {
        switch selected {
        case .bad: return sizes.bad
        case .ok: return guess
        case .great: return max(1, Int((Double(sizes.great) / PaceEngine.rt).rounded()))
        }
    }

    private var selectedEstimate: Int {
        switch selected {
        case .bad: return PaceEngine.paceMinutes(guess: sizes.bad)
        case .ok: return sizes.ok
        case .great: return sizes.great
        }
    }

    private var selectedDescription: String {
        switch selected {
        case .bad: return habit.tiny.isEmpty ? habit.name : habit.tiny
        case .ok: return habit.plan.isEmpty ? habit.name : habit.plan
        case .great: return habit.name
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                stepButton(.bad, title: "Short", minutes: sizes.bad)
                stepButton(.ok, title: "Regular", minutes: guess)
                stepButton(.great, title: "Big", minutes: selectedBigGuess)
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedDescription)
                        .font(.paceBody(12))
                        .fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                        .lineLimit(1)
                    Text("You'd guess \(selectedGuess) min · Pace thinks \(selectedEstimate) min")
                        .font(.paceBody(10))
                        .fontWeight(.semibold)
                        .foregroundStyle(PaceColor.softInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .accessibilityIdentifier("habits.estimate.\(habit.id)")
                }
                Spacer(minLength: 2)
                Button("Today") { onToday(selected, selectedEstimate) }
                    .font(.paceBody(12))
                    .fontWeight(.bold)
                    .foregroundStyle(PaceColor.white)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .background(PaceColor.pine)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("habits.addToday.\(habit.id)")
            }
        }
        .onChange(of: mood) { _, newMood in selected = newMood }
    }

    private var selectedBigGuess: Int {
        max(1, Int((Double(sizes.great) / PaceEngine.rt).rounded()))
    }

    private func stepButton(_ mood: PaceMood, title: String, minutes: Int) -> some View {
        let chosen = selected == mood
        return Button { selected = mood } label: {
            VStack(spacing: 2) {
                Image(systemName: stepIcon(mood))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PaceColor.pine)
                Text(title)
                    .font(.paceBody(10))
                    .fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                Text("\(minutes)m")
                    .font(.paceBody(10))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.pine)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .background(chosen ? moodFill(mood) : PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(chosen ? PaceColor.waterMid : PaceColor.lineMist, lineWidth: chosen ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("habits.step.\(habit.id).\(mood.rawValue)")
    }

    private func stepIcon(_ mood: PaceMood) -> String {
        switch mood {
        case .bad: return "cloud.fill"
        case .ok: return "sun.haze.fill"
        case .great: return "sun.max.fill"
        }
    }

    private func moodFill(_ mood: PaceMood) -> Color {
        switch mood {
        case .bad: return PaceColor.sage
        case .ok: return PaceColor.waterLight
        case .great: return PaceColor.steady
        }
    }
}
