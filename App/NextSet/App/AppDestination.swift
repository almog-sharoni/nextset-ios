import SwiftUI

/// The screens of the app that are not a tab of their own (docs/DESIGN.md section 3). Each is pushed on the
/// `NavigationStack` of its ``tab``.
///
/// To open one from anywhere: `router.open(.screen(.settings))`; from a row of its own tab:
/// `NavigationLink(value: AppDestination.library)`.
enum AppDestination: String, CaseIterable, Identifiable, Hashable, Sendable {
    /// Past workouts.
    case history
    /// Body weight and waist.
    case body
    /// All exercises.
    case library
    case settings
    /// Export and restore. It lies behind the settings.
    case backup
    /// Version and privacy statement. It lies behind the settings.
    case about

    var id: String { rawValue }

    /// The tab whose stack shows the screen.
    var tab: AppTab {
        switch self {
        case .history, .body: .progress
        case .library: .plan
        case .settings, .backup, .about: .today
        }
    }

    /// The screens from the root of the tab to this one.
    var path: [AppDestination] {
        switch self {
        case .history, .body, .library, .settings: [self]
        case .backup, .about: [.settings, self]
        }
    }

    /// The navigation title of the screen.
    var title: LocalizedStringResource {
        switch self {
        case .history: LocalizedStringResource("Past workouts", comment: "Screen title: the workouts that are finished")
        case .body: LocalizedStringResource("Body weight", comment: "Screen title: body weight and waist")
        case .library: LocalizedStringResource("All exercises", comment: "Screen title: the exercise library")
        case .settings: LocalizedStringResource("Settings", comment: "Screen title")
        case .backup: LocalizedStringResource("Backup", comment: "Screen title: export and restore")
        case .about: LocalizedStringResource("About", comment: "Screen title: version and privacy")
        }
    }

    /// Identifier of an element on the screen, for UI tests: `screen.settings`, …
    var screenAccessibilityIdentifier: String { "screen.\(rawValue)" }

    /// Identifier of the row or button that opens the screen, for UI tests (`app.openScreen(.settings)`): `open.settings`, …
    /// Whoever builds that row gives it this identifier.
    var entryAccessibilityIdentifier: String { "open.\(rawValue)" }

    /// SF Symbol of the entry, where it has one.
    var systemImage: String {
        switch self {
        case .history: "calendar"
        case .body: "scalemass"
        case .library: "magnifyingglass"
        case .settings: "gearshape"
        case .backup: "externaldrive"
        case .about: "info.circle"
        }
    }

    /// The screen itself.
    @MainActor @ViewBuilder
    var screen: some View {
        switch self {
        case .history: HistoryRootView()
        case .body: BodyRootView()
        case .library: LibraryRootView()
        case .settings: SettingsView()
        case .backup: BackupRootView()
        case .about: AboutView()
        }
    }
}

/// A button of the navigation bar that opens one of the screens: the gear on Today.
struct DestinationLink: View {
    let destination: AppDestination

    var body: some View {
        NavigationLink(value: destination) {
            Label {
                Text(destination.title)
            } icon: {
                Image(systemName: destination.systemImage)
            }
            .labelStyle(.iconOnly)
        }
        .tint(Theme.ink)
        .accessibilityIdentifier(destination.entryAccessibilityIdentifier)
    }
}
