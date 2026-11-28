import SwiftUI
import AudioToolbox

/// A small system chime after a task is ticked.
enum TodayChime {
    static func play() {
        AudioServicesPlaySystemSound(1057)
    }
}

/// One sheet at a time on Today.
enum TodaySheetRoute: Identifiable {
    case task(PaceInstance)
    case parked([PaceInstance])
    case tooBig(PaceInstance)
    case celebrate(PaceInstance)
    case welcomeBack([PaceTask])

    var id: String {
        switch self {
        case .task(let item): return "task-\(item.id)"
        case .parked: return "parked"
        case .tooBig(let item): return "too-big-\(item.id)"
        case .celebrate(let item): return "celebrate-\(item.id)"
        case .welcomeBack(let tasks): return "welcome-\(tasks.map(\.id).joined(separator: "-"))"
        }
    }
}

struct MoodFace: View {
    let mood: PaceMood
    var size: CGFloat = 32
    var color: Color = PaceColor.pine

    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 1.8)
            HStack(spacing: size * 0.22) {
                Circle().fill(color).frame(width: size * 0.08, height: size * 0.08)
                Circle().fill(color).frame(width: size * 0.08, height: size * 0.08)
            }
            .offset(y: -size * 0.12)
            MoodMouth(mood: mood)
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: size * 0.42, height: size * 0.18)
                .offset(y: size * 0.17)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct MoodMouth: Shape {
    let mood: PaceMood

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch mood {
        case .bad:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY),
                              control: CGPoint(x: rect.midX, y: rect.minY))
        case .ok:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        case .great:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                              control: CGPoint(x: rect.midX, y: rect.maxY))
        }
        return path
    }
}

struct TodayProgressBlock: View {
    let day: AdaptedDay
    let habits: [PaceHabit]
    let dayKey: String

    private var total: Int { day.visible.count + day.done.count }
    private var progress: Double {
        guard total > 0 else { return 0 }
        return Double(day.done.count) / Double(total)
    }

