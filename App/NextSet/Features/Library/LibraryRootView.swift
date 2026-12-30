import SwiftUI

/// The exercise library (docs/DESIGN.md 4.6): search, filters, exercise editor, custom exercises.
///
/// Placeholder: the Library feature replaces the body. The view is pushed on the More tab's
/// `NavigationStack` (`MoreDestination.library`); it sets its own navigation title and keeps the identifier
/// `MoreDestination.library.screenAccessibilityIdentifier` on one element.
struct LibraryRootView: View {
    var body: some View {
        PlaceholderScreen(
            title: MoreDestination.library.title,
            systemImage: MoreDestination.library.systemImage,
            identifier: MoreDestination.library.screenAccessibilityIdentifier
        )
    }
}

#Preview {
    NavigationStack {
        LibraryRootView()
    }
    .shellPreviewEnvironment()
}
