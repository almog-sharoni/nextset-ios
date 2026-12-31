import Foundation
import Observation
import SwiftUI

/// A place in the app that can be opened from outside a screen: a widget, an App Intent, a notification,
/// or another tab.
///
/// Links have a URL form (`nextset://<host>/<path>`) so that widgets can use them with `widgetURL` and
/// `Link`; see ``init(url:)`` for the list. The URLs of the first version of the app, which had five tabs,
/// open the same screens at their new places.
enum DeepLink: Hashable, Sendable {
    /// Show a root tab.
    case tab(AppTab)
    /// Show a screen that is not a tab: past workouts, body weight, library, settings, backup, about.
    case screen(AppDestination)
    /// Bring the open workout to the front. Handled by the app shell (``ActiveWorkoutCoordinator``).
    case activeWorkout
    /// Start (or resume) the workout due today. Left pending for the Today feature.
    case startTodaysWorkout
    /// Open the "log weight" sheet. Left pending for the Body feature.
    case logBodyWeight
    /// Open the "log weight" sheet on Today (the weigh-in reminder). Left pending for the Today feature.
    case weighIn

    /// The URL scheme of the app's links.
    static let scheme = "nextset"

    /// Parses a link.
    ///
    /// | URL | Link |
    /// |---|---|
    /// | `nextset://today`, `plan`, `progress` | `.tab(…)` |
    /// | `nextset://history`, `body` | `.screen(…)` |
    /// | `nextset://more/library`, `settings`, `reminders`, `backup`, `about` | `.screen(…)` |
    /// | `nextset://more`, `nextset://more/plan` | `.screen(.settings)`, `.tab(.plan)` |
    /// | `nextset://workout` | `.activeWorkout` |
    /// | `nextset://today/start` | `.startTodaysWorkout` |
    /// | `nextset://body/log-weight` | `.logBodyWeight` |
    /// | `nextset://today/weigh-in` | `.weighIn` |
    ///
    /// - Returns: `nil` for another scheme or an unknown place.
    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host()?.lowercased() else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        switch (host, path.count) {
        case ("workout", 0):
            self = .activeWorkout
        case ("today", 1) where path[0] == "start":
            self = .startTodaysWorkout
        case ("today", 1) where path[0] == "weigh-in":
            self = .weighIn
        case ("body", 1) where path[0] == "log-weight":
            self = .logBodyWeight
        case ("history", 0):
            self = .screen(.history)
        case ("body", 0):
            self = .screen(.body)
        case ("more", 0):
            self = .screen(.settings)
        case ("more", 1) where path[0] == "plan":
            self = .tab(.plan)
        case ("more", 1):
            guard let destination = AppDestination(rawValue: path[0]), destination.isUnderMore else { return nil }
            self = .screen(destination)
        case (_, 0):
            guard let tab = AppTab(rawValue: host) else { return nil }
            self = .tab(tab)
        default:
            return nil
        }
    }

    /// The URL form of the link, for `widgetURL`, `Link` and `openURL`.
    var url: URL {
        let text: String
        switch self {
        case .tab(let tab): text = "\(Self.scheme)://\(tab.rawValue)"
        case .screen(let destination):
            text = "\(Self.scheme)://\(destination.isUnderMore ? "more/" : "")\(destination.rawValue)"
        case .activeWorkout: text = "\(Self.scheme)://workout"
        case .startTodaysWorkout: text = "\(Self.scheme)://today/start"
        case .logBodyWeight: text = "\(Self.scheme)://body/log-weight"
        case .weighIn: text = "\(Self.scheme)://today/weigh-in"
        }
        // The text is built from fixed ASCII pieces, so it always parses.
        return URL(string: text) ?? URL(fileURLWithPath: "/")
    }

    /// The screens to show from the root of the tab; `nil` when the link leaves the stack of its tab as it is.
    var path: [AppDestination]? {
        switch self {
        case .screen(let destination): destination.path
        case .logBodyWeight: AppDestination.body.path
        case .tab, .activeWorkout, .startTodaysWorkout, .weighIn: nil
        }
    }

    /// The tab the link belongs to; `nil` for a link that does not change the tab.
    var tab: AppTab? {
        switch self {
        case .tab(let tab): tab
        case .screen(let destination): destination.tab
        case .activeWorkout: nil
        case .startTodaysWorkout, .weighIn: .today
        case .logBodyWeight: AppDestination.body.tab
        }
    }
}

private extension AppDestination {
    /// Its URL starts with `more/`, from the time when it was a row of the More tab.
    var isUnderMore: Bool {
        switch self {
        case .library, .settings, .reminders, .backup, .about: true
        case .history, .body: false
        }
    }
}

/// Where the app is: the selected tab and the navigation path of every tab.
///
/// One instance lives in the environment (`@Environment(AppRouter.self)`). Screens navigate inside their
/// tab with `NavigationLink(value:)` as usual; the router is for jumps: another tab, a deep link from a
/// widget or an intent, "pop to root".
///
/// A link that needs a feature to act (start today's workout, log weight) selects the right tab and
/// stays in ``pendingLink`` until the feature's root view takes it with ``consume(_:)``:
///
/// ```swift
/// .onChange(of: router.pendingLink, initial: true) {
///     if router.consume(.logBodyWeight) { isLogSheetPresented = true }
/// }
/// ```
@MainActor
@Observable
final class AppRouter {
    /// The tab on screen.
    var selectedTab: AppTab = .today

    /// The navigation path of each tab. A tab without an entry is at its root.
    private var paths: [AppTab: NavigationPath] = [:]

    /// A link that was opened and waits for its feature to act on it; see ``consume(_:)``.
    private(set) var pendingLink: DeepLink?

    /// Counts the jumps: a screen that shows something over the root of its tab puts it away when this changes.
    private(set) var jumps = 0

    /// Creates a router that shows the Today tab.
    init() {}

    /// The navigation path of a tab. The shell binds each tab's `NavigationStack` to it.
    subscript(path tab: AppTab) -> NavigationPath {
        get { paths[tab] ?? NavigationPath() }
        set { paths[tab] = newValue }
    }

    /// Goes to a place in the app.
    /// - Parameter link: Where to go.
    func open(_ link: DeepLink) {
        jumps += 1
        if let tab = link.tab {
            selectedTab = tab
        }
        if let tab = link.tab, let destinations = link.path {
            var path = NavigationPath()
            for destination in destinations { path.append(destination) }
            paths[tab] = path
        }
        switch link {
        case .tab, .screen:
            break
        case .activeWorkout, .startTodaysWorkout, .logBodyWeight, .weighIn:
            pendingLink = link
        }
    }

    /// Goes to the place a URL names.
    /// - Returns: `false` when the URL is not a link of this app.
    @discardableResult
    func open(url: URL) -> Bool {
        guard let link = DeepLink(url: url) else { return false }
        open(link)
        return true
    }

    /// Takes the pending link if it is `link`.
    /// - Returns: `true` when `link` was pending; it is no longer pending afterwards.
    func consume(_ link: DeepLink) -> Bool {
        guard pendingLink == link else { return false }
        pendingLink = nil
        return true
    }

    /// Shows a tab at its root screen.
    func popToRoot(_ tab: AppTab) {
        paths[tab] = NavigationPath()
    }
}