    var body: some View {
        PaceCard {
            HStack(spacing: 13) {
                ZStack {
                    Circle().stroke(PaceColor.lineMist, lineWidth: 7)
                    Circle().trim(from: 0, to: max(progress, 0.001))
                        .stroke(PaceColor.stillWater,
                                style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(day.done.count)/\(total)")
                        .font(.paceBody(11)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: 58, height: 58)
                .accessibilityLabel("\(day.done.count) of \(total) done")

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(day.done.count) done today")
                        .font(.paceHeading(17)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.pine)
                        .accessibilityIdentifier("today.progressLine")
                    HStack(spacing: 5) {
                        ForEach(habits.prefix(8)) { habit in
                            Circle()
                                .fill(habit.days[dayKey] == true ? PaceColor.sage : PaceColor.porcelain)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().stroke(PaceColor.waterMid.opacity(0.6), lineWidth: 0.8))
                        }
                    }
                    .accessibilityIdentifier("today.habitDots")
                }
                Spacer(minLength: 0)
                Image("Mark").resizable().scaledToFit().frame(width: 36, height: 36)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.progress")
    }
}

struct TodayTimeline: View {
    let items: [PaceInstance]
    let now: Int
    let onToggle: (PaceInstance) -> Void
    let onOpen: (PaceInstance) -> Void

    private enum Entry: Identifiable {
        case task(PaceInstance)
        case breathing(Int, Int)
        case now(Int)

        var id: String {
            switch self {
            case .task(let item): return "task-\(item.id)"
            case .breathing(let index, _): return "breathing-\(index)"
            case .now: return "now"
            }
        }
    }

    private var entries: [Entry] {
        var result: [Entry] = []
        var previousEnd: Int? = nil
        var hasNow = false
        for (index, item) in items.enumerated() {
            let start = item.plannedStartMinute ?? now
            let length = Int(item.plannedDurationMin ?? item.displayDurationMin)
            if !hasNow && start > now {
                result.append(.now(now))
                hasNow = true
            }
            if let previousEnd, start > now {
                let gap = start - max(previousEnd, now)
                if gap >= 10 { result.append(.breathing(index, gap)) }
            }
            result.append(.task(item))
            previousEnd = start + length
        }
        if !hasNow { result.append(.now(now)) }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Today").font(.paceHeading(18)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.pine)
                Spacer()
                Label("Fixed stays", systemImage: "lock.fill")
                    .font(.paceBody(10)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.softInk)
            }
            if items.isEmpty {
                Text("All done. Rest counts.")
                    .font(.paceBody(14)).foregroundStyle(PaceColor.softInk)
                    .padding(.vertical, 8)
            }
            ForEach(entries) { entry in
                switch entry {
                case .task(let item):
                    HStack(spacing: 8) {
                        Circle().fill(item.isFixed ? PaceColor.pine : PaceColor.stillWater)
                            .frame(width: 9, height: 9)
                        TaskRow(instance: item,
                                onToggle: { onToggle(item) },
                                onSelect: { onOpen(item) })
                            .padding(.horizontal, 8)
                            .background(PaceColor.white)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(item.isFixed ? PaceColor.pine.opacity(0.5) : PaceColor.lineMist,
                                        lineWidth: item.isFixed ? 1.3 : 1))
                    }
                case .breathing(_, let minutes):
                    HStack(spacing: 7) {
                        Image(systemName: "wind").font(.system(size: 11, weight: .semibold))
                        Text("\(minutes) min to breathe")
                            .font(.paceBody(10)).fontWeight(.semibold)
                        Capsule().fill(PaceColor.waterLight).frame(height: 1)
                    }
                    .foregroundStyle(PaceColor.softInk)
                    .padding(.leading, 18)
                    .accessibilityIdentifier("today.breathingGap")
                case .now(let minute):
                    HStack(spacing: 7) {
                        Text(PaceEngine.clock(minute))
                            .font(.paceBody(10)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.pine)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(PaceColor.sage.opacity(0.6))
                            .clipShape(Capsule())
                        Capsule().fill(PaceColor.sage).frame(height: 2)
                    }
                    .padding(.leading, 8)
                    .accessibilityIdentifier("today.now")
                }
            }
        }
        .accessibilityIdentifier("today.timeline")
    }
}

struct TodayWrapUpBanner: View {
    let count: Int
    let onMove: () -> Void
    let onKeep: () -> Void

    var body: some View {
        PaceCard {
            HStack(spacing: 10) {
                Image(systemName: "moon.fill").foregroundStyle(PaceColor.stillWater)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Wrap up").font(.paceHeading(16)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.pine)
                    Text("\(count) to move tomorrow")
                        .font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
                }
                Spacer(minLength: 4)
                Button("Move now", action: onMove)
                    .font(.paceBody(12)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.white)
                    .padding(.horizontal, 12).frame(minHeight: 40)
                    .background(PaceColor.stillWater).clipShape(Capsule())
                    .accessibilityIdentifier("today.wrap.move")
            }
            Button("Keep today", action: onKeep)
                .font(.paceBody(11)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.softInk)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .trailing)
                .accessibilityIdentifier("today.wrap.keep")
        }
        .accessibilityIdentifier("today.wrap")
    }
}

