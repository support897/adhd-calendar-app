import SwiftUI
import UserNotifications

// MARK: - Skip's short, kind tour

struct TourStep {
    let tab: String?
    let art: String
    let title: String
    let line: String
    let icon: String
}

private struct TourMood: Identifiable {
    let id: String
    let title: String
    let symbol: String

    static let all: [TourMood] = [
        TourMood(id: "low", title: "Bad", symbol: "cloud"),
        TourMood(id: "steady", title: "Ok", symbol: "face.smiling"),
        TourMood(id: "full", title: "Great", symbol: "sun.max.fill")
    ]
}

private struct TourCalendar: Identifiable {
    let id: String
    let title: String

    static let all: [TourCalendar] = [
        TourCalendar(id: "apple", title: "Apple"),
        TourCalendar(id: "google", title: "Google"),
        TourCalendar(id: "outlook", title: "Outlook"),
        TourCalendar(id: "ics", title: ".ics")
    ]
}

struct TourView: View {
    @EnvironmentObject private var session: SessionStore
    var onFinish: () -> Void
    @State private var step = 0
    @State private var bounce = false
    @State private var name = ""
    @State private var selectedMood = "steady"
    @State private var selectedCalendar: String? = nil
    @State private var calendarNote: String? = nil

    private let steps: [TourStep] = [
        TourStep(tab: nil, art: "SkipFront", title: "Hi, I'm Skip",
                 line: "What should I call you?", icon: "hand.wave.fill"),
        TourStep(tab: "today", art: "SkipPoint", title: "How are you today?",
                 line: "No wrong answer.", icon: "face.smiling"),
        TourStep(tab: "calendar", art: "SkipPoint", title: "Bring your old calendar",
                 line: "Your events stay fixed. I plan around them.", icon: "calendar"),
        TourStep(tab: "today", art: "SkipCelebrate", title: "One thing at a time",
                 line: "I show the next step. The rest waits.", icon: "sparkles")
    ]

    private var current: TourStep { steps[step] }
    private var last: Bool { step == steps.count - 1 }

