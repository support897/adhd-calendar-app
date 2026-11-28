import SwiftUI

/// Eight small pictures explain how Pace helps with common ADHD struggles.
/// Settings can open this view with the simple `HowPaceHelpsView()` call.
public struct HowPaceHelpsView: View {
    @State private var selectedTopic: HelpTopic? = nil
    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    public init() {}

    public var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(HelpTopic.all) { topic in
                    Button {
                        selectedTopic = topic
                    } label: {
                        HelpTile(topic: topic)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(topic.title). \(topic.description)")
                    .accessibilityIdentifier("howpace.tile.\(topic.id)")
                }
            }
            .padding(20)
        }
        .background(ThemedBackground())
        .navigationTitle("How Pace helps")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedTopic) { topic in
            HelpDetail(topic: topic)
        }
        .accessibilityIdentifier("howpace.screen")
    }
}

private enum HelpGraphic {
    case time
    case start
    case overwhelm
    case days
    case remember
    case switching
    case streak
    case reward
}

private struct HelpTopic: Identifiable {
    let id: String
    let title: String
    let description: String
    let symbol: String
    let color: Color
    let graphic: HelpGraphic

    static let all: [HelpTopic] = [
        HelpTopic(id: "time", title: "Time blind", description: "Pace guesses longer than you. It shows the real bar.", symbol: "clock", color: PaceColor.waterDeep, graphic: .time),
        HelpTopic(id: "start", title: "Cannot start", description: "Tap Start. Just 5 minutes. Then stop if you want.", symbol: "bolt.fill", color: PaceColor.green, graphic: .start),
        HelpTopic(id: "overwhelm", title: "Overwhelm", description: "One thing on screen. The rest waits quietly.", symbol: "scope", color: PaceColor.green, graphic: .overwhelm),
        HelpTopic(id: "days", title: "Bad days", description: "Tap Bad, Ok or Great. Your day resizes. Nothing locks.", symbol: "face.smiling", color: PaceColor.steady, graphic: .days),
        HelpTopic(id: "remember", title: "Forgetting", description: "Leave-by alerts. Fixed things stay pinned.", symbol: "bell.badge", color: PaceColor.waterDeep, graphic: .remember),
        HelpTopic(id: "switching", title: "Switching", description: "10-minute breathing gaps between things.", symbol: "wind", color: PaceColor.green, graphic: .switching),
        HelpTopic(id: "streak", title: "Streak guilt", description: "Never miss twice. Showing up counts.", symbol: "shield", color: PaceColor.green, graphic: .streak),
        HelpTopic(id: "reward", title: "No reward", description: "Confetti and a level up for every tick.", symbol: "star.fill", color: PaceColor.waterDeep, graphic: .reward)
    ]
}

private struct HelpTile: View {
    let topic: HelpTopic

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: topic.symbol)
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(topic.color)
                .frame(width: 56, height: 56)
                .background(topic.color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            Text(topic.title)
                .font(.paceBody(14))
                .fontWeight(.bold)
                .foregroundStyle(PaceColor.pine)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            HelpMiniGraphic(graphic: topic.graphic)
        }
        .frame(maxWidth: .infinity, minHeight: 158)
        .padding(.vertical, 10)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(PaceColor.lineMist, lineWidth: 1)
        )
        .shadow(color: PaceColor.stillWater.opacity(0.08), radius: 8, y: 3)
    }
}

private struct HelpMiniGraphic: View {
    let graphic: HelpGraphic

    var body: some View {
        Group {
            switch graphic {
            case .time:
                HStack(alignment: .bottom, spacing: 7) {
                    bar(PaceColor.waterLight, height: 14, width: 22)
                    bar(PaceColor.stillWater, height: 28, width: 22)
                }
            case .start:
                ZStack {
                    Circle().fill(PaceColor.sage.opacity(0.38)).frame(width: 34, height: 34)
                    Text("5").font(.paceHeading(20)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                    Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PaceColor.green).offset(x: 17, y: -11)
                }
            case .overwhelm:
                HStack(alignment: .center, spacing: 5) {
                    RoundedRectangle(cornerRadius: 5).fill(PaceColor.stillWater).frame(width: 28, height: 28)
                    RoundedRectangle(cornerRadius: 5).fill(PaceColor.waterLight.opacity(0.65)).frame(width: 18, height: 18)
                    RoundedRectangle(cornerRadius: 5).fill(PaceColor.waterLight.opacity(0.35)).frame(width: 18, height: 18)
                }
            case .days:
                HStack(alignment: .bottom, spacing: 7) {
                    bar(PaceColor.sage, height: 12, width: 17)
                    bar(PaceColor.waterLight, height: 21, width: 17)
                    bar(PaceColor.steady, height: 31, width: 17)
                }
            case .remember:
                HStack(spacing: 8) {
                    Capsule().fill(PaceColor.stillWater).frame(width: 9, height: 30)
                    Circle().fill(PaceColor.sage).frame(width: 9, height: 9)
                    Capsule().fill(PaceColor.stillWater).frame(width: 9, height: 30)
                }
            case .switching:
                HStack(alignment: .center, spacing: 5) {
                    RoundedRectangle(cornerRadius: 6).fill(PaceColor.stillWater).frame(width: 25, height: 24)
                    Capsule().fill(PaceColor.sage).frame(width: 12, height: 6)
                    RoundedRectangle(cornerRadius: 6).fill(PaceColor.stillWater).frame(width: 25, height: 24)
                }
            case .streak:
                HStack(spacing: 5) {
                    ForEach(0..<7, id: \.self) { index in
                        Circle()
                            .fill(index == 3 ? PaceColor.sage : PaceColor.green)
                            .frame(width: 10, height: 10)
                    }
                }
            case .reward:
                HStack(spacing: 6) {
                    Circle().fill(PaceColor.sage).frame(width: 7, height: 7)
                    Image(systemName: "star.fill").font(.system(size: 23)).foregroundStyle(PaceColor.stillWater)
                    Circle().fill(PaceColor.waterLight).frame(width: 7, height: 7)
                }
            }
        }
        .frame(height: 34)
        .accessibilityHidden(true)
    }

    private func bar(_ color: Color, height: CGFloat, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(color)
            .frame(width: width, height: height)
    }
}

private struct HelpDetail: View {
    @Environment(\.dismiss) private var dismiss
    let topic: HelpTopic

    var body: some View {
        VStack(spacing: 14) {
            Image("SkipPoint")
                .resizable()
                .scaledToFit()
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)
            Text(topic.title)
                .font(.paceHeading(25))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.pine)
            HelpMiniGraphic(graphic: topic.graphic)
                .scaleEffect(1.35)
                .padding(.vertical, 8)
            Text(topic.description)
                .font(.paceBody(16))
                .foregroundStyle(PaceColor.pine)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Done") { dismiss() }
                .font(.paceBody(16))
                .fontWeight(.semibold)
                .foregroundStyle(PaceColor.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(PaceColor.waterDeep)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ThemedBackground())
        .presentationDetents([.medium])
        .accessibilityIdentifier("howpace.detail.\(topic.id)")
    }
}