struct TodayTaskSheet: View {
    let instance: PaceInstance
    let mood: PaceMood
    let onStart: () -> Void
    let onDone: () -> Void
    let onTooBig: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var plannedMinutes: Int {
        Int(instance.plannedDurationMin ?? Double(PaceEngine.taskSizes(
            guess: max(1, Int(instance.task.durationMin.rounded()))).ok))
    }
    private var smallMinutes: Int {
        PaceEngine.taskSizes(guess: max(1, Int(instance.task.durationMin.rounded()))).bad
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image("SkipFront").resizable().scaledToFit().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(instance.displayTitle).font(.paceHeading(19)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.pine)
                        Text(taskTimeLine).font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
                    }
                    Spacer(minLength: 0)
                }
                if instance.isFixed {
                    Label("Won't move. Pace plans around it.", systemImage: "lock.fill")
                        .font(.paceBody(13)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.pine)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PaceColor.porcelain)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                } else {
                    HStack {
                        stat("You guess", "\(Int(instance.task.durationMin.rounded()))m")
                        Image(systemName: "arrow.right").foregroundStyle(PaceColor.waterMid)
                        stat("Pace plans", "\(plannedMinutes)m")
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "sparkle").foregroundStyle(PaceColor.stillWater)
                        Text(instance.task.minVersion ?? "Small: \(smallMinutes) min")
                            .font(.paceBody(13)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.pine)
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PaceColor.sage.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                Button(action: onTooBig) {
                    Label("What feels too big?", systemImage: "heart")
                        .font(.paceBody(14)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.waterDeep)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                HStack(spacing: 9) {
                    Button(action: onStart) {
                        Label("Start", systemImage: "play.fill")
                            .font(.paceBody(15)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(PaceColor.stillWater).clipShape(Capsule())
                    }
                    Button(action: onDone) {
                        Label(instance.status == "done" ? "Undo" : "Done",
                              systemImage: instance.status == "done" ? "arrow.uturn.backward" : "checkmark")
                            .font(.paceBody(15)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.pine)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(PaceColor.sage.opacity(0.35)).clipShape(Capsule())
                    }
                }
            }
            .padding(20)
        }
        .background(ThemedBackground())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("today.taskSheet")
    }

    private var taskTimeLine: String {
        let time = instance.plannedStartMinute.map(PaceEngine.clock) ?? instance.task.time ?? "Today"
        return "\(time) · \(plannedMinutes) min"
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
            Text(value).font(.paceHeading(20)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

struct WhatFeelsTooBigSheet: View {
    let instance: PaceInstance
    let onStart: () -> Void
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    @State private var words = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What feels too big?")
                .font(.paceHeading(22)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
            Text(instance.displayTitle)
                .font(.paceBody(14)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.softInk)
            TextEditor(text: $words)
                .font(.paceBody(16)).foregroundStyle(PaceColor.pine)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 92)
                .padding(8)
                .background(PaceColor.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if words.isEmpty {
                        Text("Say it messy…")
                            .font(.paceBody(16)).foregroundStyle(PaceColor.softInk)
                            .padding(.horizontal, 13).padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
            HStack(spacing: 10) {
                Button("Add to to-do") {
                    let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { session.addTodo(text: text) }
                    dismiss()
                }
                .buttonStyle(FocusPill(filled: false))
                Button("Start + 5 min", action: onStart)
                    .buttonStyle(FocusPill(filled: true))
            }
        }
        .padding(20)
        .background(ThemedBackground())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("today.tooBig")
    }
}

struct ParkedTasksSheet: View {
    let tasks: [PaceInstance]
    let onBringBack: (PaceInstance) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Parked, safe")
                    .font(.paceHeading(22)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.pine)
                Text("Safe for another day")
                    .font(.paceBody(13)).foregroundStyle(PaceColor.softInk)
                ForEach(tasks) { item in
                    PaceCard {
                        HStack(spacing: 10) {
                            Image(systemName: "pause.fill").foregroundStyle(PaceColor.waterDeep)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displayTitle).font(.paceBody(14)).fontWeight(.semibold)
                                    .foregroundStyle(PaceColor.pine)
                                Text("\(Int(item.plannedDurationMin ?? item.displayDurationMin)) min")
                                    .font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
                            }
                            Spacer(minLength: 0)
                            Button("Bring back") { onBringBack(item) }
                                .font(.paceBody(12)).fontWeight(.bold)
                                .foregroundStyle(PaceColor.waterDeep)
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("today.unpark.\(item.task.id)")
                        }
                    }
                }
                if tasks.isEmpty {
                    Text("Nothing parked.").font(.paceBody(14)).foregroundStyle(PaceColor.softInk)
                }
            }
            .padding(20)
        }
        .background(ThemedBackground())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("today.parkedSheet")
    }
}

struct PaceCelebrateSheet: View {
    let instance: PaceInstance
    let onLearn: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var learnedRT: Double?

