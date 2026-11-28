import SwiftUI

/// THE DOOR — Pace Calendar, Apple, Google, email, and a free
/// browse path. The existing mark and sign-in actions stay in place.
struct DoorView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Spacer()

                Image("Mark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityHidden(true)

                Text("Pace Calendar")
                    .font(.paceHeading(32))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.inkOnBackground)
                    .padding(.bottom, 26)

                PacePill(title: "Apple") {
                    session.signInWithApple()
                }
                .accessibilityIdentifier("door.apple")

                PacePill(title: "Google") {
                    session.signInWithGoogle()
                }
                .accessibilityIdentifier("door.google")

                NavigationLink {
                    EmailDoorView()
                } label: {
                    Text("Use my email")
                        .font(.paceBody(15))
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.accentOnBackground)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("door.emailInstead")

                HStack(spacing: 4) {
                    Text("Free forever ·")
                        .font(.paceBody(12))
                        .foregroundStyle(PaceColor.softInk)
                    NavigationLink {
                        HomeView()
                            .toolbar(.visible, for: .navigationBar)
                    } label: {
                        Text("Just looking")
                            .font(.paceBody(12))
                            .fontWeight(.semibold)
                            .foregroundStyle(theme.accentOnBackground)
                    }
                    .accessibilityIdentifier("door.justLooking")
                }
                .padding(.top, 4)

                Spacer()
            }
            .padding(.horizontal, 28)
            .background(ThemedBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
