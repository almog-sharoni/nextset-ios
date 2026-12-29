import SwiftUI

/// The root of the app: a tab bar with the five tabs.
///
/// Each feature owner replaces the `PlaceholderScreen` of their tab with the real root screen and gives
/// one element of that screen the identifier `AppTab.screenAccessibilityIdentifier` (UI tests wait for it).
/// The order of the tabs here must stay the order of `AppTab.allCases`: UI tests find tabs by position.
struct RootTabView: View {
    @State private var selection: AppTab = .today

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: AppTab.today) {
                PlaceholderScreen(tab: .today)
            } label: {
                TabLabel(tab: .today)
            }

            Tab(value: AppTab.history) {
                PlaceholderScreen(tab: .history)
            } label: {
                TabLabel(tab: .history)
            }

            Tab(value: AppTab.progress) {
                PlaceholderScreen(tab: .progress)
            } label: {
                TabLabel(tab: .progress)
            }

            Tab(value: AppTab.body) {
                PlaceholderScreen(tab: .body)
            } label: {
                TabLabel(tab: .body)
            }

            Tab(value: AppTab.more) {
                PlaceholderScreen(tab: .more)
            } label: {
                TabLabel(tab: .more)
            }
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
