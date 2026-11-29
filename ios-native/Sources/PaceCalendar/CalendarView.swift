import SwiftUI
import UIKit

/// THE CALENDAR — day timeline, week, month dots, year map,
/// and agenda. A live now line, fixed events, and goal filter
/// stay joined to the real calendar state.
struct CalendarView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    var goalFilter: String? = nil
    var goalName: String? = nil

    @State private var mode: Mode = .day
    @State private var selectedKey: String = PaceState.todayString
    @State private var showAdd = false
    @State private var filterCleared = false
    @State private var focusTask: PaceInstance? = nil
    @State private var liveNow = Date()
    @State private var repeatFilter: RepeatKit.Filter = .daily
    @State private var categoryFilters: Set<String> = []
    @State private var dragHandleTaskID: String? = nil
    @State private var dragSourceDay: String? = nil
    private let minuteTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    enum Mode: String, CaseIterable { case day, week, month, year, allYears, list }

    private var activeFilter: String? { filterCleared ? nil : goalFilter }
    private var selectedYear: Int { Int(selectedKey.prefix(4)) ?? Calendar.current.component(.year, from: Date()) }
    private var currentYear: Int { Calendar.current.component(.year, from: Date()) }

    private var notificationSignature: String {
        let userID = session.userID ?? "-"
        guard let state = session.state else { return "unloaded:\(userID)" }
        let tasks = state.tasks.map { task in
            let reminders = (task.remind ?? []).map { String($0) }.joined(separator: ",")
            let doneDates = task.doneDates.joined(separator: ",")
            let skipDates = task.skipDates.joined(separator: ",")
            let time = task.time ?? "-"
            let rule = task.repeatRule ?? "-"
            return "\(task.id)|\(task.title)|\(task.date)|\(time)|\(rule)|\(task.status)|\(task.durationMin)|\(task.essential)|\(task.allDay)|\(doneDates)|\(skipDates)|\(reminders)"
        }.joined(separator: ";")
        let order = state.dayOrder.keys.sorted().map { key in
            "\(key):\((state.dayOrder[key] ?? []).joined(separator: ","))"
        }.joined(separator: ";")
        let habits = state.habits.map { habit in
            let times = habit.times.joined(separator: ",")
            let weekdays = habit.wdays.map { String($0) }.joined(separator: ",")
            return "\(habit.id)|\(habit.name)|\(times)|\(habit.remind)|\(habit.freq)|\(weekdays)|\(habit.tiny)"
        }.joined(separator: ";")
        let goals = state.goals.compactMap { $0.sharedGoalId }.joined(separator: ",")
        let doneTime = state.settings.notifDoneTime ?? "-"
        let digestTimes = state.settings.notifDigestTimes.joined(separator: ",")
        let settings = "\(state.settings.notifSetup)|\(state.settings.notifCheckin)|\(state.settings.notifDigest)|\(digestTimes)|\(state.settings.notifDone)|\(doneTime)|\(state.checkinTime)"
        return "\(userID)|\(session.stateLoaded)|\(tasks)|\(order)|\(habits)|\(goals)|\(settings)"
    }

    private func instances(on key: String) -> [PaceInstance] {
        guard let state = session.state else { return [] }
        var list = DayAdapter.instances(on: key, state: state)
        if let filter = activeFilter {
            list = list.filter { $0.task.goalId == filter }
        }
        if repeatFilter != .all {
            list = list.filter { instance in
                if repeatFilter == .daily && instance.task.date == key { return true }
                return RepeatKit.filter(repeatFilter, matches: instance.task.repeatRule,
                                        baseKey: instance.task.date, dayKey: key)
            }
        }
        if !categoryFilters.isEmpty {
            list = list.filter { categoryFilters.contains(CategoryKit.normalizedID($0.task.category)) }
        }
        return DayAdapter.sortForDayOrder(DayAdapter.sortDay(list), dayKey: key, state: state)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(mode == .year ? "Calendar" : (mode == .allYears ? "All years" : monthTitle(selectedKey)))
                        .font(.paceHeading(23)).fontWeight(.bold)
                        .foregroundStyle(theme.inkOnBackground)
                    Spacer(minLength: 0)
                    Text(liveNow.formatted(date: .omitted, time: .shortened))
                        .font(.paceBody(13)).fontWeight(.semibold)
                        .foregroundStyle(theme.secondaryOnBackground)
                        .monospacedDigit()
                        .accessibilityIdentifier("calendar.liveTime")
                }
                .padding(.horizontal, 20).padding(.top, 8)

                modePicker
                    .padding(.top, 8)

                if let name = goalName, activeFilter != nil {
                    HStack(spacing: 10) {
                        Circle().fill(PaceColor.steady).frame(width: 9, height: 9)
                        Text(name).font(.paceBody(14)).fontWeight(.semibold)
                            .foregroundStyle(theme.inkOnBackground)
                        Spacer()
                        Button("Clear") { filterCleared = true }
                            .font(.paceBody(13)).fontWeight(.semibold)
                            .foregroundStyle(theme.accentOnBackground)
                            .accessibilityIdentifier("calendar.clearFilter")
                    }
                    .padding(.horizontal, 24).padding(.top, 8)
                }

                if mode != .year && mode != .allYears && mode != .list {
                    weekStrip.padding(.horizontal, 20).padding(.top, 8)
                    if selectedKey == PaceState.todayString {
                        feelingRow.padding(.horizontal, 20).padding(.top, 8)
                    }
                    upNextCard.padding(.horizontal, 20).padding(.top, 8)
                }

                ScrollView {
                    calendarContent
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
            }
            .background(ThemedBackground())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button("Today") {
                            selectedKey = PaceState.todayString
                            mode = .day
                        }
                        .accessibilityIdentifier("calendar.today")
                        Button { showAdd = true } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .accessibilityIdentifier("calendar.add")
                    }
                }
            }
            .sheet(isPresented: $showAdd) { AddEventView(dayKey: selectedKey) }
            .fullScreenCover(item: $focusTask) { inst in
                FocusTimerView(title: inst.displayTitle, minutes: Int(max(inst.displayDurationMin, 5)))
            }
            .onAppear { rescheduleNotifications() }
            .onChange(of: notificationSignature) { _, _ in rescheduleNotifications() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                rescheduleNotifications()
            }
            .onReceive(NotificationCenter.default.publisher(for: NotificationScheduler.permissionDidChange)) { _ in
                rescheduleNotifications()
            }
            .onReceive(minuteTimer) { liveNow = $0 }
        }
    }

    private func rescheduleNotifications() {
        guard session.userID != nil, session.stateLoaded, let state = session.state else { return }
        Task { await NotificationScheduler.reschedule(state: state) }
    }

    private var modePicker: some View {
        let choices: [(Mode, String)] = [
            (.day, "Day"), (.week, "Week"), (.month, "Month"),
            (.year, "Year"), (.allYears, "All years"), (.list, "Agenda")
        ]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                    let selected = mode == choice.0
                    Button { mode = choice.0 } label: {
                        Text(choice.1)
                            .font(.paceBody(12)).fontWeight(.bold)
                            .foregroundStyle(selected ? PaceColor.white : PaceColor.pine)
                            .padding(.horizontal, 11).padding(.vertical, 8)
                            .background(selected ? PaceColor.waterDeep : PaceColor.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calendar.mode.\(choice.0.rawValue)")
                }
            }
            .padding(.horizontal, 20)
        }
        .accessibilityIdentifier("calendar.mode")
    }

    @ViewBuilder
    private var calendarContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch mode {
            case .day:
                filterRows
                dayList(selectedKey)
            case .week:
                filterRows
                weekList
            case .month:
                monthGrid
                filterRows
                dayList(selectedKey)
            case .year:
                CalendarYearsView(year: selectedYear, selectedDay: selectedKey,
                                  dayInstances: { key in instances(on: key) },
                                  onPick: { key in selectedKey = key; mode = .day },
                                  onDrop: { key, ids in drop(ids, toDay: key) })
                filterRows
                dayList(selectedKey)
            case .allYears:
                CalendarYearsStrip(currentYear: currentYear, selectedYear: selectedYear,
                                   onPick: { year in
                                       selectedKey = String(format: "%04d-01-01", year)
                                       mode = .year
                                   })
                filterRows
            case .list:
                todoList
            }
        }
    }

    private var filterRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            categoryFilterRow
            repeatFilterRow
        }
    }

    private var categoryFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterChip("All", selected: categoryFilters.isEmpty, tint: PaceColor.waterDeep) {
                    categoryFilters.removeAll()
                }
                ForEach(CategoryKit.categories) { category in
                    let selected = categoryFilters.contains(category.id)
                    filterChip(category.label, selected: selected, tint: category.color) {
                        if selected { categoryFilters.remove(category.id) }
                        else { categoryFilters.insert(category.id) }
                    }
                }
            }
        }
        .accessibilityIdentifier("calendar.categoryFilters")
    }

    private var repeatFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(RepeatKit.Filter.allCases) { filter in
                    filterChip(filter.title, selected: repeatFilter == filter, tint: PaceColor.waterDeep) {
                        repeatFilter = filter
                    }
                    .accessibilityIdentifier("calendar.repeatFilter.\(filter.rawValue)")
                }
            }
        }
        .accessibilityIdentifier("calendar.repeatFilters")
    }

    private func filterChip(_ title: String, selected: Bool, tint: Color,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.paceBody(11)).fontWeight(.bold)
                .foregroundStyle(selected ? PaceColor.white : tint)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(selected ? tint : PaceColor.white)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(tint.opacity(selected ? 0 : 0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func calendarTaskRow(_ instance: PaceInstance, dayKey: String,
                                 onToggle: (() -> Void)? = nil,
                                 onStart: (() -> Void)? = nil) -> some View {
        var coloredInstance = instance
        coloredInstance.task.color = CategoryKit.category(instance.task.category).colorHex
        return HStack(spacing: 5) {
            if dragHandleTaskID == instance.task.id {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.accentOnBackground)
                    .frame(width: 14)
            }
            TaskRow(instance: coloredInstance, onToggle: onToggle, onStart: onStart)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            markDragStart(instance, dayKey: dayKey)
        })
        .dropDestination(for: String.self) { ids, _ in
            reorder(ids, before: instance.task.id, dayKey: dayKey)
            return !ids.isEmpty
        }
    }

    private func markDragStart(_ instance: PaceInstance, dayKey: String) {
        dragSourceDay = dayKey
        dragHandleTaskID = instance.task.id
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func drop(_ ids: [String], toDay dayKey: String) {
        guard let state = session.state else { return }
        for id in ids where !id.hasPrefix("todo:") {
            let sourceDay = dragSourceDay ?? state.tasks.first(where: { $0.id == id })?.date ?? dayKey
            if sourceDay == dayKey,
               DayAdapter.instances(on: dayKey, state: state).contains(where: { $0.task.id == id }) {
                reorderInDay(id, before: nil, dayKey: dayKey, state: state)
            } else {
                moveOccurrence(id, fromDay: sourceDay, toDay: dayKey)
            }
        }
        dragSourceDay = nil
        dragHandleTaskID = nil
    }

    private func reorder(_ ids: [String], before targetID: String, dayKey: String) {
        guard let id = ids.first, id != targetID, let state = session.state else { return }
        let currentIDs = DayAdapter.sortForDayOrder(
            DayAdapter.sortDay(DayAdapter.instances(on: dayKey, state: state)),
            dayKey: dayKey, state: state).map { $0.task.id }
        let sourceDay = dragSourceDay ?? state.tasks.first(where: { $0.id == id })?.date ?? dayKey
        if sourceDay == dayKey && currentIDs.contains(id) {
            reorderInDay(id, before: targetID, dayKey: dayKey, state: state)
        } else {
            moveOccurrence(id, fromDay: sourceDay, toDay: dayKey)
        }
        dragSourceDay = nil
        dragHandleTaskID = nil
    }

    private func reorderInDay(_ id: String, before targetID: String?, dayKey: String, state: PaceState) {
        var ids = DayAdapter.sortForDayOrder(
            DayAdapter.sortDay(DayAdapter.instances(on: dayKey, state: state)),
            dayKey: dayKey, state: state).map { $0.task.id }
        guard let sourceIndex = ids.firstIndex(of: id) else { return }
        ids.remove(at: sourceIndex)
        let destination = targetID.flatMap { ids.firstIndex(of: $0) } ?? ids.endIndex
        ids.insert(id, at: destination)
        persistDayOrder(ids, dayKey: dayKey)
    }

    private func persistDayOrder(_ ids: [String], dayKey: String) {
        guard let uid = session.userID else { return }
        Task {
            guard let fresh = await StateStore.setDayOrder(uid: uid, dayKey: dayKey, taskIDs: ids) else { return }
            session.applyFreshState(fresh)
            await EventKitBridge.shared.sync(tasks: fresh.tasks)
        }
    }

    private func moveOccurrence(_ id: String, fromDay: String, toDay: String) {
        guard let uid = session.userID else { return }
        Task {
            guard let fresh = await StateStore.moveTaskInstance(uid: uid, taskId: id,
                                                                fromDay: fromDay, toDay: toDay) else { return }
            session.applyFreshState(fresh)
            await EventKitBridge.shared.sync(tasks: fresh.tasks)
        }
    }

    // MARK: Week strip, feeling, up next (the old calendar look, in colour)

    private var weekStrip: some View {
        let monday = HabitsView.addDays(selectedKey, -((GoalPlanner.weekdayOf(selectedKey) + 6) % 7))
        return HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let key = HabitsView.addDays(monday, i)
                let n = instances(on: key).count
                let sel = key == selectedKey
                Button { selectedKey = key } label: {
                    VStack(spacing: 4) {
                        Text(PaceState.date(fromKey: key).map { $0.formatted(.dateTime.weekday(.narrow)) } ?? "")
                            .font(.paceBody(12)).fontWeight(.semibold)
                            .foregroundStyle(sel ? PaceColor.white : PaceColor.softInk)
                        Text(dayNumber(key))
                            .font(.paceHeading(18)).fontWeight(.bold)
                            .foregroundStyle(sel ? PaceColor.white : PaceColor.pine)
                        Circle().fill(n == 0 ? Color.clear : (sel ? PaceColor.white : PaceColor.steady))
                            .frame(width: 6, height: 6)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(sel ? AnyShapeStyle(LinearGradient.paceHero) : AnyShapeStyle(PaceColor.white))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(key == PaceState.todayString && !sel ? PaceColor.waterMid : Color.clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("calendar.strip.\(key)")
                .dropDestination(for: String.self) { ids, _ in
                    drop(ids, toDay: key)
                    return !ids.isEmpty
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.weekstrip")
    }

    private var feelingRow: some View {
        let order = ["low", "steady", "full"]
        let icons = ["cloud.fill", "sun.haze.fill", "sun.max.fill"]
        return HStack(spacing: 8) {
            ForEach(Array(order.enumerated()), id: \.offset) { i, key in
                let chosen = session.state?.feelings[selectedKey] == key
                Button { session.saveFeeling(dayKey: selectedKey, key: key) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: icons[i]).font(.system(size: 14))
                        Text(session.state?.feelingNames[key] ?? ["Bad", "Ok", "Great"][i])
                            .font(.paceBody(14)).fontWeight(.semibold)
                    }
                    .foregroundStyle(chosen ? PaceColor.white : PaceColor.pine)
                    .frame(maxWidth: .infinity).frame(minHeight: 40)
                    .background(chosen ? PaceColor.waterDeep : PaceColor.white)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PaceColor.waterMid, lineWidth: chosen ? 0 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("calendar.feel.\(key)")
            }
        }
    }

    @ViewBuilder private var upNextCard: some View {
        if let next = instances(on: selectedKey).first(where: { isUpcoming($0) }) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.forward.circle.fill").font(.system(size: 26))
                    .foregroundStyle(PaceColor.stillWater)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Up next").font(.paceBody(12)).fontWeight(.bold).textCase(.uppercase)
                        .foregroundStyle(PaceColor.waterDeep)
                    Text(next.displayTitle).font(.paceBody(16)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.pine).lineLimit(1)
                        .accessibilityIdentifier("calendar.upnext.title")
                }
                Spacer(minLength: 0)
                Button { focusTask = next } label: {
                    Text("Start").font(.paceBody(15)).fontWeight(.bold).foregroundStyle(PaceColor.white)
                        .padding(.horizontal, 20).frame(minHeight: 40)
                        .background(LinearGradient.paceHero).clipShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityIdentifier("calendar.upnext.start")
            }
            .padding(12).background(PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PaceColor.waterMid, lineWidth: 1))
            .accessibilityIdentifier("calendar.upnext")
        }
    }

    // MARK: Agenda

    /// Seven quiet day groups; each task keeps its usual actions.
    private var todoList: some View {
        let groups: [(String, [PaceInstance])] = weekKeys.map { key in
            (key, instances(on: key).filter { $0.status != "done" })
        }
        let hasItems = groups.contains { !$0.1.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(groups, id: \.0) { key, list in
                if !list.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            selectedKey = key
                            mode = .day
                        } label: {
                            Text(key == PaceState.todayString ? "Today" : dayTitle(key))
                                .font(.paceBody(14))
                                .fontWeight(.bold)
                                .foregroundStyle(theme.accentOnBackground)
                        }
                        .buttonStyle(.plain)
                        ForEach(list) { instance in
                            calendarTaskRow(instance, dayKey: key, onToggle: {
                                session.setTaskDone(taskId: instance.task.id, dayKey: key, done: true)
                            })
                        }
                    }
                }
            }
            if !hasItems {
                Image("SkipRest").resizable().scaledToFit().frame(width: 72, height: 72)
                Text("Nothing here yet")
                    .font(.paceBody(15))
                    .foregroundStyle(theme.secondaryOnBackground)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.todoList")
    }

    @ViewBuilder
    private func dayList(_ key: String) -> some View {
        let list = instances(on: key)
        let scheduled = list.filter { instance in
            guard let start = minuteOfDay(instance) else { return false }
            return start >= 7 * 60 && start < 22 * 60
        }
        let anytime = list.filter { item in !scheduled.contains(where: { $0.id == item.id }) }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(dayTitle(key))
                    .font(.paceHeading(18))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.inkOnBackground)
                    .accessibilityIdentifier("calendar.dayTitle")
                Spacer()
                RingMeter(progress: list.isEmpty ? 0 : Double(list.filter { $0.status == "done" }.count) / Double(list.count),
                          size: 30, line: 4)
            }
            hourGrid(key: key, instances: scheduled)
            if !anytime.isEmpty {
                Text("Any time")
                    .font(.paceBody(13))
                    .fontWeight(.bold)
                    .foregroundStyle(theme.accentOnBackground)
                ForEach(anytime) { instance in
                    calendarTaskRow(instance, dayKey: key, onToggle: {
                        session.setTaskDone(taskId: instance.task.id, dayKey: key,
                                            done: instance.status != "done")
                    }, onStart: { focusTask = instance })
                }
            }
        }
        .accessibilityIdentifier("calendar.dayList")
        .dropDestination(for: String.self) { ids, _ in
            drop(ids, toDay: key)
            return !ids.isEmpty
        }
    }

    private func hourGrid(key: String, instances: [PaceInstance]) -> some View {
        let hourHeight: CGFloat = 52
        let firstHour = 7
        let endHour = 22
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(firstHour..<endHour, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 7) {
                        Text(hourLabel(hour))
                            .font(.paceBody(10))
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.secondaryOnBackground)
                            .frame(width: 42, alignment: .trailing)
                        Rectangle()
                            .fill(PaceColor.lineMist)
                            .frame(height: 1)
                            .padding(.top, 7)
                    }
                    .frame(height: hourHeight, alignment: .top)
                }
            }

            ForEach(instances) { instance in
                if let start = minuteOfDay(instance) {
                    let top = CGFloat(start - firstHour * 60) / 60 * hourHeight
                    let height = max(34, CGFloat(instance.displayDurationMin) / 60 * hourHeight - 4)
                    Button {
                        session.setTaskDone(taskId: instance.task.id, dayKey: key,
                                            done: instance.status != "done")
                    } label: {
                        CalendarEventBlock(instance: instance, tint: eventColor(instance))
                            .frame(height: height)
                            .overlay(alignment: .trailing) {
                                if dragHandleTaskID == instance.task.id {
                                    Image(systemName: "line.3.horizontal")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(PaceColor.pine)
                                        .padding(.trailing, 6)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 52)
                    .offset(y: top)
                    .zIndex(1)
                    .accessibilityIdentifier("calendar.event.\(instance.task.id)")
                    .draggable(instance.task.id)
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                        markDragStart(instance, dayKey: key)
                    })
                    .dropDestination(for: String.self) { ids, _ in
                        reorder(ids, before: instance.task.id, dayKey: key)
                        return !ids.isEmpty
                    }
                }
            }

            let nowMinutes = Calendar.current.component(.hour, from: liveNow) * 60
                + Calendar.current.component(.minute, from: liveNow)
            if key == PaceState.todayString && nowMinutes >= firstHour * 60 && nowMinutes <= endHour * 60 {
                HStack(spacing: 6) {
                    Text(liveNow.formatted(date: .omitted, time: .shortened))
                        .font(.paceBody(10))
                        .fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                    Capsule()
                        .fill(PaceColor.steady)
                        .frame(maxWidth: .infinity)
                        .frame(height: 3)
                }
                .offset(y: CGFloat(nowMinutes - firstHour * 60) / 60 * hourHeight)
                .zIndex(2)
                .accessibilityIdentifier("calendar.nowLine")
            }
        }
        .frame(height: CGFloat(endHour - firstHour) * hourHeight)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar.hourGrid")
    }

    private func hourLabel(_ hour: Int) -> String {
        "\(hour % 12 == 0 ? 12 : hour % 12)\(hour >= 12 ? "pm" : "am")"
    }

    private func minuteOfDay(_ instance: PaceInstance) -> Int? {
        guard let raw = instance.task.time else { return nil }
        let pieces = raw.split(separator: ":").compactMap { Int($0) }
        guard pieces.count == 2, (0..<24).contains(pieces[0]), (0..<60).contains(pieces[1]) else { return nil }
        return pieces[0] * 60 + pieces[1]
    }

    private func isUpcoming(_ instance: PaceInstance) -> Bool {
        guard instance.status != "done" else { return false }
        guard selectedKey == PaceState.todayString, let start = minuteOfDay(instance) else { return true }
        let now = Calendar.current.component(.hour, from: liveNow) * 60
            + Calendar.current.component(.minute, from: liveNow)
        return start + Int(instance.displayDurationMin) > now
    }

    private func eventColor(_ instance: PaceInstance) -> Color {
        CategoryKit.color(for: instance.task.color, categoryID: instance.task.category)
    }

    // MARK: Week

    private var weekList: some View {
        VStack(alignment: .leading, spacing: 20) {
            PaceCard {
                let counts = weekKeys.map { Double(instances(on: $0).count) }
                let top = max(counts.max() ?? 1, 1)
                WeekBars(values: counts.map { $0 / top }, labels: ["M", "T", "W", "T", "F", "S", "S"])
            }
            .accessibilityIdentifier("calendar.weekChart")
            ForEach(weekKeys, id: \.self) { key in
                let list = instances(on: key)
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        selectedKey = key
                        mode = .day
                    } label: {
                        Text(dayTitle(key))
                            .font(.paceBody(15))
                            .fontWeight(.bold)
                            .foregroundStyle(key == PaceState.todayString ? theme.accentOnBackground : theme.inkOnBackground)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calendar.weekDay.\(key)")
                    ForEach(list.prefix(4)) { inst in
                        calendarTaskRow(inst, dayKey: key)
                    }
                    if list.count > 4 {
                        Text("+\(list.count - 4)")
                            .font(.paceBody(13))
                            .foregroundStyle(theme.secondaryOnBackground)
                    }
                }
                .padding(.vertical, 4)
                .dropDestination(for: String.self) { ids, _ in
                    drop(ids, toDay: key)
                    return !ids.isEmpty
                }
            }
        }
        .accessibilityIdentifier("calendar.weekList")
    }

    private var weekKeys: [String] {
        guard let selected = PaceState.date(fromKey: selectedKey) else { return [selectedKey] }
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: selected)   // 1 = Sunday
        let mondayOffset = -( (weekday + 5) % 7 )
        guard let monday = cal.date(byAdding: .day, value: mondayOffset, to: selected) else { return [selectedKey] }
        return (0..<7).compactMap { offset in
            cal.date(byAdding: .day, value: offset, to: monday).map { PaceState.dayKey(for: $0) }
        }
    }

    // MARK: Month

    private var monthGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(monthTitle(selectedKey))
                .font(.paceHeading(30))
                .fontWeight(.bold)
                .foregroundStyle(theme.inkOnBackground)
                .accessibilityIdentifier("calendar.monthTitle")

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"], id: \.self) { d in
                        Text(d).font(.system(size: 10, weight: .bold)).foregroundStyle(PaceColor.softInk)
                            .frame(maxWidth: .infinity).frame(height: 24)
                            .overlay(Rectangle().stroke(PaceColor.waterMid.opacity(0.7), lineWidth: 0.5))
                    }
                }
                .background(PaceColor.white)
                let cells = monthCells
                let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, key in
                                monthCell(key)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("calendar.monthGrid")
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))

        }
    }

    @ViewBuilder private func monthCell(_ key: String?) -> some View {
        if let key {
            let list = instances(on: key)
            let isToday = key == PaceState.todayString
            let isSel = key == selectedKey
            Button {
                selectedKey = key
                mode = .day
            } label: {
                VStack(spacing: 4) {
                    Text(dayNumber(key))
                        .font(.paceBody(14)).fontWeight(isToday ? .bold : .regular)
                        .foregroundStyle(isToday ? PaceColor.white : PaceColor.pine)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(isToday ? PaceColor.pine : Color.clear))
                    HStack(spacing: 2) {
                        ForEach(Array(list.prefix(3).enumerated()), id: \.offset) { _, inst in
                            Circle().fill(dotColor(inst)).frame(width: 5, height: 5)
                        }
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(isSel ? PaceColor.waterLight.opacity(0.55) : PaceColor.white)
                .overlay(Rectangle().stroke(PaceColor.waterMid.opacity(0.7), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("calendar.cell.\(key)")
            .dropDestination(for: String.self) { ids, _ in
                drop(ids, toDay: key)
                return !ids.isEmpty
            }
        } else {
            Rectangle().fill(PaceColor.waterLight.opacity(0.3)).frame(maxWidth: .infinity).frame(height: 54)
                .overlay(Rectangle().stroke(PaceColor.waterMid.opacity(0.7), lineWidth: 0.5))
        }
    }

    /// Month heat: a busier day is a deeper wash of Water Light.
    private func heat(_ n: Int) -> Color {
        switch n {
        case 0: return PaceColor.white
        case 1: return PaceColor.waterLight.opacity(0.25)
        case 2: return PaceColor.waterLight.opacity(0.45)
        default: return PaceColor.waterLight.opacity(0.7)
        }
    }

    /// The month's cells, Monday-first, blanks as nil.
    private var monthCells: [String?] {
        guard let anchor = PaceState.date(fromKey: selectedKey) else { return [] }
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month], from: anchor)
        comps.day = 1
        guard let first = cal.date(from: comps),
              let dayCount = cal.range(of: .day, in: .month, for: first)?.count else { return [] }
        let firstWeekday = cal.component(.weekday, from: first)   // 1 = Sunday
        let blanks = (firstWeekday + 5) % 7
        var cells: [String?] = Array(repeating: nil, count: blanks)
        for day in 1...dayCount {
            comps.day = day
            if let date = cal.date(from: comps) {
                cells.append(PaceState.dayKey(for: date))
            }
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    // MARK: Words from data (dates are data, not app words)

    private func dayTitle(_ key: String) -> String {
        guard let date = PaceState.date(fromKey: key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_AU")
        f.dateFormat = "EEEE d MMM"
        return f.string(from: date)
    }

    private func monthTitle(_ key: String) -> String {
        guard let date = PaceState.date(fromKey: key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_AU")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date)
    }

    private func dayNumber(_ key: String) -> String {
        String(key.suffix(2).drop(while: { $0 == "0" }).isEmpty ? "0" : String(key.suffix(2).drop(while: { $0 == "0" })))
    }

    private func dotColor(_ inst: PaceInstance) -> Color {
        CategoryKit.color(for: inst.task.color, categoryID: inst.task.category)
    }
}

private struct CalendarEventBlock: View {
    let instance: PaceInstance
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            if let icon = instance.task.icon, !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
            }
            Text(instance.displayTitle)
                .font(.paceBody(11))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if instance.displayDurationMin >= 45 {
                Text("\(Int(instance.displayDurationMin))m")
                    .font(.paceBody(9))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.softInk)
            }
            if instance.task.essential {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(PaceColor.pine)
            }
            if instance.status == "done" {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PaceColor.green)
            }
        }
        .padding(.horizontal, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(tint.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(tint.opacity(0.35), lineWidth: 1))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(tint)
                .frame(width: 4)
                .padding(.vertical, 3)
        }
        .opacity(instance.status == "done" ? 0.62 : 1)
    }
}
