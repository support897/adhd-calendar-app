import Foundation
import UserNotifications
import FirebaseAuth

/// ON-DEVICE LOCAL NOTIFICATIONS (skill pick of record for
/// P7: local-ios-push-notifications; task reminders stay on
/// by default, with a per-task reminder field and no global off switch).
/// Everything is scheduled on the device from her own state:
///   · the morning check-in, at her check-in time —
///   · a default five-minute nudge before upcoming task occurrences;
///   · leave-by alerts for fixed tasks she cannot move;
///   · habit cues, friend ticks, and an evening wrap-up;
///   · the older optional digest and day-done reminders.
/// NAMED: the closed-app PUSH server is PARKED by her word
/// (P7b) — there is no remote push in this app, no APNs
/// registration, by design. Local only.
enum NotificationScheduler {
    static let permissionDidChange = Notification.Name("pace.notificationPermissionDidChange")
    static let startCategory = "pace.category.start"
    static let leaveCategory = "pace.category.leave"
    static let moodCategory = "pace.category.mood"
    static let habitCategory = "pace.category.habit"
    static let friendCategory = "pace.category.friend"
    static let wrapCategory = "pace.category.wrap"

    private struct PlannedNotice {
        let placement: PlacedTask
        let task: PaceTask
    }

    static func registerCategories() {
        let start = UNNotificationAction(identifier: "pace.action.start", title: "Start", options: [.foreground])
        let snooze10 = UNNotificationAction(identifier: "pace.action.snooze10", title: "Snooze 10", options: [])
        let startGroup = UNNotificationCategory(identifier: startCategory, actions: [start, snooze10], intentIdentifiers: [], options: [])

        let onMyWay = UNNotificationAction(identifier: "pace.action.onMyWay", title: "On my way", options: [.foreground])
        let snooze5 = UNNotificationAction(identifier: "pace.action.snooze5", title: "Snooze 5", options: [])
        let leaveGroup = UNNotificationCategory(identifier: leaveCategory, actions: [onMyWay, snooze5], intentIdentifiers: [], options: [])

        let bad = UNNotificationAction(identifier: "pace.action.mood.bad", title: "Bad", options: [])
        let ok = UNNotificationAction(identifier: "pace.action.mood.ok", title: "Ok", options: [])
        let great = UNNotificationAction(identifier: "pace.action.mood.great", title: "Great", options: [])
        let moodGroup = UNNotificationCategory(identifier: moodCategory, actions: [bad, ok, great], intentIdentifiers: [], options: [])

        let openHabits = UNNotificationAction(identifier: "pace.action.openHabits", title: "Open habits", options: [.foreground])
        let habitLater = UNNotificationAction(identifier: "pace.action.habitLater", title: "Later", options: [])
        let habitGroup = UNNotificationCategory(identifier: habitCategory, actions: [openHabits, habitLater], intentIdentifiers: [], options: [])

        let openGoals = UNNotificationAction(identifier: "pace.action.openGoals", title: "Open goals", options: [.foreground])
        let cheerBack = UNNotificationAction(identifier: "pace.action.cheerBack", title: "Cheer back", options: [.foreground])
        let friendGroup = UNNotificationCategory(identifier: friendCategory, actions: [openGoals, cheerBack], intentIdentifiers: [], options: [])

        let moveNow = UNNotificationAction(identifier: "pace.action.moveNow", title: "Move now", options: [.foreground])
        let keepToday = UNNotificationAction(identifier: "pace.action.keepToday", title: "Keep today", options: [])
        let wrapGroup = UNNotificationCategory(identifier: wrapCategory, actions: [moveNow, keepToday], intentIdentifiers: [], options: [])

        UNUserNotificationCenter.current().setNotificationCategories([
            startGroup, leaveGroup, moodGroup, habitGroup, friendGroup, wrapGroup
        ])
    }

