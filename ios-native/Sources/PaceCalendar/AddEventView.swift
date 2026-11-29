import SwiftUI

/// ADD EVENT — Pace's own sheet (named in the EventKit skill
/// pick: NOT EKEventEditViewController). Calm and short:
/// a title, a day, a time if it has one, a length, Save.
/// The save appends one task in the shipped shape through
/// the ruled write door, then the Apple Calendar mirror
/// re-syncs. Text budget: 10 app words (Title · Day · Time ·
/// Length · Save · Cancel = 6).
struct AddEventView: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss

    let dayKey: String

    @State private var sentence: String = ""
    @FocusState private var sentenceFocus: Bool
    @State private var date: Date
    @State private var hasTime: Bool = false
    @State private var time: Date
    @State private var durationMin: Int = 15
    @State private var customDuration = false
    @State private var customDurationText = "15"
    @State private var cantMove: Bool = false
    @State private var leaveByAlert = false
    @State private var reminderOn = true
    @State private var smallest: String = ""
    @State private var biggest: String = ""
    @State private var categoryID = "general"
    @State private var repeatPreset: RepeatKit.Preset = .daily
    @State private var customRepeat = RepeatKit.CustomRule()
    @State private var kind: String = "task"

    private let weekDays: [(Int, String)] = [(1, "M"), (2, "T"), (3, "W"), (4, "T"), (5, "F"), (6, "S"), (0, "S")]

    init(dayKey: String) {
        self.dayKey = dayKey
        let day = PaceState.date(fromKey: dayKey) ?? Date()
        _date = State(initialValue: day)
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = 9
        comps.minute = 0
        _time = State(initialValue: Calendar.current.date(from: comps) ?? day)
        var repeatValue = RepeatKit.CustomRule()
        repeatValue.endDate = dayKey
        _customRepeat = State(initialValue: repeatValue)
    }

    private var parsed: QuickParse.Parsed? { QuickParse.parse(sentence, baseKey: dayKey) }
    private var taskTitle: String {
        parsed?.title ?? sentence.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var reminderMinutes: Int {
        let saved = session.state?.settings.notifSetup ?? 5
        return [5, 10, 15, 30].contains(saved) ? saved : 5
    }
    private var repeatEndDateBinding: Binding<Date> {
        Binding(
            get: { PaceState.date(fromKey: customRepeat.endDate) ?? Date() },
            set: { customRepeat.endDate = PaceState.dayKey(for: $0) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    kindPicker
                    if kind == "task" { taskForm } else { legacyForm }
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(ThemedBackground())
            .navigationTitle(kind == "task" ? "New task" : "Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    Text("Add to my day")
                        .font(.paceBody(15)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(PaceColor.waterDeep)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(taskTitle.isEmpty)
                .opacity(taskTitle.isEmpty ? 0.55 : 1)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(ThemedBackground())
                .accessibilityIdentifier("addEvent.save")
            }
            .onChange(of: sentence) { _, value in applySentence(value) }
            .onChange(of: hasTime) { _, enabled in
                if enabled { leaveByAlert = true }
                else { leaveByAlert = false }
            }
        }
    }

    private var kindPicker: some View {
        Picker("Kind", selection: $kind) {
            Text("Task").tag("task")
            Text("Habit").tag("habit")
            Text("Goal").tag("goal")
            Text("Event").tag("event")
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("addEvent.kind")
    }

    private var taskForm: some View {
        VStack(spacing: 12) {
            sentenceCard
            categoryCard
            whenCard
            durationCard
            repeatCard
            reminderCard
            optionsCard
        }
    }

    private var legacyForm: some View {
        VStack(spacing: 12) {
            PaceCard {
                TextField("Title", text: $sentence, axis: .vertical)
                    .font(.paceBody(17))
                    .accessibilityIdentifier("addEvent.title")
            }
            whenCard
            durationCard
            optionsCard
        }
    }

    private var sentenceCard: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Pick up parcel tomorrow 4pm for 15 min", text: $sentence, axis: .vertical)
                    .focused($sentenceFocus)
                    .font(.paceBody(16))
                    .lineLimit(2...4)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityIdentifier("addEvent.title")
                if let parsed {
                    Divider().overlay(PaceColor.lineMist)
                    Text(parsed.title)
                        .font(.paceBody(14)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                        .accessibilityIdentifier("addEvent.parsedTitle")
                    HStack(spacing: 6) {
                        previewPill(dayLabel(parsed.date))
                        previewPill(parsed.time ?? "Any time")
                        previewPill("\(parsed.durationMin) min")
                    }
                    .accessibilityIdentifier("addEvent.parsePreview")
                }
            }
        }
    }

    private var categoryCard: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Category").font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)], spacing: 6) {
                    ForEach(CategoryKit.categories) { category in
                        let selected = categoryID == category.id
                        Button { categoryID = category.id } label: {
                            Text(category.label)
                                .font(.paceBody(12)).fontWeight(.bold)
                                .foregroundStyle(selected ? PaceColor.white : category.color)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(selected ? category.color : category.color.opacity(0.12))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(category.color, lineWidth: selected ? 0 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("addEvent.category.\(category.id)")
                    }
                }
            }
        }
    }

    private var whenCard: some View {
        PaceCard {
            VStack(spacing: 6) {
                DatePicker("Day", selection: $date, displayedComponents: .date)
                    .font(.paceBody(15)).accessibilityIdentifier("addEvent.day")
                Toggle("Time", isOn: $hasTime)
                    .font(.paceBody(15)).tint(PaceColor.stillWater)
                    .accessibilityIdentifier("addEvent.hasTime")
                if hasTime {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        .font(.paceBody(15)).accessibilityIdentifier("addEvent.time")
                }
            }
        }
    }

    private var durationCard: some View {
        let sizes = PaceEngine.taskSizes(guess: durationMin)
        return PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("How long").font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                HStack(spacing: 6) {
                    ForEach([5, 15, 30, 60], id: \.self) { value in durationChip(value) }
                    Button("Custom") {
                        customDuration = true
                        customDurationText = String(durationMin)
                    }
                    .font(.paceBody(11)).fontWeight(.bold)
                    .foregroundStyle(customDuration ? PaceColor.white : PaceColor.pine)
                    .padding(.horizontal, 9).padding(.vertical, 7)
                    .background(customDuration ? PaceColor.waterDeep : PaceColor.porcelain)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("addEvent.duration.custom")
                }
                if customDuration {
                    TextField("Minutes", text: $customDurationText)
                        .keyboardType(.numberPad)
                        .font(.paceBody(15))
                        .accessibilityIdentifier("addEvent.length")
                        .onChange(of: customDurationText) { _, value in
                            if let minutes = Int(value) { durationMin = min(480, max(5, minutes)) }
                        }
                }
                Text("Day size").font(.paceBody(13)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                HStack(spacing: 6) {
                    sizePill("Bad", minutes: sizes.bad)
                    sizePill("Ok", minutes: sizes.ok)
                    sizePill("Great", minutes: sizes.great)
                }
                .accessibilityIdentifier("addEvent.daySizes")
            }
        }
    }

    private var repeatCard: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Repeat").font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 6)], spacing: 6) {
                    ForEach(RepeatKit.Preset.allCases) { preset in
                        let selected = repeatPreset == preset
                        Button { repeatPreset = preset } label: {
                            Text(preset.title)
                                .font(.paceBody(12)).fontWeight(.bold)
                                .foregroundStyle(selected ? PaceColor.white : PaceColor.pine)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(selected ? PaceColor.waterDeep : PaceColor.porcelain)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("addEvent.repeat.\(preset.rawValue)")
                    }
                }
                if repeatPreset == .custom { customRepeatEditor }
            }
        }
    }

    private var customRepeatEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Stepper("Every \(customRepeat.interval)", value: $customRepeat.interval, in: 1...30)
                .font(.paceBody(13))
            Picker("Unit", selection: $customRepeat.unit) {
                ForEach(RepeatKit.Unit.allCases) { unit in Text(unit.rawValue.capitalized).tag(unit) }
            }
            .pickerStyle(.segmented)
            if customRepeat.unit == .weeks { weekdayPicker }
            Picker("Ends", selection: $customRepeat.end) {
                ForEach(RepeatKit.End.allCases) { end in Text(end.title).tag(end) }
            }
            .pickerStyle(.segmented)
            if customRepeat.end == .onDate {
                DatePicker("On date", selection: repeatEndDateBinding, displayedComponents: .date)
                    .font(.paceBody(13))
            } else if customRepeat.end == .afterCount {
                Stepper("After \(customRepeat.count) times", value: $customRepeat.count, in: 1...500)
                    .font(.paceBody(13))
            }
        }
        .padding(10)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier("addEvent.repeat.customEditor")
    }

    private var weekdayPicker: some View {
        HStack(spacing: 4) {
            ForEach(Array(weekDays.enumerated()), id: \.offset) { _, day in
                let selected = customRepeat.weekdays.contains(day.0)
                Button {
                    if selected { customRepeat.weekdays.remove(day.0) }
                    else { customRepeat.weekdays.insert(day.0) }
                } label: {
                    Text(day.1).font(.paceBody(11)).fontWeight(.bold)
                        .foregroundStyle(selected ? PaceColor.white : PaceColor.pine)
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background(selected ? PaceColor.waterDeep : PaceColor.white)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][day.0])
                .accessibilityIdentifier("addEvent.repeat.weekday.\(day.0)")
            }
        }
    }

    private var reminderCard: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Reminder", isOn: $reminderOn)
                    .font(.paceBody(15)).tint(PaceColor.stillWater)
                    .accessibilityIdentifier("addEvent.reminder")
                Text(reminderOn ? "\(reminderMinutes) min before" : "No reminder for this task")
                    .font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
                Toggle("Leave-by alert", isOn: $leaveByAlert)
                    .font(.paceBody(15)).tint(PaceColor.stillWater)
                    .disabled(!hasTime)
                    .accessibilityIdentifier("addEvent.leaveBy")
            }
        }
    }

    private var optionsCard: some View {
        PaceCard {
            VStack(spacing: 8) {
                Toggle("Can't move", isOn: $cantMove)
                    .font(.paceBody(15)).tint(PaceColor.stillWater)
                    .accessibilityIdentifier("addEvent.cantMove")
                TextField("Smallest version (optional)", text: $smallest)
                    .font(.paceBody(15)).accessibilityIdentifier("addEvent.smallest")
                TextField("Biggest version (optional)", text: $biggest)
                    .font(.paceBody(15)).accessibilityIdentifier("addEvent.biggest")
                NavigationLink("Talk to Skip instead") { TalkView() }
                    .font(.paceBody(13)).accessibilityIdentifier("addEvent.talk")
            }
        }
    }

    private func durationChip(_ value: Int) -> some View {
        let selected = durationMin == value && !customDuration
        return Button("\(value)") {
            durationMin = value
            customDuration = false
            customDurationText = String(value)
        }
        .font(.paceBody(12)).fontWeight(.bold)
        .foregroundStyle(selected ? PaceColor.white : PaceColor.pine)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(selected ? PaceColor.waterDeep : PaceColor.porcelain)
        .clipShape(Capsule())
        .accessibilityIdentifier("addEvent.duration.\(value)")
    }

    private func sizePill(_ name: String, minutes: Int) -> some View {
        Text("\(name): \(minutes) min")
            .font(.paceBody(10)).fontWeight(.bold)
            .foregroundStyle(PaceColor.pine)
            .frame(maxWidth: .infinity).padding(.vertical, 7)
            .background(PaceColor.porcelain)
            .clipShape(Capsule())
    }

    private func previewPill(_ title: String) -> some View {
        Text(title).font(.paceBody(10)).fontWeight(.semibold)
            .foregroundStyle(PaceColor.waterDeep)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(PaceColor.waterLight.opacity(0.25))
            .clipShape(Capsule())
    }

    private func dayLabel(_ key: String) -> String {
        if key == PaceState.todayString { return "Today" }
        if key == GoalPlanner.addDays(PaceState.todayString, 1) { return "Tomorrow" }
        guard let parsedDate = PaceState.date(fromKey: key) else { return key }
        return parsedDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    private func applySentence(_ value: String) {
        guard let result = QuickParse.parse(value, baseKey: dayKey) else { return }
        date = PaceState.date(fromKey: result.date) ?? date
        if let parsedTime = result.time {
            hasTime = true
            let parts = parsedTime.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 {
                var components = Calendar.current.dateComponents([.year, .month, .day], from: date)
                components.hour = parts[0]
                components.minute = parts[1]
                time = Calendar.current.date(from: components) ?? date
            }
        } else {
            hasTime = false
        }
        durationMin = result.durationMin
        customDuration = ![5, 15, 30, 60].contains(result.durationMin)
        customDurationText = String(result.durationMin)
        categoryID = result.category
        if let rule = result.repeatRule {
            switch rule {
            case "every day": repeatPreset = .daily
            case "every weekday": repeatPreset = .weekdays
            case "every week": repeatPreset = .weekly
            case "every month": repeatPreset = .monthly
            default:
                repeatPreset = .custom
                customRepeat = RepeatKit.customRule(from: rule)
            }
        }
    }


    private func save() {
        let trimmed = taskTitle
        guard !trimmed.isEmpty else { return }
        if kind == "habit" {
            session.addHabit(name: trimmed)
            PlusClose.fire()
            dismiss()
            return
        }
        if kind == "goal" {
            let end = Calendar.current.date(byAdding: .day, value: 56, to: date) ?? date
            session.addGoal(title: trimmed, end: PaceState.dayKey(for: end), pace: "daily", mins: 20)
            PlusClose.fire()
            dismiss()
            return
        }
        var timeString: String? = nil
        if hasTime {
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            timeString = String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0)
        }
        let rule: String? = kind == "event" ? nil : RepeatKit.rule(for: repeatPreset, custom: customRepeat)
        let category = CategoryKit.category(categoryID)
        var task = PaceTaskFactory.make(
            title: trimmed,
            date: PaceState.dayKey(for: date),
            time: timeString,
            durationMin: RealTime.padded(durationMin),
            repeatRule: rule,
            category: category.id,
            color: category.colorHex,
            source: "manual"
        )
        task["priority"] = parsed?.priority ?? 0
        let reminders: [Double] = reminderOn ? [Double(reminderMinutes)] : []
        task["remind"] = reminders
        let leaveByEnabled = leaveByAlert && hasTime
        if let taskID = task["id"] as? String {
            NotificationScheduler.setLeaveByPreference(taskID: taskID, enabled: leaveByEnabled)
        }
        let isFixed = cantMove || leaveByEnabled || (parsed?.isFixed ?? false)
        task["essential"] = isFixed
        task["fixed"] = isFixed
        task["originalText"] = sentence
        let small = smallest.trimmingCharacters(in: .whitespacesAndNewlines)
        if !small.isEmpty { task["minVersion"] = small }
        let big = biggest.trimmingCharacters(in: .whitespacesAndNewlines)
        if !big.isEmpty { task["fullVersion"] = big }
        session.addTask(task)
        PlusClose.fire()
        dismiss()
    }
}
