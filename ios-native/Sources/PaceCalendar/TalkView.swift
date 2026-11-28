import SwiftUI
import Speech
import AVFoundation
import PhotosUI

/// TALK TO SKIP — say or scan a messy thought, read the tasks,
/// shrink large tasks to the selected day's size, then add them
/// through the same on-device parser and synced task door.
/// Dictation is Apple's Speech framework with on-device
/// recognition required wherever the device supports it.
///
/// NAMED PLAINLY (her ruling): the AI brain key is PARKED.
/// Nothing here calls a cloud AI, and nothing pretends to —
/// the words are read by the parser of record, on device.
/// Speech stays on-device wherever the iPhone supports it.
struct TalkView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var extras: ExtrasStore
    @StateObject private var voice = VoiceBox()
    @State private var text = ""
    @State private var landed = 0
    @State private var photo: PhotosPickerItem? = nil
    @State private var showCamera = false
    @State private var reading = false
    @State private var excluded: Set<Int> = []
    @State private var parsedItems: [QuickParse.Parsed] = []
    @State private var parsedSource: String? = nil
    @State private var statusLine: String? = nil
    @AppStorage("pace.talk.previewMood") private var previewMood = "steady"

    private let example = "Clean the kitchen, call the dentist tomorrow at 3pm, finish my tax return"

    private var hasRead: Bool { parsedSource != nil && parsedSource == text }
    private var mood: PaceMood {
        PaceMood(feeling: session.state?.feelings[PaceState.todayString] ?? previewMood)
    }
    private var includedCount: Int {
        let source = hasRead ? parsedItems : parseTalk(MessyNotes.clean(text))
        return source.enumerated().filter { !excluded.contains($0.offset) }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                editorCard
                moodPicker
                if hasRead && !parsedItems.isEmpty {
                    results
                } else if !hasRead {
                    emptyGuide
                    quickAddButton
                }
                if let statusLine {
                    Text(statusLine)
                        .font(.paceBody(13))
                        .foregroundStyle(PaceColor.softInk)
                        .accessibilityIdentifier("talk.status")
                }
                if landed > 0 {
                    Text("Added")
                        .font(.paceBody(14))
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.accentOnBackground)
                        .accessibilityIdentifier("talk.added")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(ThemedBackground())
        .navigationTitle("Talk to Skip")
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                Task { await absorb(image) }
            }
        }
        .onChange(of: text) { _, newValue in
            if parsedSource != newValue {
                parsedSource = nil
                parsedItems = []
                excluded = []
            }
            statusLine = nil
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await absorb(image)
                }
                photo = nil
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image("SkipPoint")
                .resizable()
                .scaledToFit()
                .frame(width: 62, height: 62)
                .accessibilityHidden(true)
            Text("Tell me what is on. I will place it.")
                .font(.paceHeading(18))
                .fontWeight(.semibold)
                .foregroundStyle(theme.inkOnBackground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(PaceColor.white)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityIdentifier("talk.skipLine")
        }
    }

    private var editorCard: some View {
        PaceCard {
            VStack(spacing: 6) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .font(.paceBody(16))
                        .foregroundStyle(PaceColor.pine)
                        .frame(minHeight: 74, maxHeight: 125)
                        .scrollContentBackground(.hidden)
                        .accessibilityIdentifier("talk.box")
                    if text.isEmpty {
                        Text("Say it plainly")
                            .font(.paceBody(16))
                            .foregroundStyle(PaceColor.softInk)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
                HStack(spacing: 6) {
                    Button {
                        voice.toggle { heard in text = heard }
                    } label: {
                        Label(voice.listening ? "Listening" : "Speak",
                              systemImage: voice.listening ? "mic.fill" : "mic")
                            .font(.paceBody(13))
                            .fontWeight(.semibold)
                            .foregroundStyle(PaceColor.waterDeep)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 38)
                            .background(PaceColor.porcelain)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("talk.mic")

                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(reading ? "Reading" : "Scan", systemImage: reading ? "hourglass" : "camera")
                            .font(.paceBody(13))
                            .fontWeight(.semibold)
                            .foregroundStyle(PaceColor.waterDeep)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 38)
                            .background(PaceColor.porcelain)
                            .clipShape(Capsule())
                    }
                    .accessibilityIdentifier("talk.photo")

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button { showCamera = true } label: {
                            Image(systemName: "camera")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(PaceColor.waterDeep)
                                .frame(width: 38, height: 38)
                                .background(PaceColor.porcelain)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Take a photo")
                        .accessibilityIdentifier("talk.camera")
                    }

                    Spacer(minLength: 0)

                    Button {
                        read()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(PaceColor.white)
                            .frame(width: 44, height: 44)
                            .background(PaceColor.stillWater)
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Read what I said")
                    .accessibilityIdentifier("talk.read")
                }
            }
        }
    }

    private var moodPicker: some View {
        HStack(spacing: 7) {
            ForEach(PaceMood.allCases, id: \.rawValue) { option in
                let selected = mood == option
                Button {
                    chooseMood(option)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: moodSymbol(option))
                            .font(.system(size: 17, weight: .semibold))
                        Text(option.label)
                            .font(.paceBody(13))
                            .fontWeight(.bold)
                    }
                    .foregroundStyle(selected ? PaceColor.white : moodColor(option))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(selected ? moodColor(option) : PaceColor.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(moodColor(option).opacity(selected ? 0 : 0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("talk.mood.\(option.rawValue)")
            }
        }
    }

    private var quickAddButton: some View {
        Button(action: send) {
            Label("Add", systemImage: "calendar")
                .font(.paceBody(16))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(LinearGradient.paceHero)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .accessibilityIdentifier("talk.send")
    }

    private var emptyGuide: some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                guideStep("mic", "Say it")
                guideStep("bolt.fill", "Shrink it")
                guideStep("calendar", "Place it")
            }
            PaceCard {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Try")
                        .font(.paceBody(12))
                        .fontWeight(.bold)
                        .foregroundStyle(PaceColor.softInk)
                    Button {
                        read(example)
                    } label: {
                        Text(example)
                            .font(.paceBody(13))
                            .fontWeight(.semibold)
                            .foregroundStyle(PaceColor.waterDeep)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("talk.example")
                }
            }
        }
    }

    private func guideStep(_ symbol: String, _ title: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(PaceColor.waterDeep)
                .frame(width: 48, height: 48)
                .background(PaceColor.waterLight.opacity(0.25))
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            Text(title)
                .font(.paceBody(11))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var results: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pace read · found \(parsedItems.count) thing\(parsedItems.count == 1 ? "" : "s")")
                .font(.paceBody(12))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.softInk)
                .textCase(.uppercase)
            ForEach(Array(parsedItems.enumerated()), id: \.offset) { index, item in
                resultRow(index: index, item: item)
            }
            Button {
                send()
            } label: {
                Label("Add \(includedCount)", systemImage: "calendar")
                    .font(.paceBody(16))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(PaceColor.stillWater)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(includedCount == 0)
            .accessibilityIdentifier("talk.send")
        }
        .accessibilityIdentifier("talk.found")
    }

    private func resultRow(index: Int, item: QuickParse.Parsed) -> some View {
        let selected = !excluded.contains(index)
        let steps = breakdown(for: item)
        let planned = PaceEngine.paceMinutes(guess: item.durationMin)
        return PaceCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        if selected { excluded.insert(index) } else { excluded.remove(index) }
                    } label: {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(selected ? PaceColor.stillWater : PaceColor.waterMid)
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(selected ? "Exclude" : "Include")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.paceBody(14))
                            .fontWeight(.bold)
                            .foregroundStyle(PaceColor.pine)
                        Text("\(item.date)  \(item.time ?? "")  \(item.durationMin) min · Pace plans \(planned) min")
                            .font(.paceBody(11))
                            .foregroundStyle(PaceColor.softInk)
                    }
                    Spacer(minLength: 0)
                }
                if let steps {
                    let stepMinutes = steps.reduce(0) { total, step in total + step.minutes }
                    HStack(spacing: 4) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(index == 0 ? PaceColor.sage : moodColor(mood))
                                .frame(maxWidth: .infinity)
                                .frame(height: 10)
                                .opacity(step.minutes == 0 ? 0.45 : 1)
                        }
                    }
                    Text("\(mood.label) day: \(steps.count) small steps · \(PaceEngine.duration(stepMinutes))")
                        .font(.paceBody(11))
                        .fontWeight(.semibold)
                        .foregroundStyle(moodColor(mood))
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(spacing: 7) {
                            Text("\(index + 1)")
                                .font(.paceBody(11))
                                .fontWeight(.bold)
                                .foregroundStyle(PaceColor.waterDeep)
                                .frame(width: 22, height: 22)
                                .background(PaceColor.waterLight.opacity(0.25))
                                .clipShape(Circle())
                            Text(step.title)
                                .font(.paceBody(12))
                                .fontWeight(.semibold)
                                .foregroundStyle(PaceColor.pine)
                            Spacer(minLength: 0)
                            Text(step.minutes == 0 ? "rest" : "\(step.minutes)m")
                                .font(.paceBody(11))
                                .foregroundStyle(PaceColor.softInk)
                        }
                    }
                }
            }
            .opacity(selected ? 1 : 0.48)
        }
        .accessibilityIdentifier("talk.item.\(index)")
    }

    private func parseTalk(_ raw: String) -> [QuickParse.Parsed] {
        let source = MessyNotes.clean(raw)
        guard let expression = try? NSRegularExpression(
            pattern: #"\n|;|,\s*(?=[a-z])|\band then\b|\bthen\b"#,
            options: [.caseInsensitive]
        ) else {
            return QuickParse.parseMany(source, baseKey: PaceState.todayString)
        }
        let nsSource = source as NSString
        let range = NSRange(location: 0, length: nsSource.length)
        var parts: [String] = []
        var cursor = 0
        for match in expression.matches(in: source, range: range) {
            let length = match.range.location - cursor
            if length > 0 {
                parts.append(nsSource.substring(with: NSRange(location: cursor, length: length)))
            }
            cursor = NSMaxRange(match.range)
        }
        if cursor < nsSource.length {
            parts.append(nsSource.substring(from: cursor))
        }
        return parts.compactMap { QuickParse.parse($0, baseKey: PaceState.todayString) }
    }

    @MainActor
    private func absorb(_ image: UIImage) async {
        reading = true
        let found = MessyNotes.clean(await NoteScanner.read(image))
        text += (text.isEmpty || found.isEmpty ? "" : "\n") + found
        reading = false
    }

    private func read(_ value: String? = nil) {
        let source = value ?? text
        let clean = MessyNotes.clean(source)
        guard !clean.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            statusLine = "Say one thing first."
            return
        }
        let parsed = parseTalk(clean)
        guard !parsed.isEmpty else {
            statusLine = "I could not find a task in that yet."
            return
        }
        text = source
        parsedItems = parsed
        parsedSource = source
        excluded = []
        statusLine = nil
    }

    private func send() {
        let all = hasRead ? parsedItems : parseTalk(MessyNotes.clean(text))
        let chosen = all.enumerated().filter { !excluded.contains($0.offset) }.map { $0.element }
        guard !chosen.isEmpty else {
            statusLine = text.isEmpty ? "Say one thing first." : "Pick one thing first."
            return
        }
        guard session.userID != nil else {
            statusLine = "Sign in to add these to your day."
            return
        }
        for item in chosen {
            if let steps = breakdown(for: item) {
                for step in steps where step.minutes > 0 {
                    var task = PaceTaskFactory.make(title: step.title, date: item.date,
                                                    time: nil,
                                                    durationMin: PaceEngine.paceMinutes(guess: step.minutes),
                                                    category: item.category, color: item.color,
                                                    source: "capture")
                    task["priority"] = item.priority
                    task["essential"] = item.essential
                    task["originalText"] = text
                    session.addTask(task)
                }
            } else {
                var task = PaceTaskFactory.make(title: item.title, date: item.date,
                                                time: item.time,
                                                durationMin: PaceEngine.paceMinutes(guess: item.durationMin),
                                                repeatRule: item.repeatRule,
                                                category: item.category, color: item.color,
                                                source: "capture")
                task["priority"] = item.priority
                task["essential"] = item.essential
                task["originalText"] = text
                session.addTask(task)
            }
        }
        text = ""
        parsedItems = []
        parsedSource = nil
        excluded = []
        landed += chosen.count
        statusLine = nil
        extras.celebrate()
    }

    private func chooseMood(_ newMood: PaceMood) {
        previewMood = newMood.feeling
        if session.userID != nil {
            session.saveFeeling(dayKey: PaceState.todayString, key: newMood.feeling)
        }
    }

    private func moodColor(_ value: PaceMood) -> Color {
        switch value {
        case .bad: return PaceColor.green
        case .ok: return PaceColor.waterDeep
        case .great: return PaceColor.pine
        }
    }

    private func moodSymbol(_ value: PaceMood) -> String {
        switch value {
        case .bad: return "cloud"
        case .ok: return "face.smiling"
        case .great: return "sun.max.fill"
        }
    }

    private func breakdown(for item: QuickParse.Parsed) -> [TalkStep]? {
        let title = item.title.lowercased()
        let isTax = ["tax", "bill", "financ", "form"].contains { title.contains($0) }
        let isClean = ["clean", "tidy", "kitchen", "room", "laundry", "dishes"].contains { title.contains($0) }
        let isWrite = ["write", "essay", "thesis", "report", "study", "read"].contains { title.contains($0) }
        guard isTax || isClean || isWrite else { return nil }

        let values: [(String, Int)]
        if isTax {
            switch mood {
            case .bad: values = [("Find the folder", 3), ("Put 3 papers on desk", 5), ("Stop. That counts.", 0)]
            case .ok: values = [("Gather papers", 15), ("Log in to the site", 10), ("Fill income", 20), ("Fill deductions", 20), ("Check + save", 10)]
            case .great: values = [("Gather everything", 15), ("Fill all sections", 45), ("Review fresh", 20), ("Submit", 10)]
            }
        } else if isClean {
            switch mood {
            case .bad: values = [("Bin bag, 3 items", 3), ("One surface", 5), ("Stop. That counts.", 0)]
            case .ok: values = [("Music on, bin bag", 5), ("Clear surfaces", 15), ("Dishes", 15), ("Wipe + floor", 15), ("Reward break", 5)]
            case .great: values = [("Clear + sort", 20), ("Deep clean", 40), ("Floor", 15), ("Reset + reward", 10)]
            }
        } else {
            switch mood {
            case .bad: values = [("Open the file", 2), ("Write 3 ugly lines", 8), ("Stop. That counts.", 0)]
            case .ok: values = [("Open + outline", 10), ("Write section 1", 25), ("Break", 5), ("Write section 2", 25), ("Read once", 10)]
            case .great: values = [("Outline", 10), ("Deep block", 45), ("Deep block 2", 45), ("Edit + save", 15)]
            }
        }
        return values.map { TalkStep(title: $0.0, minutes: $0.1) }
    }
}

private struct TalkStep {
    let title: String
    let minutes: Int
}

/// Live dictation, shaped by the speech skill of record:
/// both authorizations first, on-device recognition
/// required where supported, partial results REPLACE the
/// text (never append), one stop path owns all cleanup, and
/// sessions stay short (the framework's one-minute shape).
@MainActor
final class VoiceBox: ObservableObject {
    @Published private(set) var listening = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_AU"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onText: ((String) -> Void)?

    func toggle(onText: @escaping (String) -> Void) {
        if listening {
            stop()
            return
        }
        self.onText = onText
        Task {
            guard await Self.requestPermissions() else { return }
            start()
        }
    }

    private static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard speech == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private func start() {
        guard let recognizer, recognizer.isAvailable else { return }
        stop()

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("Voice session ended: \(error.localizedDescription)")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.request = request

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    self.onText?(result.bestTranscription.formattedString)
                    if result.isFinal { self.stop() }
                }
                if error != nil { self.stop() }
            }
        }

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
            listening = true
        } catch {
            print("Voice engine ended: \(error.localizedDescription)")
            stop()
        }
    }

    /// The one cleanup owner: engine stop, tap removal,
    /// endAudio, task cancel — every exit path lands here.
    private func stop() {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        listening = false
    }
}
