import SwiftUI

/// Backup (docs/DESIGN.md 4.6): export JSON, export CSV, restore with a summary to confirm.
///
/// Placeholder: the Backup feature replaces the body. The view is pushed on the More tab's
/// `NavigationStack` (`MoreDestination.backup`); it sets its own navigation title and keeps the identifier
/// `MoreDestination.backup.screenAccessibilityIdentifier` on one element.
struct BackupRootView: View {
    var body: some View {
        PlaceholderScreen(
            title: MoreDestination.backup.title,
            systemImage: MoreDestination.backup.systemImage,
            identifier: MoreDestination.backup.screenAccessibilityIdentifier
        )
    }
}

#Preview {
    NavigationStack {
        BackupRootView()
    }
    .shellPreviewEnvironment()
}
