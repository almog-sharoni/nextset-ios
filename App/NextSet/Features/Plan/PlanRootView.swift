import SwiftUI

/// The plan editor (docs/DESIGN.md 4.6): workouts of the active plan, their exercises and settings.
///
/// Placeholder: the Plan feature replaces the body. The view is pushed on the More tab's
/// `NavigationStack` (`MoreDestination.plan`); it sets its own navigation title and keeps the identifier
/// `MoreDestination.plan.screenAccessibilityIdentifier` on one element.
struct PlanRootView: View {
    var body: some View {
        PlaceholderScreen(
            title: MoreDestination.plan.title,
            systemImage: MoreDestination.plan.systemImage,
            identifier: MoreDestination.plan.screenAccessibilityIdentifier
        )
    }
}

#Preview {
    NavigationStack {
        PlanRootView()
    }
    .shellPreviewEnvironment()
}
