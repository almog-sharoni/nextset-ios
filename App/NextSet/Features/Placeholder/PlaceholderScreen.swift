import SwiftUI

/// Stand-in for a screen whose feature is not built yet. Deleted when the last placeholder is replaced.
///
/// It sets the navigation title and carries the screen's accessibility identifier, so navigation and
/// the UI tests work before the feature exists. It must be shown inside a `NavigationStack` (the shell
/// provides one per tab).
struct PlaceholderScreen: View {
    private let title: LocalizedStringResource
    private let systemImage: String
    private let identifier: String

    /// A placeholder for the root screen of a tab.
    init(tab: AppTab) {
        self.init(title: tab.title, systemImage: tab.systemImage, identifier: tab.screenAccessibilityIdentifier)
    }

    /// A placeholder for any screen.
    /// - Parameters:
    ///   - title: The navigation title.
    ///   - systemImage: The SF Symbol shown above the title.
    ///   - identifier: The accessibility identifier the UI tests wait for.
    init(title: LocalizedStringResource, systemImage: String, identifier: String) {
        self.title = title
        self.systemImage = systemImage
        self.identifier = identifier
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
        } description: {
            Text("This screen is not built yet.", comment: "Shown on a screen whose feature is still missing")
                .accessibilityIdentifier(identifier)
        }
        .navigationTitle(Text(title))
    }
}

#Preview {
    NavigationStack {
        PlaceholderScreen(tab: .today)
    }
}
