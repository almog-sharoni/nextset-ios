import Foundation
import Observation
import SwiftUI

/// A place in the app that can be opened from outside a screen: a widget, an App Intent, a notification,
/// or another tab.
///
/// Links have a URL form (`nextset://<host>/<path>`) so that widgets can use them with `widgetURL` and
/// `Link`; see ``init(url:)`` for the list.
enum DeepLink: Hashable, Sendable {
    /// Show a root tab.
    case tab(AppTab)
    /// Show a destination of the More tab (plan, library, settings, backup, about).
    case more(MoreDestination)
    /// Bring the open workout to the front. Handled by the app shell (``ActiveWorkoutCoordinator``).
    case activeWorkout
    /// Start (or resume) the workout due today. Left pending for the Today feature.
    case startTodaysWorkout
    /// Open the "log weight" sheet. Left pending for the Body feature.
    case logBodyWeight

    /// The URL scheme of the app's links.
    static let scheme = "nextset"

    /// Parses a link.
    ///
    /// | URL | Link |
    /// |---|---|
    /// | `nextset://today`, `history`, `progress`, `body`, `more` | `.tab(…)` |
    /// | `nextset://more/plan`, `library`, `settings`, `backup`, `about` | `.more(…)` |
    /// | `nextset://workout` | `.activeWorkout` |
    /// | `nextset://today/start` | `.startTodaysWorkout` |
    /// | `nextset://body/log-weight` | `.logBodyWeight` |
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
        case ("body", 1) where path[0] == "log-weight":
            self = .logBodyWeight
        case ("more", 1):
            guard let destination = MoreDestination(rawValue: path[0]) else { return nil }
            self = .more(destination)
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
        case .more(let destination): text = "\(Self.scheme)://more/\(destination.rawValue)"
        case .activeWorkout: text = "\(Self.scheme)://workout"
        case .startTodaysWorkout: text = "\(Self.scheme)://today/start"
        case .logBodyWeight: text = "\(Self.scheme)://body/log-weight"
        }
        // The text is built from fixed ASCII pieces, so it always parses.
        return URL(string: text) ?? URL(fileURLWithPath: "/")
    }

    /// The tab the link belongs to; `nil` for a link that does not change the tab.
    var tab: AppTab? {
        switch self {
        case .tab(let tab): tab
        case .more: .more
        case .activeWorkout: nil
        case .startTodaysWorkout: .today
        case .logBodyWeight: .body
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
        if let tab = link.tab {
            selectedTab = tab
        }
        switch link {
        case .tab:
            break
        case .more(let destination):
            var path = NavigationPath()
            path.append(destination)
            paths[.more] = path
        case .activeWorkout, .startTodaysWorkout, .logBodyWeight:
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
