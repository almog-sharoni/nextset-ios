import SwiftUI

/// Stand-in for a tab whose feature is not built yet. Deleted when the last tab has its real screen.
struct PlaceholderScreen: View {
    let tab: AppTab

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label {
                    Text(tab.title)
                } icon: {
                    Image(systemName: tab.systemImage)
                }
            } description: {
                Text("This screen is not built yet.", comment: "Shown on a tab whose feature is still missing")
                    .accessibilityIdentifier(tab.screenAccessibilityIdentifier)
            }
            .navigationTitle(Text(tab.title))
        }
    }
}

#Preview {
    PlaceholderScreen(tab: .today)
}
