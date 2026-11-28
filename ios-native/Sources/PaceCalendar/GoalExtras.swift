import SwiftUI
import FirebaseFirestore

struct GoalExtraInfo {
    var why: String
    var minutes: Int
}

@MainActor
final class GoalExtras: ObservableObject {
    static let shared = GoalExtras()

    @Published private(set) var values: [String: GoalExtraInfo] = [:]
    private var loadedUID: String?
    private var loadingUID: String?

    func value(for goalID: String) -> GoalExtraInfo? { values[goalID] }

    func store(_ value: GoalExtraInfo, for goalID: String, uid: String? = nil) {
        values[goalID] = value
        if let uid {
            loadedUID = uid
            loadingUID = nil
        }
    }

    func reset() {
        values = [:]
        loadedUID = nil
        loadingUID = nil
    }

    func load(uid: String) async {
        guard loadedUID != uid, loadingUID != uid else { return }
        values = [:]
        loadingUID = uid
        let ref = Firestore.firestore().collection("users").document(uid)
            .collection("data").document("state")
        do {
            let snapshot = try await ref.getDocument()
            guard let json = snapshot.data()?["stateJson"] as? String,
                  let data = json.data(using: .utf8),
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                if loadingUID == uid { loadingUID = nil }
                return
            }
            var loaded: [String: GoalExtraInfo] = [:]
            for raw in root["goals"] as? [[String: Any]] ?? [] {
                guard let id = raw["id"] as? String else { continue }
                let why = raw["why"] as? String ?? ""
                let minutes = (raw["minutes"] as? NSNumber)?.intValue ?? 20
                loaded[id] = GoalExtraInfo(why: why, minutes: minutes)
            }
            if loadingUID == uid {
                values = loaded
                loadedUID = uid
                loadingUID = nil
            }
        } catch {
            print("Goal extras read ended: \(error.localizedDescription)")
            if loadingUID == uid { loadingUID = nil }
        }
    }
}

struct PaceSizeValues {
    let short: Int
    let regular: Int
    let big: Int

    init(goalMinutes: Int) {
        let sizes = PaceEngine.sizes(goalMinutes)
        short = sizes.bad
        regular = sizes.ok
        big = sizes.great
    }

    init(taskGuess: Int) {
        let sizes = PaceEngine.taskSizes(guess: taskGuess)
        short = sizes.bad
        regular = sizes.ok
        big = sizes.great
    }

    func minutes(for mood: PaceMood) -> Int {
        switch mood {
        case .bad: return short
        case .ok: return regular
        case .great: return big
        }
    }
}