    var body: some View {
        ZStack {
            ThemedBackground().accessibilityIdentifier("tour.screen")
            VStack(spacing: 14) {
                topBar
                Spacer(minLength: 0)
                Image(current.art)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .offset(y: bounce ? -6 : 5)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: bounce)
                    .accessibilityHidden(true)
                card
                Spacer(minLength: 0)
                miniBar
                buttons
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
        }
        .onAppear {
            bounce = true
            name = session.state?.profileName ?? ""
            selectedMood = session.state?.feelings[PaceState.todayString] ?? "steady"
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<steps.count, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? PaceColor.stillWater : PaceColor.waterLight.opacity(0.55))
                        .frame(width: index == step ? 22 : 8, height: 8)
                }
            }
            .animation(.spring(), value: step)
            Spacer()
            Button("Skip tour", action: onSkip)
                .font(.paceBody(14))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.waterDeep)
                .frame(minHeight: 44)
                .accessibilityIdentifier("tour.skip")
        }
        .padding(.top, 8)
    }

    private var card: some View {
        VStack(spacing: 11) {
            ZStack {
                Circle().fill(LinearGradient.paceHero).frame(width: 58, height: 58)
                Image(systemName: current.icon)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(PaceColor.white)
            }
            Text(current.title)
                .font(.paceHeading(25))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("tour.title")
            Text(current.line)
                .font(.paceBody(15))
                .foregroundStyle(PaceColor.softInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            stepDetails
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(PaceColor.waterLight, lineWidth: 1))
        .id(step)
        .transition(.opacity)
    }

    @ViewBuilder
    private var stepDetails: some View {
        if step == 0 {
            TextField("Your name", text: $name)
                .font(.paceBody(18))
                .foregroundStyle(PaceColor.pine)
                .multilineTextAlignment(.center)
                .padding(12)
                .background(PaceColor.porcelain)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("tour.name")
        } else if step == 1 {
            moodChoices
        } else if step == 2 {
            calendarChoices
        } else {
            closingCards
        }
    }

    private var moodChoices: some View {
        HStack(spacing: 8) {
            ForEach(TourMood.all) { option in
                let selected = selectedMood == option.id
                Button {
                    selectedMood = option.id
                    session.saveFeeling(dayKey: PaceState.todayString, key: option.id)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: option.symbol)
                            .font(.system(size: 22, weight: .semibold))
                        Text(option.title)
                            .font(.paceBody(13))
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(selected ? PaceColor.white : PaceColor.pine)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(selected ? PaceColor.waterDeep : PaceColor.porcelain)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tour.mood.\(option.id)")
            }
        }
    }

    private var calendarChoices: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(TourCalendar.all) { calendar in
                    Button {
                        Task { await connectCalendar(calendar.id) }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 19, weight: .semibold))
                            Text(calendar.title)
                                .font(.paceBody(11))
                                .fontWeight(.bold)
                        }
                        .foregroundStyle(selectedCalendar == calendar.id ? PaceColor.white : PaceColor.pine)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(selectedCalendar == calendar.id ? PaceColor.waterDeep : PaceColor.porcelain)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tour.calendar.\(calendar.id)")
                }
            }
            if let calendarNote {
                Text(calendarNote)
                    .font(.paceBody(12))
                    .foregroundStyle(PaceColor.softInk)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("tour.calendar.note")
            }
        }
        .accessibilityIdentifier("tour.action")
    }

    private var closingCards: some View {
        HStack(spacing: 7) {
            closingCard("One thing", symbol: "sparkle")
            closingCard("Real time", symbol: "clock")
            closingCard("Kind days", symbol: "heart")
        }
    }

    private func closingCard(_ title: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(PaceColor.stillWater)
            Text(title)
                .font(.paceBody(11))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 66)
        .background(PaceColor.porcelain)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// A small preview of the real tab bar, in the same seven-place order.
    private var miniBar: some View {
        HStack(spacing: 0) {
            miniItem("today", "sun.max.fill", "Today")
            miniItem("goals", "scope", "Goals")
            miniItem("calendar", "calendar", "Calendar")
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(PaceColor.white)
                .frame(width: 42, height: 42)
                .background(LinearGradient.paceHero)
                .clipShape(Circle())
                .frame(maxWidth: .infinity)
            miniItem("habits", "leaf", "Habits")
            miniItem("talk", "mic", "Talk")
            miniItem("more", "ellipsis", "More")
        }
        .padding(5)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
            .stroke(PaceColor.waterLight, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func miniItem(_ id: String, _ symbol: String, _ label: String) -> some View {
        let selected = current.tab == id
        return VStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: selected ? 19 : 16))
            Text(label).font(.paceBody(8)).fontWeight(.semibold)
        }
        .foregroundStyle(selected ? PaceColor.waterDeep : PaceColor.softInk)
        .frame(maxWidth: .infinity, minHeight: 42)
        .background(selected ? PaceColor.waterLight.opacity(0.2) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if step > 0 {
                Button("Back") {
                    withAnimation { step -= 1 }
                }
                .font(.paceBody(15))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.waterDeep)
                .frame(minHeight: 48)
                .padding(.horizontal, 10)
                .accessibilityIdentifier("tour.back")
            }
            Button(action: advance) {
                Text(last ? "Show my day" : "Next")
                    .font(.paceBody(16))
                    .fontWeight(.semibold)
                    .foregroundStyle(PaceColor.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    .background(LinearGradient.paceHero)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityIdentifier("tour.next")
        }
    }

    private func advance() {
        if step == 0 {
            session.setProfileName(name)
        } else if step == 1 {
            session.saveFeeling(dayKey: PaceState.todayString, key: selectedMood)
        }
        if last {
            onSkip()
        } else {
            withAnimation { step += 1 }
        }
    }

    @MainActor
    private func connectCalendar(_ id: String) async {
        switch id {
        case "apple":
            await CalendarHub.shared.requestAccess()
            if CalendarHub.shared.authorized {
                selectedCalendar = id
                calendarNote = "Your phone calendars stay fixed."
            } else {
                calendarNote = "You can allow access later in Calendars."
            }
        case "google":
            await GoogleCal.shared.connect()
            if GoogleCal.shared.connected {
                selectedCalendar = id
                calendarNote = "Google events stay fixed."
            } else {
                calendarNote = "You can connect Google later in Calendars."
            }
        default:
            selectedCalendar = id
            calendarNote = "Connect this through Calendars after the tour."
        }
    }

    private func onSkip() {
        if step == 0 { session.setProfileName(name) }
        onFinish()
    }

}

/// Settings row to see the tour again.
struct TourReplayRow: View {
    @AppStorage("pace.tour.replay") private var replay = 0
    var body: some View {
        Section {
            Button("Show the tour again") { replay += 1 }
                .font(.paceBody(16))
                .accessibilityIdentifier("settings.tour")
        }
    }
}
