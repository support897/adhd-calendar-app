import Foundation

enum RepeatKit {
    enum Preset: String, CaseIterable, Identifiable, Hashable {
        case daily
        case weekdays
        case weekly
        case monthly
        case never
        case custom

        var id: String { rawValue }
        var title: String {
            switch self {
            case .daily: return "Daily"
            case .weekdays: return "Weekdays"
            case .weekly: return "Weekly"
            case .monthly: return "Monthly"
            case .never: return "Never"
            case .custom: return "Custom…"
            }
        }
    }

    enum Filter: String, CaseIterable, Identifiable, Hashable {
        case daily
        case weekly
        case monthly
        case custom
        case all

        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    enum Unit: String, CaseIterable, Identifiable, Hashable {
        case days
        case weeks
        case months

        var id: String { rawValue }
    }

    enum End: String, CaseIterable, Identifiable, Hashable {
        case never
        case onDate
        case afterCount

        var id: String { rawValue }
        var title: String {
            switch self {
            case .never: return "Never"
            case .onDate: return "On a date"
            case .afterCount: return "After N times"
            }
        }
    }

    struct CustomRule {
        var interval: Int = 2
        var unit: Unit = .weeks
        var weekdays: Set<Int> = [1, 3]
        var end: End = .never
        var endDate: String = PaceState.todayString
        var count: Int = 10

        func encoded() -> String {
            let amount = max(1, interval)
            var value = "every \(amount) \(unit.rawValue)"
            if unit == .weeks && !weekdays.isEmpty {
                value += ";days=" + weekdays.sorted().map(String.init).joined(separator: ",")
            }
            switch end {
            case .never:
                break
            case .onDate:
                value += ";until=\(endDate)"
            case .afterCount:
                value += ";count=\(max(1, count))"
            }
            return value
        }
    }

    static func rule(for preset: Preset, custom: CustomRule) -> String? {
        switch preset {
        case .daily: return "every day"
        case .weekdays: return "every weekday"
        case .weekly: return "every week"
        case .monthly: return "every month"
        case .never: return nil
        case .custom: return custom.encoded()
        }
    }

    static func customRule(from raw: String) -> CustomRule {
        var custom = CustomRule()
        let parts = raw.lowercased().split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        if let frequency = parts.first, let cadence = cadence(from: frequency) {
            custom.interval = cadence.amount
            custom.unit = cadence.unit
            if cadence.unit == .weeks { custom.weekdays = [] }
        } else if let frequency = parts.first, frequency.hasPrefix("days:") {
            custom.interval = 1
            custom.unit = .weeks
            custom.weekdays = Set(frequency.dropFirst(5).split(separator: ",").compactMap { Int($0) })
        } else if let frequency = parts.first, frequency.hasPrefix("every ") {
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            let dayName = String(frequency.dropFirst(6))
            if let weekday = names.firstIndex(of: dayName) {
                custom.interval = 1
                custom.unit = .weeks
                custom.weekdays = [weekday]
            }
        }
        for option in parts.dropFirst() {
            if option.hasPrefix("days=") {
                custom.weekdays = Set(option.dropFirst(5).split(separator: ",").compactMap { Int($0) })
            } else if option.hasPrefix("until=") {
                custom.end = .onDate
                custom.endDate = String(option.dropFirst(6))
            } else if option.hasPrefix("count="), let count = Int(option.dropFirst(6)) {
                custom.end = .afterCount
                custom.count = max(1, count)
            }
        }
        return custom
    }

    static func filter(_ filter: Filter, matches rule: String?, baseKey: String,
                       dayKey: String, calendar: Calendar = .current) -> Bool {
        guard filter != .all else { return true }
        guard let rule else { return false }
        return category(for: rule) == filter
    }

    static func category(for rule: String) -> Filter {
        let parts = rule.lowercased().split(separator: ";", omittingEmptySubsequences: false)
        let frequency = String(parts.first ?? "")
        if frequency == "every day" { return .daily }
        if frequency == "every weekday" || frequency == "every weekend" { return .weekly }
        if frequency == "every week" || frequency == "every 2 weeks" || frequency.hasPrefix("days:") {
            return .weekly
        }
        if frequency == "every month" {
            return .monthly
        }
        if frequency.hasPrefix("every "), frequency.contains(" monday") || frequency.contains(" tuesday")
            || frequency.contains(" wednesday") || frequency.contains(" thursday")
            || frequency.contains(" friday") || frequency.contains(" saturday") || frequency.contains(" sunday") {
            return .weekly
        }
        if let cadence = cadence(from: frequency) {
            switch cadence.unit {
            case .days: return cadence.amount == 1 ? .daily : .custom
            case .weeks: return .weekly
            case .months: return .monthly
            }
        }
        return .custom
    }

