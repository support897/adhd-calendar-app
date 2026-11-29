import SwiftUI

struct CalendarYearsStrip: View {
    let currentYear: Int
    let selectedYear: Int
    let onPick: (Int) -> Void

    private var years: [Int] { Array((currentYear - 3)...(currentYear + 5)) }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(years, id: \.self) { year in
                    Button { onPick(year) } label: {
                        Text(String(year))
                            .font(.paceBody(14)).fontWeight(.bold)
                            .foregroundStyle(selectedYear == year ? PaceColor.white : PaceColor.pine)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(selectedYear == year ? PaceColor.waterDeep : PaceColor.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calendar.yearChoice.\(year)")
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("calendar.yearsStrip")
    }
}

struct CalendarYearsView: View {
    @EnvironmentObject private var theme: ThemeStore

    let year: Int
    let selectedDay: String
    let dayInstances: (String) -> [PaceInstance]
    let onPick: (String) -> Void
    let onDrop: (String, [String]) -> Void

    private let monthColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]
    private let dayColumns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(year))
                .font(.paceHeading(28)).fontWeight(.bold)
                .foregroundStyle(theme.inkOnBackground)
                .accessibilityIdentifier("calendar.yearTitle")
            LazyVGrid(columns: monthColumns, spacing: 8) {
                ForEach(1...12, id: \.self) { month in
                    monthCard(month)
                }
            }
            .accessibilityIdentifier("calendar.yearGrid")
        }
    }

    private func monthCard(_ month: Int) -> some View {
        let cells = monthDays(month)
        let name = Calendar.current.monthSymbols[month - 1]
        return VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.paceBody(11)).fontWeight(.bold)
                .foregroundStyle(PaceColor.waterDeep)
                .lineLimit(1)
            LazyVGrid(columns: dayColumns, spacing: 1) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, key in
                    dayCell(key)
                }
            }
        }
        .padding(6)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(PaceColor.waterMid.opacity(0.45), lineWidth: 1))
        .accessibilityIdentifier("calendar.yearMonth.\(month)")
    }

    @ViewBuilder
    private func dayCell(_ key: String?) -> some View {
        if let key {
            let items = dayInstances(key)
            let isToday = key == PaceState.todayString
            let isSelected = key == selectedDay
            Button { onPick(key) } label: {
                VStack(spacing: 1) {
                    Text(String(Int(key.suffix(2)) ?? 0))
                        .font(.system(size: 9, weight: isToday ? .bold : .medium))
                        .foregroundStyle(isToday ? PaceColor.white : theme.inkOnCard)
                        .frame(width: 16, height: 14)
                        .background(Circle().fill(isToday ? PaceColor.pine : Color.clear))
                    HStack(spacing: 1) {
                        ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { _, item in
                            Circle().fill(CategoryKit.color(for: item.task.color, categoryID: item.task.category))
                                .frame(width: 3, height: 3)
                        }
                    }
                    .frame(height: 3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 20)
                .background(isSelected ? PaceColor.waterLight.opacity(0.35) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("calendar.yearDay.\(key)")
            .dropDestination(for: String.self) { ids, _ in
                onDrop(key, ids)
                return !ids.isEmpty
            }
        } else {
            Color.clear.frame(height: 20)
        }
    }

    private func monthDays(_ month: Int) -> [String?] {
        let calendar = Calendar.current
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let count = calendar.range(of: .day, in: .month, for: first)?.count else { return [] }
        let leading = (calendar.component(.weekday, from: first) + 5) % 7
        var days: [String?] = Array(repeating: nil, count: leading)
        for day in 1...count {
            days.append(String(format: "%04d-%02d-%02d", year, month, day))
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }
}
