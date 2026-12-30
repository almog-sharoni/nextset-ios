import SwiftUI

/// Root screen of the Today tab (the workout due today, docs/DESIGN.md 4.1).
///
/// Placeholder: the Today feature replaces the body. The shell shows this view inside the tab's
/// `NavigationStack`, so the view sets its navigation title, registers its `navigationDestination`s and
/// keeps the identifier `AppTab.today.screenAccessibilityIdentifier` on one element.
struct TodayRootView: View {
    var body: some View {
        PlaceholderScreen(tab: .today)
    }
}

#Preview {
    NavigationStack {
        TodayRootView()
    }
    .shellPreviewEnvironment()
}