struct PaceSizePreview: View {
    let values: PaceSizeValues
    var showPaceThinks: Bool = true

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PaceMood.allCases, id: \.rawValue) { mood in
                choice(mood)
            }
        }
    }

    private func choice(_ mood: PaceMood) -> some View {
        let minutes = values.minutes(for: mood)
        let real = PaceEngine.realMinutes(minutes)
        return VStack(spacing: 3) {
            Circle()
                .fill(colour(for: mood))
                .frame(width: 12, height: 12)
            Text(mood.label)
                .font(.paceBody(11)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
            Text(mood.sizeWord)
                .font(.paceBody(10)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.softInk)
            Text("\(minutes)m")
                .font(.paceHeading(14)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
            if showPaceThinks {
                Text("Pace thinks \(real) min")
                    .font(.paceBody(9)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.waterDeep)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("pace.size.\(mood.rawValue)")
    }

    private func colour(for mood: PaceMood) -> Color {
        switch mood {
        case .bad: return PaceColor.sage
        case .ok: return PaceColor.steady
        case .great: return PaceColor.stillWater
        }
    }
}

struct GoalMathCard: View {
    let minutes: Int

    private var planned: Int { PaceEngine.paceMinutes(guess: minutes) }
    private var paceText: String { String(format: "%.2g", PaceEngine.rt) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("How Pace works out your time")
                .font(.paceBody(13)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
            HStack(spacing: 4) {
                formulaValue("\(minutes)m", caption: "you say")
                Text("×").font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.softInk)
                formulaValue(paceText, caption: "your pace")
                Text("=").font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.softInk)
                formulaValue("\(planned)m", caption: "Pace plans")
            }
            Text("Step by your day: Bad 1/5 · Ok as set · Great 2.5x")
                .font(.paceBody(11)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .fixedSize(horizontal: false, vertical: true)
            PaceSizePreview(values: PaceSizeValues(goalMinutes: minutes))
        }
        .padding(12)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(PaceColor.lineMist, lineWidth: 1))
    }

    private func formulaValue(_ value: String, caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.paceHeading(16)).fontWeight(.bold)
                .foregroundStyle(PaceColor.waterDeep)
                .lineLimit(1).minimumScaleFactor(0.75)
            Text(caption).font(.paceBody(9)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.softInk)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct GoalStepSummary: View {
    let step: PaceTask
    let mood: PaceMood

    private var size: Int { PaceEngine.size(max(1, Int(step.durationMin.rounded())), mood: mood) }
    private var real: Int { PaceEngine.realMinutes(size) }
    private var title: String {
        switch mood {
        case .bad: return step.minVersion ?? "Just open it"
        case .ok: return step.title
        case .great: return step.fullVersion ?? "A big step"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(mood.sizeWord)
                .font(.paceBody(10)).fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(PaceColor.sage.opacity(0.35))
                .clipShape(Capsule())
            Text(title).font(.paceBody(12)).fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine).lineLimit(1)
            Spacer(minLength: 0)
            Text("Pace thinks \(real) min")
                .font(.paceBody(10)).fontWeight(.bold)
                .foregroundStyle(PaceColor.waterDeep)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(9)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct GoalProgressRing: View {
    let progress: Double
    let size: CGFloat
    let colour: Color
    var onColourBackground: Bool = false

    var body: some View {
        ZStack {
            Circle().stroke(onColourBackground ? Color.white.opacity(0.3) : PaceColor.lineMist, lineWidth: 7)
            Circle().trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(onColourBackground ? Color.white : colour,
                        style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((progress * 100).rounded()))%")
                .font(.paceBody(12)).fontWeight(.bold)
                .foregroundStyle(onColourBackground ? PaceColor.white : PaceColor.pine)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((progress * 100).rounded())) percent")
    }
}

struct GoalStepSizer: View {
    @EnvironmentObject private var session: SessionStore
    let goal: PaceGoal
    let step: PaceTask

    private var today: String { PaceState.todayString }
    private var mood: PaceMood { PaceMood(feeling: session.state?.feelings[today]) }
    private var regularMinutes: Int { max(1, Int(step.durationMin.rounded())) }
    private var sizeMinutes: Int { PaceEngine.size(regularMinutes, mood: mood) }
    private var realMinutes: Int { PaceEngine.realMinutes(sizeMinutes) }
    private var stepTitle: String {
        switch mood {
        case .bad: return step.minVersion ?? "Just open it"
        case .ok: return step.title
        case .great: return step.fullVersion ?? "A big step"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                ForEach(PaceMood.allCases, id: \.rawValue) { item in
                    moodButton(item)
                }
            }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stepTitle)
                        .font(.paceBody(14)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.pine)
                        .lineLimit(2)
                    Text("You'd guess \(sizeMinutes) min · Pace thinks \(realMinutes) min")
                        .font(.paceBody(11)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.softInk)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                Button(action: addToToday) {
                    Label("Today", systemImage: "plus")
                        .font(.paceBody(13)).fontWeight(.bold)
                        .foregroundStyle(PaceColor.white)
                        .padding(.horizontal, 13).frame(minHeight: 40)
                        .background(PaceColor.stillWater)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("goal.today")
            }
        }
        .padding(10)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func moodButton(_ item: PaceMood) -> some View {
        let size = PaceEngine.size(regularMinutes, mood: item)
        let isSelected = mood == item
        return Button {
            session.saveFeeling(dayKey: today, key: item.feeling)
        } label: {
            VStack(spacing: 2) {
                Circle().fill(colour(for: item)).frame(width: 12, height: 12)
                Text(item.sizeWord)
                    .font(.paceBody(10)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                Text("\(size)m")
                    .font(.paceBody(12)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
            }
            .frame(maxWidth: .infinity).frame(minHeight: 52)
            .background(isSelected ? colour(for: item).opacity(0.18) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? colour(for: item) : PaceColor.lineMist,
                        lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.label), \(item.sizeWord), \(size) minutes")
        .accessibilityIdentifier("goal.mood.\(item.rawValue)")
    }

    private func colour(for item: PaceMood) -> Color {
        switch item {
        case .bad: return PaceColor.sage
        case .ok: return PaceColor.steady
        case .great: return PaceColor.stillWater
        }
    }

    private func addToToday() {
        let category = goal.category ?? "other"
        let colour = GoalsView.categoryColours[category] ?? "#5B6BD5"
        var task = PaceTaskFactory.make(title: stepTitle, date: today, time: nil,
                                        durationMin: realMinutes,
                                        category: category, color: colour, source: "goal-step")
        task["icon"] = goal.icon ?? GoalsView.symbol(for: category)
        task["goalSourceId"] = goal.id
        task["goalSourceStepId"] = step.id
        task["sizeMood"] = mood.rawValue
        task["sizeMinutes"] = sizeMinutes
        session.addTask(task)
    }
}

extension SessionStore {
    func addPacedGoal(title: String, why: String, end: String, pace: String,
                      mins: Int, category: String, icon: String = "") {
        guard let uid = userID, let state else { return }
        let today = PaceState.todayString
        let plan = GoalPlanner.buildPlan(title: title, category: category,
                                         start: today, end: end, pace: pace, mins: mins)
        let goalID = UUID().uuidString.lowercased()
        let sizes = PaceEngine.sizes(mins)
        var workingState = state
        var stepDicts: [[String: Any]] = []
        for step in plan {
            let time = GoalPlanner.freeTime(on: step.date, durationMin: step.durationMin,
                                            state: workingState)
            var dict = PaceTaskFactory.make(title: step.title, date: step.date, time: time,
                                            durationMin: step.durationMin, goalId: goalID,
                                            category: category,
                                            color: GoalsView.categoryColours[category] ?? "#5B6BD5",
                                            source: "goal")
            let shortVersion = step.smallVersion ?? "Just open it"
            let bigVersion = step.fullVersion ?? "A big step"
            dict["minVersion"] = shortVersion
            dict["fullVersion"] = bigVersion
            dict["sizeShort"] = sizes.bad
            dict["sizeRegular"] = sizes.ok
            dict["sizeBig"] = sizes.great
            dict["weekStart"] = step.weekStart
            stepDicts.append(dict)
            workingState.tasks.append(PaceTask(
                id: (dict["id"] as? String) ?? "", title: step.title,
                date: step.date, time: time, durationMin: Double(step.durationMin),
                status: "todo", category: category, goalId: goalID,
                minVersion: shortVersion, fullVersion: bigVersion,
                weekStart: step.weekStart))
        }
        let cleanWhy = why.trimmingCharacters(in: .whitespacesAndNewlines)
        let goal: [String: Any] = [
            "id": goalID, "title": title, "start": today, "end": end,
            "pace": pace, "category": category, "icon": icon,
            "why": cleanWhy, "minutes": mins,
            "sizeRule": ["short": sizes.bad, "regular": sizes.ok, "big": sizes.great],
            "stepCount": plan.count,
        ]
        let extra = GoalExtraInfo(why: cleanWhy, minutes: mins)
        Task {
            if let fresh = await StateStore.addGoalWithPlan(uid: uid, goal: goal, steps: stepDicts) {
                applyFreshState(fresh)
                GoalExtras.shared.store(extra, for: goalID, uid: uid)
                await EventKitBridge.shared.sync(tasks: fresh.tasks)
            }
        }
    }
}
