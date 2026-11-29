import SwiftUI

// MARK: - Add a task, the way it was: one sentence, Pace reads it

/// One sentence in, one planned task out. Pace shows the parsed
/// day, time, length and Bad/Ok/Great size chips before adding.
struct TaskSentenceView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var extras: ExtrasStore
    @EnvironmentObject private var theme: ThemeStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var voice = VoiceBox()

    var startDay: String = PaceState.todayString

    @State private var text = ""
    @FocusState private var fieldFocus: Bool

    private var parsed: QuickParse.Parsed? { QuickParse.parse(text, baseKey: startDay) }
    private var canAdd: Bool { parsed != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image("SkipPoint").resizable().scaledToFit().frame(width: 54, height: 54)
                    Text("What is it? Say it plainly.")
                        .font(.paceHeading(21)).fontWeight(.semibold)
                        .foregroundStyle(theme.inkOnBackground)
                        .accessibilityIdentifier("wizard.prompt")
                }
                sentenceBox
                readCard
                actionRow
            }
            .padding(18)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(ThemedBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.accessibilityIdentifier("task.cancel")
            }
        }

    }

    private var sentenceBox: some View {
        TextField("Like: call the dentist tomorrow at 3pm for 20 minutes", text: $text, axis: .vertical)
            .environment(\.colorScheme, .light)
            .font(.paceBody(17)).foregroundStyle(PaceColor.pine)
            .lineLimit(2...5)
            .focused($fieldFocus)
            .padding(14).background(PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PaceColor.waterMid, lineWidth: 1))
            .contentShape(Rectangle()).onTapGesture { fieldFocus = true }
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { fieldFocus = true } }
            .accessibilityIdentifier("wizard.text")
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            Button { voice.toggle { heard in text = heard } } label: {
                Label(voice.listening ? "Listening" : "Speak", systemImage: voice.listening ? "mic.fill" : "mic")
                    .font(.paceBody(14)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(PaceColor.white)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PaceColor.waterMid, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wizard.mic")

            Button(action: save) {
                Text("Add it")
                    .font(.paceBody(15)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(canAdd ? PaceColor.stillWater : PaceColor.waterMid)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain).disabled(!canAdd)
            .accessibilityIdentifier("task.add")
        }
    }

    @ViewBuilder private var readCard: some View {
        if let parsed {
            VStack(alignment: .leading, spacing: 9) {
                Text(parsed.title)
                    .font(.paceHeading(18)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 6)],
                          alignment: .leading, spacing: 6) {
                    CountPill(text: dayLabel(parsed.date))
                    CountPill(text: parsed.time.map(displayTime) ?? "Any time")
                    CountPill(text: "\(parsed.durationMin) min")
                    CountPill(text: "Pace plans \(PaceEngine.paceMinutes(guess: parsed.durationMin)) min")
                    if parsed.isFixed { CountPill(text: "Can't move") }
                }
                .accessibilityIdentifier("wizard.read")
                PaceSizePreview(values: PaceSizeValues(taskGuess: parsed.durationMin),
                                showPaceThinks: false)
            }
            .padding(12)
            .background(PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(PaceColor.lineMist, lineWidth: 1))
            .accessibilityIdentifier("wizard.readCard")
        }
    }

    private func dayLabel(_ key: String) -> String {
        if key == PaceState.todayString { return "Today" }
        if key == GoalPlanner.addDays(PaceState.todayString, 1) { return "Tomorrow" }
        guard let day = PaceState.date(fromKey: key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_AU")
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: day)
    }

    private func displayTime(_ value: String) -> String {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return value }
        return PaceEngine.clock(parts[0] * 60 + parts[1])
    }

    private func save() {
        guard let parsed = QuickParse.parse(text, baseKey: startDay) else { return }
        let fixed = parsed.isFixed
        let duration = parsed.time == nil
            ? PaceEngine.paceMinutes(guess: parsed.durationMin)
            : parsed.durationMin
        let repeatRule = parsed.repeatRule ?? "every day"
        var task = PaceTaskFactory.make(title: parsed.title, date: parsed.date,
                                        time: parsed.time, durationMin: duration,
                                        repeatRule: repeatRule,
                                        category: parsed.category, color: parsed.color,
                                        source: "sentence")
        let savedReminder = session.state?.settings.notifSetup ?? 5
        let reminder = [5, 10, 15, 30].contains(savedReminder) ? savedReminder : 5
        task["remind"] = [Double(reminder)]
        task["icon"] = IconBank.best(for: parsed.title) ?? ""
        task["essential"] = fixed
        task["fixed"] = fixed
        task["priority"] = parsed.priority
        task["originalText"] = text
        if let taskID = task["id"] as? String {
            NotificationScheduler.setLeaveByPreference(taskID: taskID, enabled: false)
        }
        session.addTask(task)
        extras.celebrate()
        PlusClose.fire()
        dismiss()
    }

}

// MARK: - Add a goal through the six-question wizard

struct GoalSentenceView: View {
    var body: some View { GoalWizard() }
}
