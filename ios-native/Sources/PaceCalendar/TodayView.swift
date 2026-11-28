import SwiftUI

/// Today: mood-shaped plan, one next step, and a calm timeline.
struct TodayView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @EnvironmentObject private var extras: ExtrasStore
    @AppStorage("pace.import.on") private var importOn = true
    @ObservedObject private var hub = CalendarHub.shared

    @State private var focusTask: PaceInstance? = nil
    @State private var focusMinutes: Int? = nil
    @State private var pendingCelebrateID: String? = nil
    @State private var activeSheet: TodaySheetRoute? = nil
    @State private var showAdd = false
    @State private var imported: [AppleFixedEvent] = []
    @State private var clockTick = Date()
    @State private var promotedTaskIDs: Set<String> = []
    @State private var paceLearningVersion = 0
    @State private var wrapUpDismissed = false

    private var todayKey: String { PaceState.todayString }
    private var promotionKey: String { "pace.today.promoted.\(todayKey)" }
    private var todayMinute: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: clockTick)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private var taskSig: String {
        session.state.map { state in
            let schedule = state.tasks.map {
                "\($0.id):\($0.date):\($0.time ?? ""):\($0.status)"
            }.joined().hashValue
            return "\(state.tasks.count)-\(state.tasks.filter { $0.status == "done" }.count)-\(schedule)"
        } ?? ""
    }

    private var adapted: AdaptedDay? {
        _ = paceLearningVersion
        guard let state = session.state else { return nil }
        return DayAdapter.pacedDay(on: todayKey, state: state,
                                   now: todayMinute, promotedIDs: promotedTaskIDs)
    }

    private var mood: PaceMood {
        PaceMood(feeling: session.state?.feelings[todayKey])
    }

    private var leftovers: [PaceTask] {
        (session.state?.tasks ?? []).filter {
            $0.date == todayKey && $0.status != "done" && $0.time == nil && $0.repeatRule == nil
        }
    }

    private var shouldWrapUp: Bool {
        let hour = Calendar.current.component(.hour, from: clockTick)
        return hour >= 19 && !leftovers.isEmpty && !wrapUpDismissed
    }

    private var nextTask: PaceInstance? {
        guard let day = adapted else { return nil }
        return day.timeline.first { item in
            guard item.status != "done" else { return false }
            let start = item.plannedStartMinute ?? todayMinute
            let duration = Int(item.plannedDurationMin ?? item.displayDurationMin)
            return start + duration > todayMinute
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    greetingHeader
                    QuickTodoBar()

                    if !session.stateLoaded {
                        ProgressView().tint(theme.accentOnBackground)
                            .frame(maxWidth: .infinity).padding(.vertical, 28)
                    } else if let state = session.state, let day = adapted {
                        CheckInView(dayKey: todayKey)
                        nextBlock(day: day)
                        TodayProgressBlock(day: day, habits: state.habits, dayKey: todayKey)
                        TripleRingsCard(state: state, day: day)

                        if shouldWrapUp {
                            TodayWrapUpBanner(count: leftovers.count,
                                              onMove: moveLeftovers,
                                              onKeep: { wrapUpDismissed = true })
                        }

                        TodayTimeline(items: day.timeline, now: todayMinute,
                                      onToggle: toggleTask,
                                      onOpen: { activeSheet = .task($0) })

                        if !day.parked.isEmpty {
                            Button { activeSheet = .parked(day.parked) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "pause.fill").foregroundStyle(PaceColor.waterDeep)
                                    Text("\(day.parked.count) parked, safe")
                                        .font(.paceBody(14)).fontWeight(.semibold)
                                        .foregroundStyle(PaceColor.pine)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(PaceColor.softInk)
                                }
                                .padding(14)
                                .background(PaceColor.white)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(PaceColor.waterMid, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("today.parked")
                        }

                        if !imported.isEmpty {
                            importedEvents
                        }
                    } else {
                        Text("Nothing here yet")
                            .font(.paceBody(15)).foregroundStyle(theme.secondaryOnBackground)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 28)
            }
            .background(ThemedBackground())
            .accessibilityIdentifier("today.screen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(PaceColor.white)
                            .frame(width: 38, height: 38)
                            .background(PaceColor.stillWater).clipShape(Circle())
                    }
                    .accessibilityLabel("Add")
                    .accessibilityIdentifier("today.add")
                }
            }
            .sheet(item: $activeSheet) { route in
                sheet(for: route)
            }
            .sheet(isPresented: $showAdd) {
                AddEventView(dayKey: todayKey)
            }
            .fullScreenCover(item: $focusTask, onDismiss: showPendingCelebration) { instance in
                FocusTimerView(title: instance.displayTitle,
                               minutes: focusMinutes ?? max(1, Int(instance.plannedDurationMin ?? instance.displayDurationMin)),
                               onDone: { finishFocus(instance) })
            }
            .onAppear {
                promotedTaskIDs = Set(UserDefaults.standard.stringArray(forKey: promotionKey) ?? [])
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 60_000_000_000)
                    if Task.isCancelled { break }
                    clockTick = Date()
                }
            }
            .task(id: "\(importOn)\(GoogleCal.shared.connected)\(hub.tick)") {
                var all: [AppleFixedEvent] = importOn ? hub.events(on: Date()) : []
                all += await GoogleCal.shared.events(on: Date())
                imported = all.sorted { $0.start < $1.start }
            }
            .task(id: session.stateLoaded) {
                guard session.stateLoaded, let state = session.state else { return }
                if await EventKitBridge.shared.requestAccess() {
                    await EventKitBridge.shared.sync(tasks: state.tasks)
                }
                await hub.requestAccess()
                _ = await NotificationScheduler.requestPermission()
                await NotificationScheduler.reschedule(state: state)
            }
            .task(id: "\(taskSig)-\(session.state?.feelings.count ?? 0)-\(session.state?.habits.count ?? 0)") {
                guard session.stateLoaded, let state = session.state else { return }
                WidgetBridge.publish(state: state)
            }
            .task(id: taskSig) {
                guard session.stateLoaded, let state = session.state else { return }
                await NotificationScheduler.reschedule(state: state)
            }
        }
    }

    private var greetingHeader: some View {
        HStack(spacing: 10) {
            Text(session.greetingName.map { "Hi, \($0)" } ?? "Hi")
                .font(.paceHeading(28)).fontWeight(.semibold)
                .foregroundStyle(theme.inkOnBackground)
                .accessibilityIdentifier("proof.greeting")
            Spacer(minLength: 0)
            Text(PaceEngine.clock(todayMinute))
                .font(.paceBody(12)).fontWeight(.bold)
                .foregroundStyle(PaceColor.waterDeep)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(PaceColor.white).clipShape(Capsule())
            Image("SkipFront").resizable().scaledToFit().frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func nextBlock(day: AdaptedDay) -> some View {
        if let nextTask {
            let start = nextTask.plannedStartMinute ?? todayMinute
            let duration = Int(nextTask.plannedDurationMin ?? nextTask.displayDurationMin)
            let isNow = start <= todayMinute && start + duration > todayMinute
            let lead = max(0, start - todayMinute)
            VStack(alignment: .leading, spacing: 10) {
                Text("Next")
                    .font(.paceBody(12)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.white.opacity(0.9))
                HStack(spacing: 12) {
                    ZStack {
                        RingMeter(progress: isNow ? 1 : max(0, 1 - Double(lead) / 60),
                                  size: 60, line: 6, fill: PaceColor.white,
                                  track: PaceColor.white.opacity(0.28))
                        Text(isNow ? "now" : (lead < 60 ? "\(lead)m" : "\(Int((Double(lead) / 60).rounded()))h"))
                            .font(.paceBody(11)).fontWeight(.bold).foregroundStyle(PaceColor.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(nextTask.displayTitle)
                            .font(.paceHeading(19)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.white).lineLimit(2)
                            .accessibilityIdentifier("today.hero.title")
                        Text("\(duration) min · \(PaceEngine.clock(start))")
                            .font(.paceBody(11)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.white.opacity(0.88))
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    Button { beginFocus(nextTask, sprint: nil) } label: {
                        Label("Start", systemImage: "play.fill")
                            .font(.paceBody(14)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.waterDeep)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(PaceColor.white).clipShape(Capsule())
                    }
                    .accessibilityIdentifier("today.start")
                    Button { beginFocus(nextTask, sprint: 5) } label: {
                        Label("5 min", systemImage: "bolt.fill")
                            .font(.paceBody(13)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(PaceColor.white.opacity(0.18)).clipShape(Capsule())
                    }
                    .accessibilityIdentifier("today.startFive")
                }
                capacityBar(day: day)
                Text("\(minutesLeftToday() / 60) h \(minutesLeftToday() % 60) m left today")
                    .font(.paceBody(11)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.white.opacity(0.9))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient.paceHero)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: PaceColor.stillWater.opacity(0.22), radius: 12, y: 6)
            .accessibilityIdentifier("today.hero")
        } else {
            HStack(spacing: 12) {
                Image("SkipCelebrate").resizable().scaledToFit().frame(width: 54, height: 54)
                Text("All done. Rest counts.")
                    .font(.paceHeading(17)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
                Spacer(minLength: 0)
            }
            .padding(14).background(PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func capacityBar(day: AdaptedDay) -> some View {
        let segments = 14
        let filled = day.capacityMinutes > 0
            ? min(segments, Int((Double(day.plannedMinutes) / Double(day.capacityMinutes) * Double(segments)).rounded()))
            : 0
        return HStack(spacing: 3) {
            ForEach(0..<segments, id: \.self) { index in
                Capsule().fill(index < filled ? PaceColor.white : PaceColor.white.opacity(0.25))
                    .frame(height: 7)
            }
        }
        .accessibilityLabel("Day plan capacity")
    }

    private var importedEvents: some View {
        PaceCard {
            VStack(alignment: .leading, spacing: 7) {
                Text("Fixed").font(.paceBody(11)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.waterDeep)
                ForEach(imported) { event in
                    HStack(spacing: 8) {
                        Text(TodayView.hhmm(event.start))
                            .font(.paceBody(12)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.waterDeep)
                        Text(event.title).font(.paceBody(13)).foregroundStyle(PaceColor.pine)
                        Spacer(minLength: 0)
                        Image(systemName: "pin.fill").font(.system(size: 10))
                            .foregroundStyle(PaceColor.waterMid)
                    }
                }
            }
        }
        .accessibilityIdentifier("today.fixed")
    }

    @ViewBuilder
    private func sheet(for route: TodaySheetRoute) -> some View {
        switch route {
        case .task(let instance):
            TodayTaskSheet(instance: instance, mood: mood,
                           onStart: { beginFocus(instance, sprint: nil) },
                           onDone: { toggleTask(instance) },
                           onTooBig: { activeSheet = .tooBig(instance) })
        case .parked(let tasks):
            ParkedTasksSheet(tasks: tasks, onBringBack: promoteTask)
        case .tooBig(let instance):
            WhatFeelsTooBigSheet(instance: instance,
                                 onStart: { beginFocus(instance, sprint: 5) })
        case .celebrate(let instance):
            PaceCelebrateSheet(instance: instance, onLearn: { paceLearningVersion += 1 })
        case .welcomeBack(let tasks):
            WelcomeBackSheet(tasks: tasks, onStart: startSmallTomorrow)
        }
    }

    private func toggleTask(_ instance: PaceInstance) {
        let done = instance.status != "done"
        session.setTaskDone(taskId: instance.task.id, dayKey: instance.dayKey, done: done)
        guard done else { return }
        TodayChime.play()
        extras.celebrate(showBanner: false)
        activeSheet = .celebrate(instance)
    }

    private func finishFocus(_ instance: PaceInstance) {
        session.setTaskDone(taskId: instance.task.id, dayKey: instance.dayKey, done: true)
        TodayChime.play()
        extras.celebrate(showBanner: false)
        pendingCelebrateID = instance.task.id
    }

    private func showPendingCelebration() {
        guard let id = pendingCelebrateID,
              let task = session.state?.tasks.first(where: { $0.id == id }) else { return }
        pendingCelebrateID = nil
        activeSheet = .celebrate(DayAdapter.instance(of: task, dayKey: todayKey))
    }

    private func beginFocus(_ instance: PaceInstance, sprint: Int?) {
        activeSheet = nil
        focusTask = nil
        focusMinutes = sprint
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            focusTask = instance
        }
    }

    private func promoteTask(_ instance: PaceInstance) {
        promotedTaskIDs.insert(instance.task.id)
        UserDefaults.standard.set(Array(promotedTaskIDs), forKey: promotionKey)
        activeSheet = nil
    }

    private func startSmallTomorrow(_ task: PaceTask) {
        guard let freshTask = session.state?.tasks.first(where: { $0.id == task.id }) else { return }
        let dayKey = freshTask.date
        let instance = DayAdapter.instance(of: freshTask, dayKey: dayKey)
        beginFocus(instance, sprint: 5)
    }

    private func moveLeftovers() {
        guard let uid = session.userID, !leftovers.isEmpty,
              let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: clockTick) else { return }
        let tomorrowKey = PaceState.dayKey(for: tomorrow)
        let tasks = leftovers.sorted { left, right in
            if left.essential != right.essential { return left.essential }
            if left.priority != right.priority { return left.priority > right.priority }
            return left.durationMin < right.durationMin
        }
        let moves = tasks.map { (id: $0.id, date: tomorrowKey) }
        Task { @MainActor in
            if let fresh = await StateStore.applyReplan(uid: uid, moves: moves) {
                session.applyFreshState(fresh)
                await EventKitBridge.shared.sync(tasks: fresh.tasks)
                let moved = fresh.tasks.filter { tasks.map(\.id).contains($0.id) }
                activeSheet = .welcomeBack(moved)
                wrapUpDismissed = true
            }
        }
    }

    private func minutesLeftToday() -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: clockTick)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return max(0, 22 * 60 - now)
    }

    static func hhmm(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
