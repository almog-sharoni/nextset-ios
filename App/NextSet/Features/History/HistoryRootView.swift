import SwiftUI

/// Root screen of the History tab (calendar and list of past workouts, docs/DESIGN.md 4.3).
///
/// Placeholder: the History feature replaces the body. The shell shows this view inside the tab's
/// `NavigationStack`, so the view sets its navigation title, registers its `navigationDestination`s and
/// keeps the identifier `AppTab.history.screenAccessibilityIdentifier` on one element.
struct HistoryRootView: View {
    var body: some View {
        PlaceholderScreen(tab: .history)
    }
}

#Preview {
    NavigationStack {
        HistoryRootView()
    }
    .shellPreviewEnvironment()
}
