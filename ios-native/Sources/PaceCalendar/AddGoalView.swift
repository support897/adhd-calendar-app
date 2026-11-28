import SwiftUI

/// The Goals list opens the same six-step plan as the plus sheet.
struct AddGoalView: View {
    var body: some View {
        NavigationStack {
            GoalSentenceView()
                .accessibilityIdentifier("goalNew.wizard")
        }
    }
}
