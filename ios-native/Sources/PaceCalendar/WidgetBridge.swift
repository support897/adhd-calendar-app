import Foundation
import WidgetKit
import AudioToolbox
import UIKit

/// Publishes today's picture to the widgets (shared App Group).
enum WidgetBridge {
    @MainActor
    static func publish(state: PaceState) {
        let today = PaceState.todayString
        let adapted = DayAdapter.adaptDay(on: today, state: state)
        let next = adapted.visible.first
        let snap = WidgetSnapshot(
            nextTitle: next?.displayTitle ?? "Nothing left. Rest well.",
            nextTime: next?.task.time,
            done: adapted.done.count,
            total: adapted.done.count + adapted.visible.count,
            progress: DayAdapter.dayScore(adapted),
            week: WeekData.days(state).map { $0.score },
            updated: Date())
        snap.save()
        WidgetCenter.shared.reloadAllTimelines()
        WatchLink.shared.push(state: state)
        tickFeedbackIfNeeded(state: state, day: today)
    }

    @MainActor
    private static func tickFeedbackIfNeeded(state: PaceState, day: String) {
        let defaults = UserDefaults.standard
        let key = "pace.notif.tickSnapshot"
        let current = Set(DayAdapter.instances(on: day, state: state)
            .filter { $0.status == "done" }
            .map { $0.id })
        guard let saved = defaults.stringArray(forKey: key) else {
            defaults.set(Array(current).sorted(), forKey: key)
            return
        }
        let previous = Set(saved)
        defaults.set(Array(current).sorted(), forKey: key)
        guard !current.subtracting(previous).isEmpty else { return }
        let enabled = defaults.object(forKey: "pace.notif.soundBuzz") as? Bool ?? true
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1104)
    }
}
