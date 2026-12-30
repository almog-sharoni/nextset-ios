import SwiftUI

/// The screens reached from the More tab (docs/DESIGN.md 4.6).
///
/// The raw value is the last path component of the screen's deep link: `nextset://more/settings`.
/// To open one from anywhere: `router.open(.more(.settings))`.
enum MoreDestination: String, CaseIterable, Identifiable, Hashable, Sendable {
    /// The plan editor.
    case plan
    /// The exercise library.
    case library
    /// Units, first weekday, timer sound, haptics, language.
    case settings
    /// Export and restore.
    case backup
    /// Version and privacy statement.
    case about

    var id: String { rawValue }

    /// The row title and the navigation title of the screen.
    var title: LocalizedStringResource {
        switch self {
        case .plan: LocalizedStringResource("Plan", comment: "More tab row and screen title: the training plan editor")
        case .library: LocalizedStringResource("Exercise library", comment: "More tab row and screen title")
        case .settings: LocalizedStringResource("Settings", comment: "More tab row and screen title")
        case .backup: LocalizedStringResource("Backup", comment: "More tab row and screen title: export and restore")
        case .about: LocalizedStringResource("About", comment: "More tab row and screen title: version and privacy")
        }
    }

    /// The SF Symbol of the row.
    var systemImage: String {
        switch self {
        case .plan: "list.bullet.clipboard"
        case .library: "books.vertical"
        case .settings: "gearshape"
        case .backup: "externaldrive"
        case .about: "info.circle"
        }
    }

    /// Identifier of the row in the More list, for UI tests: `more.plan`, …
    var rowAccessibilityIdentifier: String { "more.\(rawValue)" }

    /// Identifier of an element on the destination screen, for UI tests: `screen.more.plan`, …
    var screenAccessibilityIdentifier: String { "screen.more.\(rawValue)" }
}