    static func requestPermission() async -> Bool {
        registerCategories()
        UNUserNotificationCenter.current().delegate = PaceNotifyDelegate.shared
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            NotificationCenter.default.post(name: permissionDidChange, object: nil)
            return granted
        } catch {
            print("Notification permission ended: \(error.localizedDescription)")
            return false
        }
    }

    static func setLeaveByPreference(taskID: String, enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: "pace.leaveBy.\(taskID)")
    }

    static func copyLeaveByPreference(fromTaskID: String, toTaskID: String) {
        let key = "pace.leaveBy.\(fromTaskID)"
        if let enabled = UserDefaults.standard.object(forKey: key) as? Bool {
            UserDefaults.standard.set(enabled, forKey: "pace.leaveBy.\(toTaskID)")
        }
    }

    private static func leaveByEnabled(for task: PaceTask) -> Bool {
        UserDefaults.standard.object(forKey: "pace.leaveBy.\(task.id)") as? Bool ?? task.essential
    }

    /// Rebuild the pending set from her state. Called when
    /// her state lands and after writes; identifiers are
    /// stable, so a rebuild replaces rather than stacks.
    static func reschedule(state: PaceState) async {
        let center = UNUserNotificationCenter.current()
        registerCategories()
        let defaults = UserDefaults.standard
        let settings = await center.notificationSettings()
        let checkinOn = enabled("pace.notif.morning", fallback: state.settings.notifCheckin)
        let wrapOn = enabled("pace.notif.moveLeftovers", fallback: true)
        let buddyOn = enabled("pace.notif.buddyTicks", fallback: true)
        let soundOn = enabled("pace.notif.soundBuzz", fallback: true)

        let pending = await center.pendingNotificationRequests()
        let preservedFriends = buddyOn
            ? Array(pending.filter { $0.identifier.hasPrefix("pace.friend.") }.prefix(20))
            : []
        let preservedFriendIDs = Set(preservedFriends.map { $0.identifier })
        let removeIDs = pending.map { $0.identifier }.filter { identifier in
            identifier.hasPrefix("pace.") && !preservedFriendIDs.contains(identifier)
        }
        center.removePendingNotificationRequests(withIdentifiers: removeIDs)

        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else { return }

        let today = PaceState.todayString
        let tomorrow = GoalPlanner.addDays(today, 1)
        let days: [String] = (0..<90).map { GoalPlanner.addDays(today, $0) }
        var requests: [UNNotificationRequest] = []

        // Morning check-in repeats at her saved local time.
        if checkinOn, clockParts(state.checkinTime) != nil {
            let content = notice(
                title: "How do you feel?",
                body: "Bad, Ok, or Great?",
                category: moodCategory,
                userInfo: [:],
                soundOn: soundOn)
            requests.append(UNNotificationRequest(
                identifier: "pace.checkin",
                content: content,
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: clockDateComponents(state.checkinTime), repeats: true)))
        }

        // Task reminders stay on. DayAdapter expands old and extended repeat rules.
        for day in days {
            let planByID = Dictionary(uniqueKeysWithValues: plannedNotices(on: day, state: state).map {
                ($0.task.id, $0.placement.start)
            })
            for instance in DayAdapter.instances(on: day, state: state) where instance.status != "done" {
                let task = instance.task
                let minute = planByID[task.id] ?? task.time.flatMap { clockMinute($0) } ?? 9 * 60
                guard let start = date(atMinute: minute, on: day) else { continue }
                let offsets = task.remind ?? [Double(max(state.settings.notifSetup, 0))]
                for offset in offsets {
                    let fire = start.addingTimeInterval(-max(offset, 0) * 60)
                    guard fire > Date() else { continue }
                    let minutes = max(0, Int(offset.rounded()))
                    let title = minutes == 0 ? "Starts now" : "Starts in \(minutes) min"
                    let duration = Int(task.durationMin.rounded())
                    let content = notice(
                        title: title,
                        body: "\(task.title) · \(duration) min",
                        category: startCategory,
                        userInfo: ["taskId": task.id, "dayKey": day],
                        soundOn: soundOn)
                    requests.append(UNNotificationRequest(
                        identifier: "pace.task.\(task.id).\(day).\(minutes)",
                        content: content,
                        trigger: calendarTrigger(for: fire)))
                }
            }
        }

        // Leave-by alerts stay on for fixed tasks.
        let travel = defaults.object(forKey: "pace.notif.travel") as? Int
            ?? defaults.object(forKey: "pace.leaveby.travel") as? Int ?? 15
        let buffer = defaults.object(forKey: "pace.notif.leaveBuffer") as? Int
            ?? defaults.object(forKey: "pace.leaveby.buffer") as? Int ?? 5
        for day in days {
            for item in DayAdapter.instances(on: day, state: state) where item.status != "done" {
                guard leaveByEnabled(for: item.task), let time = item.task.time,
                      let start = date(atClock: time, on: day) else { continue }
                let fire = start.addingTimeInterval(-Double(travel + buffer) * 60)
                guard fire > Date() else { continue }
                let content = notice(
                    title: "Leave by now",
                    body: "\(item.task.title) at \(PaceEngine.clock(clockMinute(time) ?? 0)) · \(travel) min travel",
                    category: leaveCategory,
                    userInfo: ["taskId": item.task.id, "dayKey": day],
                    soundOn: soundOn)
                requests.append(UNNotificationRequest(
                    identifier: "pace.leaveby.\(item.task.id).\(day)",
                    content: content,
                    trigger: calendarTrigger(for: fire)))
            }
        }

        // Habit cues use the real habit reminder times and repeat rules.
        for habit in state.habits where habit.remind && !habit.times.isEmpty {
            for (index, time) in habit.times.enumerated() {
                guard let parts = clockParts(time) else { continue }
                let weekdays: [Int?] = habitWeekdays(habit)
                for weekday in weekdays {
                    var components = DateComponents()
                    components.hour = parts.hour
                    components.minute = parts.minute
                    if let weekday { components.weekday = weekday }
                    let cue = [habit.tiny, "Smallest version counts."]
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    let content = notice(
                        title: "Habit: \(habit.name)",
                        body: cue,
                        category: habitCategory,
                        userInfo: ["habitId": habit.id, "habitTimeIndex": index],
                        soundOn: soundOn)
                    requests.append(UNNotificationRequest(
                        identifier: "pace.habit.\(habit.id).\(index).\(weekday ?? 0)",
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)))
                }
            }
        }

        // Evening wrap-up is only scheduled when an open, movable task
        // stands on today's real task list.
        if wrapOn {
            let open = DayAdapter.instances(on: today, state: state).filter {
                $0.status != "done" && !$0.task.essential && $0.task.repeatRule == nil && !$0.task.allDay
            }
            if !open.isEmpty,
               let fire = date(atClock: "19:30", on: today), fire > Date() {
                let ids = open.map { $0.task.id }
                let content = notice(
                    title: "Wrap up",
                    body: "\(open.count) not done. Pace moves them to tomorrow.",
                    category: wrapCategory,
                    userInfo: ["taskIds": ids, "dayKey": today, "tomorrowKey": tomorrow],
                    soundOn: soundOn)
                requests.append(UNNotificationRequest(
                    identifier: "pace.wrap.\(today)", content: content,
                    trigger: calendarTrigger(for: fire)))
            }
        }

        // Friend ticks are local banners based on recently completed
        // steps in her real shared goals. No remote push is used.
        if buddyOn, let uid = Auth.auth().currentUser?.uid {
            for goal in state.goals.compactMap({ $0.sharedGoalId }) {
                guard let shared = await SharedGoals.get(id: goal, uid: uid), shared.stepsLoaded else { continue }
                for step in shared.steps where step.status == "done"
                    && step.doneBy != nil && step.doneBy != uid {
                    guard let doneAt = step.doneAt else { continue }
                    let age = Date().timeIntervalSince1970 * 1000 - doneAt
                    guard age >= 0 && age < 24 * 60 * 60 * 1000 else { continue }
                    let seenKey = friendSeenKey(goal: goal, step: step.sid)
                    guard !defaults.bool(forKey: seenKey) else { continue }
                    let friend = shared.members[step.doneBy ?? ""]?.name
                    let name = friend.flatMap { $0.isEmpty ? nil : $0 } ?? "A friend"
                    let content = notice(
                        title: "\(name) ticked a step",
                        body: "\(shared.title): \(step.title). Your turn?",
                        category: friendCategory,
                        userInfo: ["goalId": goal, "stepId": step.sid],
                        soundOn: soundOn)
                    requests.append(UNNotificationRequest(
                        identifier: "pace.friend.\(goal).\(step.sid)", content: content, trigger: nil))
                }
            }
        }

        // Older optional reminders remain available and keep their saved
        // settings; new controls are mirrored under pace.notif.*.
        let digestOn = enabled("pace.notif.digest", fallback: state.settings.notifDigest)
        if digestOn {
            for (index, time) in state.settings.notifDigestTimes.enumerated() {
                let content = notice(title: "Your day, so far", body: "A calm look at what is left.",
                                     category: "", userInfo: [:], soundOn: soundOn)
                guard let fire = date(atClock: time, on: tomorrow) else { continue }
                requests.append(UNNotificationRequest(
                    identifier: "pace.digest.\(index)", content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: clockDateComponents(time), repeats: true)))
                _ = fire
            }
        }
        let doneOn = enabled("pace.notif.done", fallback: state.settings.notifDone)
        if doneOn {
            let content = notice(title: "Today, done", body: "The rest is parked for tomorrow.",
                                 category: "", userInfo: [:], soundOn: soundOn)
            let time = state.settings.notifDoneTime
            requests.append(UNNotificationRequest(
                identifier: "pace.done", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: clockDateComponents(time), repeats: true)))
        }

        // iOS keeps a small pending limit. Keep the earliest notices
        // first so the next moments stay visible.
        let ordered = requests.sorted { firstFireDate($0) < firstFireDate($1) }
        let requestLimit = max(0, 60 - preservedFriends.count)
        for request in ordered.prefix(requestLimit) {
            do {
                try await center.add(request)
                if request.identifier.hasPrefix("pace.friend."),
                   let goal = request.content.userInfo["goalId"] as? String,
                   let step = request.content.userInfo["stepId"] as? String {
                    defaults.set(true, forKey: friendSeenKey(goal: goal, step: step))
                }
            } catch {
                print("Notification schedule ended: \(error.localizedDescription)")
            }
        }
    }

    private static func plannedNotices(on day: String, state: PaceState) -> [PlannedNotice] {
        let instances = DayAdapter.instances(on: day, state: state).filter {
            $0.status != "done"
        }
        guard !instances.isEmpty else { return [] }
        let byID = Dictionary(uniqueKeysWithValues: instances.map { ($0.task.id, $0.task) })
        let tasks = instances.map { instance -> PlanTask in
            let task = instance.task
            let guess = max(1, Int(task.durationMin.rounded()))
            let sizes = PaceEngine.taskSizes(guess: guess)
            let at = task.time.flatMap { clockMinute($0) } ?? 0
            return PlanTask(
                id: task.id,
                title: task.title,
                fixed: task.essential,
                at: task.essential ? at : 0,
                regular: sizes.ok,
                small: sizes.bad,
                big: sizes.great,
                tier: task.priority >= 2 ? 0 : 1,
                after: task.essential ? 0 : at)
        }
        let now: Int
        if day == PaceState.todayString {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
            now = (parts.hour ?? 8) * 60 + (parts.minute ?? 0)
        } else {
            now = 8 * 60
        }
        let buffers = enabled("pace.buffer.on", fallback: enabled("pace.notif.buffers", fallback: true))
        let mood = PaceMood(feeling: state.feelings[day])
        let plan = PaceEngine.plan(tasks, mood: mood, now: now, buffers: buffers)
        return plan.items.compactMap { item in
            guard let task = byID[item.task.id] else { return nil }
            return PlannedNotice(placement: item, task: task)
        }
    }

    private static func notice(title: String, body: String, category: String,
                               userInfo: [AnyHashable: Any], soundOn: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.userInfo = userInfo
        content.sound = soundOn ? .default : nil
        return content
    }

    private static func enabled(_ key: String, fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    private static func friendSeenKey(goal: String, step: String) -> String {
        "pace.notif.friendSeen.\(goal).\(step)"
    }

    private static func habitWeekdays(_ habit: PaceHabit) -> [Int?] {
        if habit.freq == "pick", !habit.wdays.isEmpty, habit.wdays.count < 7 {
            return habit.wdays.map { Optional($0) }
        }
        if habit.freq == "weekly" {
            return [habit.wdays.first ?? Calendar.current.component(.weekday, from: Date())]
        }
        return [nil]
    }

    private static func clockParts(_ value: String) -> (hour: Int, minute: Int)? {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        return (parts[0], parts[1])
    }

    private static func clockMinute(_ value: String) -> Int? {
        guard let parts = clockParts(value) else { return nil }
        return parts.hour * 60 + parts.minute
    }

    private static func date(atClock clock: String, on day: String) -> Date? {
        guard let minute = clockMinute(clock) else { return nil }
        return date(atMinute: minute, on: day)
    }

    private static func date(atMinute minute: Int, on day: String) -> Date? {
        guard let dayDate = PaceState.date(fromKey: day) else { return nil }
        let clamped = max(0, minute)
        return Calendar.current.date(bySettingHour: (clamped / 60) % 24,
                                    minute: clamped % 60, second: 0, of: dayDate)
    }

    private static func calendarTrigger(for date: Date) -> UNCalendarNotificationTrigger {
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    private static func clockDateComponents(_ clock: String) -> DateComponents {
        let parts = clockParts(clock) ?? (hour: 8, minute: 0)
        var components = DateComponents()
        components.hour = parts.hour
        components.minute = parts.minute
        return components
    }

    private static func firstFireDate(_ request: UNNotificationRequest) -> Date {
        if let trigger = request.trigger as? UNCalendarNotificationTrigger,
           let date = trigger.nextTriggerDate() { return date }
        return Date.distantFuture
    }
}