    var body: some View {
        VStack(spacing: 12) {
            Image("SkipCelebrate").resizable().scaledToFit().frame(width: 94, height: 94)
                .accessibilityHidden(true)
            Text("That counts.")
                .font(.paceHeading(23)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
            Text("How long did it feel?")
                .font(.paceBody(14)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
            if let learnedRT {
                Text("Pace now plans ×\(String(format: "%.2f", learnedRT))")
                    .font(.paceBody(13)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(PaceColor.sage.opacity(0.35)).clipShape(Capsule())
                    .accessibilityIdentifier("today.paceLearning")
            } else {
                HStack(spacing: 8) {
                    learnButton("Quicker", icon: "hare.fill", factor: 0.8)
                    learnButton("Right", icon: "checkmark", factor: 1)
                    learnButton("Longer", icon: "clock", factor: 1.3)
                }
            }
            Text(instance.displayTitle)
                .font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
                .lineLimit(1)
            Button("Next thing") { dismiss() }
                .font(.paceBody(14)).fontWeight(.bold)
                .foregroundStyle(PaceColor.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(PaceColor.stillWater).clipShape(Capsule())
                .padding(.top, 3)
        }
        .padding(22)
        .background(ThemedBackground())
        .presentationDetents([.medium])
        .accessibilityIdentifier("today.celebrateSheet")
    }

    private func learnButton(_ title: String, icon: String, factor: Double) -> some View {
        Button {
            learnedRT = PaceEngine.learn(factor)
            onLearn()
        } label: {
            Label(title, systemImage: icon)
                .font(.paceBody(11)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(PaceColor.porcelain)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.learn.\(title.lowercased())")
    }
}

struct WelcomeBackSheet: View {
    let tasks: [PaceTask]
    let onStart: (PaceTask) -> Void
    @Environment(\.dismiss) private var dismiss

    private var first: PaceTask? {
        tasks.sorted { left, right in
            if left.essential != right.essential { return left.essential }
            if left.priority != right.priority { return left.priority > right.priority }
            return left.durationMin < right.durationMin
        }.first
    }

    var body: some View {
        VStack(spacing: 12) {
            Image("SkipFront").resizable().scaledToFit().frame(width: 76, height: 76)
                .accessibilityHidden(true)
            Text("Welcome back")
                .font(.paceHeading(23)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
            if !tasks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(Array(tasks.prefix(5))) { task in
                            Text(task.title)
                                .font(.paceBody(11)).fontWeight(.semibold)
                                .foregroundStyle(PaceColor.waterDeep)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(PaceColor.waterLight.opacity(0.3))
                                .clipShape(Capsule())
                        }
                    }
                }
                HStack(spacing: 7) {
                    Text("\(tasks.count) moved for you")
                        .font(.paceBody(12)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(PaceColor.sage.opacity(0.35)).clipShape(Capsule())
                    Label("Streak safe", systemImage: "shield.fill")
                        .font(.paceBody(11)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.pine)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(PaceColor.porcelain).clipShape(Capsule())
                }
                if let first {
                    VStack(spacing: 4) {
                        Text("Start tiny").font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
                        Text(first.title).font(.paceHeading(16)).fontWeight(.semibold)
                            .foregroundStyle(PaceColor.pine).lineLimit(2)
                        Text(first.minVersion ?? "Just open it")
                            .font(.paceBody(12)).foregroundStyle(PaceColor.softInk).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity).padding(13)
                    .background(PaceColor.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(PaceColor.waterMid, lineWidth: 1))
                    Button { onStart(first) } label: {
                        Label("Start small", systemImage: "play.fill")
                            .font(.paceBody(15)).fontWeight(.bold)
                            .foregroundStyle(PaceColor.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(PaceColor.stillWater).clipShape(Capsule())
                    }
                }
            } else {
                Text("Nothing left over")
                    .font(.paceBody(14)).foregroundStyle(PaceColor.softInk)
            }
            Button("Not now") { dismiss() }
                .font(.paceBody(13)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.softInk).frame(minHeight: 40)
        }
        .padding(20)
        .background(ThemedBackground())
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("today.welcomeBack")
    }
}
