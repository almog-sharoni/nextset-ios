import SwiftUI

/// Root screen of the Progress tab (exercise progress and records, docs/DESIGN.md 4.4).
///
/// Placeholder: the Progress feature replaces the body. The shell shows this view inside the tab's
/// `NavigationStack`, so the view sets its navigation title, registers its `navigationDestination`s and
/// keeps the identifier `AppTab.progress.screenAccessibilityIdentifier` on one element.
struct ProgressRootView: View {
    var body: some View {
        PlaceholderScreen(tab: .progress)
    }
}

#Preview {
    NavigationStack {
        ProgressRootView()
    }
    .shellPreviewEnvironment()
}
