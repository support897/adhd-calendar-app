import SwiftUI

/// Mood is saved to the real state document, then shapes the
/// Today plan on the next render.
struct CheckInView: View {
    @EnvironmentObject private var session: SessionStore
    let dayKey: String
    var onAnswered: (() -> Void)? = nil

    private let order = ["low", "steady", "full"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How do you feel?")
                .font(.paceHeading(19))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
                .accessibilityIdentifier("checkin.question")

            HStack(spacing: 8) {
                ForEach(order, id: \.self) { key in
                    moodCard(key)
                }
            }
        }
        .padding(12)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(PaceColor.waterMid, lineWidth: 1))
    }

    private func moodCard(_ key: String) -> some View {
        let mood = PaceMood(feeling: key)
        let chosen = isChosen(key)
        return Button {
            session.saveFeeling(dayKey: dayKey, key: key)
            onAnswered?()
        } label: {
            VStack(spacing: 4) {
                MoodFace(mood: mood, size: 30,
                         color: chosen ? PaceColor.pine : PaceColor.waterDeep)
                Text(session.state?.feelingNames[key] ?? fallbackName(key))
                    .font(.paceBody(13)).fontWeight(.bold)
                    .foregroundStyle(PaceColor.pine)
                Text(mood.sub)
                    .font(.paceBody(9)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.softInk)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .padding(.vertical, 5)
            .background(chosen ? moodFill(mood) : PaceColor.porcelain)
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(chosen ? PaceColor.waterDeep : PaceColor.lineMist,
                        lineWidth: chosen ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("checkin.\(key)")
    }

    private func isChosen(_ key: String) -> Bool {
        session.state?.feelings[dayKey] == key
    }

    private func moodFill(_ mood: PaceMood) -> Color {
        switch mood {
        case .bad: return PaceColor.waterLight.opacity(0.36)
        case .ok: return PaceColor.steady.opacity(0.26)
        case .great: return PaceColor.sage.opacity(0.38)
        }
    }

    private func fallbackName(_ key: String) -> String {
        switch key {
        case "low": return "Bad"
        case "full": return "Great"
        default: return "Ok"
        }
    }
}
