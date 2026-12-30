import SwiftUI

/// Root screen of the Body tab (body weight and waist, docs/DESIGN.md 4.5).
///
/// Placeholder: the Body feature replaces the body. The shell shows this view inside the tab's
/// `NavigationStack`, so the view sets its navigation title, registers its `navigationDestination`s and
/// keeps the identifier `AppTab.body.screenAccessibilityIdentifier` on one element.
struct BodyRootView: View {
    var body: some View {
        PlaceholderScreen(tab: .body)
    }
}

#Preview {
    NavigationStack {
        BodyRootView()
    }
    .shellPreviewEnvironment()
}
