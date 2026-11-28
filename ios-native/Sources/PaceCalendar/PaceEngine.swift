import Foundation

/// The mockup v8 logic, ported 1:1 from the approved mockup
/// (src/b.js plan(), j.js learn(), e.js sizes(), f.js goal math).
/// Pure Foundation: no UI, no network, no state store.
enum PaceMood: String, CaseIterable {
    case bad, ok, great
    var label: String { self == .bad ? "Bad" : (self == .ok ? "Ok" : "Great") }
    var sizeWord: String { self == .bad ? "Short" : (self == .ok ? "Regular" : "Big") }
    var sub: String { self == .bad ? "bare minimum" : (self == .ok ? "steady" : "room to grow") }
    /// Maps the real app's stored feeling keys.
    init(feeling: String?) {
        switch feeling { case "low": self = .bad; case "full": self = .great; default: self = .ok }
    }
    var feeling: String { self == .bad ? "low" : (self == .ok ? "steady" : "full") }
}

struct PlanTask: Identifiable {
    var id: String
    var title: String
    var fixed: Bool = false
    var at: Int = 0          // fixed start, minutes after midnight
    var regular: Int         // m
    var small: Int           // s  (Bad day)
    var big: Int?            // g  (Great day)
    var tier: Int = 1        // 0 must, 1 should, 2 bonus
    var after: Int = 0
    var parked: Bool = false
    var doneStart: Int? = nil
    var doneDuration: Int? = nil
}

struct PlacedTask: Identifiable {
    var task: PlanTask
    var minutes: Int
    var start: Int
    var end: Int
    var id: String { task.id }
}

struct DayPlan {
    var items: [PlacedTask]
    var parked: [PlanTask]
    var now: Int
    var remaining: Int
    var capacity: Int
}

enum PaceEngine {
    static let capacity: [PaceMood: Int] = [.bad: 150, .ok: 260, .great: 380]
    static let rtKey = "pace.rt"
    static let defaultRT = 1.4

    /// Your pace number. Default 1.4, kept between 1.0 and 2.2.
    static var rt: Double {
        get { let v = UserDefaults.standard.double(forKey: rtKey); return v == 0 ? defaultRT : v }
        set { UserDefaults.standard.set(min(2.2, max(1.0, (newValue * 100).rounded() / 100)), forKey: rtKey) }
    }

    /// After a task is done: Quicker (0.8) x0.94, Right (1) same, Longer (1.3) x1.08.
    @discardableResult
    static func learn(_ factor: Double) -> Double {
        let r = rt
        rt = r * (factor == 1 ? 1 : (factor < 1 ? 0.94 : 1.08))
        return rt
    }

    /// Pace plans = your guess x your pace number, rounded to 5.
    static func paceMinutes(guess: Int, rt: Double = PaceEngine.rt) -> Int {
        max(5, Int((Double(guess) * rt / 5).rounded()) * 5)
    }
    /// What a step costs for real = size x pace number.
    static func realMinutes(_ size: Int, rt: Double = PaceEngine.rt) -> Int {
        max(1, Int((Double(size) * rt).rounded()))
    }

    /// Goal step sizes from the minutes chosen: Bad 1/5 (min 1), Ok as chosen, Great 2.5x rounded to 5.
    static func sizes(_ m: Int) -> (bad: Int, ok: Int, great: Int) {
        let g = Int((Double(m) * 2.5 / 5).rounded()) * 5
        return (max(1, Int((Double(m) / 5).rounded())), m, g == 0 ? m * 2 : g)
    }
    static func size(_ m: Int, mood: PaceMood) -> Int {
        let s = sizes(m); return mood == .bad ? s.bad : (mood == .ok ? s.ok : s.great)
    }

    /// Task sizes from a guess: Bad = max(3, guess/4), Regular = guess x pace, Great = 1.5 x regular.
    static func taskSizes(guess: Int, rt: Double = PaceEngine.rt) -> (bad: Int, ok: Int, great: Int) {
        let reg = paceMinutes(guess: guess, rt: rt)
        return (max(3, Int((Double(guess) / 4).rounded())), reg, Int((Double(reg) * 1.5 / 5).rounded()) * 5)
    }

    /// Steps in a goal: days / 4 (every day), / 5 (weekdays), / 7 (Mon Wed Fri); 5...10.
    static func stepCount(days: Int, how: String) -> Int {
        let per = how == "weekdays" ? 5.0 : (how == "three" ? 7.0 : 4.0)
        return min(10, max(5, Int((Double(days) / per).rounded())))
    }

    static func minutes(_ t: PlanTask, mood: PaceMood) -> Int {
        if mood == .bad { return t.small }
        if mood == .great, let g = t.big, g > 0 { return g }
        return t.regular
    }

    /// The day planner. Fixed things never move. Others flow around them with
    /// breathing gaps. Over the daily limit, tasks are parked (never lost).
    static func plan(_ tasks: [PlanTask], mood: PaceMood, now: Int, buffers: Bool = true) -> DayPlan {
        let live = tasks.filter { !$0.parked }
        let keep = live.filter { $0.fixed || $0.tier <= 1 || mood == .great }
        let fixed = keep.filter { $0.fixed }.map { PlacedTask(task: $0, minutes: $0.regular, start: $0.at, end: $0.at + $0.regular) }
        let doneFlex = live.filter { !$0.fixed && $0.doneStart != nil }.map { t -> PlacedTask in
            let s = t.doneStart ?? 0
            return PlacedTask(task: t, minutes: t.regular, start: s, end: s + (t.doneDuration ?? t.regular))
        }
        let todo = keep.filter { !$0.fixed && $0.doneStart == nil }.sorted { $0.tier < $1.tier }
        var cur = Int((Double(now) / 5).rounded(.up)) * 5
        let buf = buffers ? 10 : 0
        var out = fixed + doneFlex
        func rem() -> Int { out.filter { $0.end > now && $0.task.doneStart == nil }.reduce(0) { $0 + $1.minutes } }
        let keepIds = Set(keep.map { $0.id })
        var parked = live.filter { !keepIds.contains($0.id) && $0.doneStart == nil }
        let cap = capacity[mood] ?? 260
        for t in todo {
            let d = minutes(t, mood: mood)
            if rem() + d > cap { parked.append(t); continue }
            var c = max(cur, t.after), ok = false, g = 0
            while !ok && g < 30 {
                g += 1; ok = true
                for f in fixed where c < f.end && c + d > f.start { c = f.end + buf; ok = false }
            }
            if c + d > 1320 { parked.append(t); continue }
            out.append(PlacedTask(task: t, minutes: d, start: c, end: c + d))
            cur = c + d + buf
        }
        out.sort { $0.start < $1.start }
        return DayPlan(items: out, parked: parked + tasks.filter { $0.parked }, now: now, remaining: rem(), capacity: cap)
    }

    /// Streak counted from the end of a 7-day row; one shield keeps it after one miss.
    static func streak(_ week: [Bool], shield: Bool = false) -> Int {
        var n = 0, used = false
        for i in stride(from: week.count - 1, through: 0, by: -1) {
            if week[i] { n += 1 } else if shield && !used && n > 0 { used = true } else { break }
        }
        return n
    }

    static func clock(_ m: Int) -> String {
        let h = (m / 60) % 24, mm = m % 60
        return "\(h % 12 == 0 ? 12 : h % 12):" + String(format: "%02d", mm) + (h >= 12 ? "pm" : "am")
    }
    static func duration(_ m: Int) -> String {
        m >= 60 ? "\(m / 60)h" + (m % 60 > 0 ? " \(m % 60)m" : "") : "\(m) min"
    }
}