    static func matches(rule: String?, baseKey: String, dayKey: String,
                        calendar: Calendar = .current) -> Bool {
        guard let rule else { return dayKey == baseKey }
        guard dayKey >= baseKey,
              let base = PaceState.date(fromKey: baseKey, calendar: calendar),
              let day = PaceState.date(fromKey: dayKey, calendar: calendar) else { return false }
        let parts = rule.lowercased().split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        guard let frequency = parts.first, !frequency.isEmpty else { return false }

        var until: String?
        var count: Int?
        var selectedDays: Set<Int> = []
        for option in parts.dropFirst() {
            if option.hasPrefix("until=") {
                until = String(option.dropFirst(6))
            } else if option.hasPrefix("count=") {
                count = Int(option.dropFirst(6))
            } else if option.hasPrefix("days=") {
                selectedDays = Set(option.dropFirst(5).split(separator: ",").compactMap { Int($0) })
            }
        }
        if let until, dayKey > until { return false }
        guard occurs(frequency: frequency, base: base, day: day,
                     selectedDays: selectedDays, calendar: calendar) else { return false }
        guard let count, count > 0 else { return true }
        return occurrenceCount(frequency: frequency, base: base, through: day,
                               selectedDays: selectedDays, stopAt: count, calendar: calendar) <= count
    }

    private static func occurrenceCount(frequency: String, base: Date, through end: Date,
                                        selectedDays: Set<Int>, stopAt: Int, calendar: Calendar) -> Int {
        guard let dayDiff = calendar.dateComponents([.day], from: base, to: end).day,
              dayDiff >= 0 else { return 0 }
        let maxDays = min(dayDiff, 200_000)
        var total = 0
        for offset in 0...maxDays {
            guard let date = calendar.date(byAdding: .day, value: offset, to: base) else { continue }
            if occurs(frequency: frequency, base: base, day: date,
                      selectedDays: selectedDays, calendar: calendar) {
                total += 1
                if total > stopAt { return total }
            }
        }
        return total
    }

    private static func occurs(frequency: String, base: Date, day: Date,
                               selectedDays: Set<Int>, calendar: Calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: day) - 1
        let baseWeekday = calendar.component(.weekday, from: base) - 1
        let dayOffset = calendar.dateComponents([.day], from: base, to: day).day ?? 0
        switch frequency {
        case "every day": return true
        case "every weekday": return weekday >= 1 && weekday <= 5
        case "every weekend": return weekday == 0 || weekday == 6
        case "every week": return weekday == baseWeekday
        case "every 2 weeks": return weekday == baseWeekday && dayOffset % 14 == 0
        case "every month": return monthlyMatch(base: base, day: day, interval: 1, calendar: calendar)
        case "every year": return yearlyMatch(base: base, day: day, calendar: calendar)
        default:
            if frequency.hasPrefix("days:") {
                let days = Set(frequency.dropFirst(5).split(separator: ",").compactMap { Int($0) })
                return days.contains(weekday)
            }
            if frequency.hasPrefix("every ") {
                let name = String(frequency.dropFirst(6))
                let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
                if let index = names.firstIndex(of: name) { return weekday == index }
            }
            if let cadence = cadence(from: frequency) {
                switch cadence.unit {
                case .days:
                    return dayOffset % cadence.amount == 0
                case .weeks:
                    let weekOffset = dayOffset / 7
                    guard weekOffset % cadence.amount == 0 else { return false }
                    return selectedDays.isEmpty ? weekday == baseWeekday : selectedDays.contains(weekday)
                case .months:
                    return monthlyMatch(base: base, day: day, interval: cadence.amount, calendar: calendar)
                }
            }
            return false
        }
    }

    private static func cadence(from frequency: String) -> (amount: Int, unit: Unit)? {
        let pattern = "^every ([0-9]+) (days|weeks|months)$"
        guard let expression = try? NSRegularExpression(pattern: pattern),
              let match = expression.firstMatch(in: frequency, range: NSRange(frequency.startIndex..., in: frequency)),
              let amountRange = Range(match.range(at: 1), in: frequency),
              let unitRange = Range(match.range(at: 2), in: frequency),
              let amount = Int(frequency[amountRange]), let unit = Unit(rawValue: String(frequency[unitRange])) else {
            return nil
        }
        return (max(amount, 1), unit)
    }

    private static func monthlyMatch(base: Date, day: Date, interval: Int, calendar: Calendar) -> Bool {
        let baseParts = calendar.dateComponents([.year, .month, .day], from: base)
        let dayParts = calendar.dateComponents([.year, .month, .day], from: day)
        guard let baseYear = baseParts.year, let baseMonth = baseParts.month,
              let dayYear = dayParts.year, let dayMonth = dayParts.month,
              let baseDay = baseParts.day, let candidateDay = dayParts.day else { return false }
        let monthDiff = (dayYear - baseYear) * 12 + dayMonth - baseMonth
        guard monthDiff >= 0, monthDiff % interval == 0 else { return false }
        let last = calendar.range(of: .day, in: .month, for: day)?.count ?? 30
        return candidateDay == min(baseDay, last)
    }

    private static func yearlyMatch(base: Date, day: Date, calendar: Calendar) -> Bool {
        let baseParts = calendar.dateComponents([.month, .day], from: base)
        let dayParts = calendar.dateComponents([.month, .day], from: day)
        guard baseParts.month == dayParts.month,
              let baseDay = baseParts.day, let candidateDay = dayParts.day else { return false }
        let last = calendar.range(of: .day, in: .month, for: day)?.count ?? 30
        return candidateDay == min(baseDay, last)
    }
}
