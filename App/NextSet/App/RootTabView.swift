import SwiftUI

/// The root of the app: a tab bar with the five tabs.
///
/// Each feature owner replaces the `PlaceholderScreen` of their tab with the real root screen and keeps
/// the tab's accessibility identifier.
struct RootTabView: View {
    @State private var selection: AppTab = .today

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: AppTab.today) {
                PlaceholderScreen(tab: .today)
            } label: {
                TabLabel(tab: .today)
            }
            .accessibilityIdentifier(AppTab.today.accessibilityIdentifier)

            Tab(value: AppTab.history) {
                PlaceholderScreen(tab: .history)
            } label: {
                TabLabel(tab: .history)
            }
            .accessibilityIdentifier(AppTab.history.accessibilityIdentifier)

            Tab(value: AppTab.progress) {
                PlaceholderScreen(tab: .progress)
            } label: {
                TabLabel(tab: .progress)
            }
            .accessibilityIdentifier(AppTab.progress.accessibilityIdentifier)

            Tab(value: AppTab.body) {
                PlaceholderScreen(tab: .body)
            } label: {
                TabLabel(tab: .body)
            }
            .accessibilityIdentifier(AppTab.body.accessibilityIdentifier)

            Tab(value: AppTab.more) {
                PlaceholderScreen(tab: .more)
            } label: {
                TabLabel(tab: .more)
            }
            .accessibilityIdentifier(AppTab.more.accessibilityIdentifier)
        }
    }
}

/// Title and symbol of one tab bar item.
struct TabLabel: View {
    let tab: AppTab

    var body: some View {
        Label {
            Text(tab.title)
        } icon: {
            Image(systemName: tab.systemImage)
        }
    }
}

#Preview("English") {
    RootTabView()
}

#Preview("Hebrew") {
    RootTabView()
        .environment(\.locale, Locale(identifier: "he"))
        .environment(\.layoutDirection, .rightToLeft)
}
