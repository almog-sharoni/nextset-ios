import Foundation

/// The language a presenter writes in.
///
/// Every screen uses ``app``: the language the app runs in. ``english`` and ``hebrew`` exist so that unit
/// tests and previews can render one text in both languages inside one process; they read the compiled
/// String Catalog of that language from the app bundle.
///
/// ```swift
/// SuggestionPresenter.reason(for: suggestion)                     // the app's language
/// SuggestionPresenter.reason(for: suggestion, language: .hebrew)  // a test
/// ```
enum DisplayLanguage: String, CaseIterable, Sendable {
    /// The language the app runs in.
    case app
    /// English, whatever the app runs in.
    case english
    /// Hebrew, whatever the app runs in.
    case hebrew

    /// The bundle the localized strings are looked up in.
    var bundle: Bundle {
        switch self {
        case .app: .main
        case .english: Self.languageBundle("en")
        case .hebrew: Self.languageBundle("he")
        }
    }

    /// The locale numbers, dates and durations are formatted with.
    var locale: Locale {
        switch self {
        case .app: .current
        case .english: Locale(identifier: "en_US")
        case .hebrew: Locale(identifier: "he_IL")
        }
    }

    /// `true` when the language is written right to left.
    var isRightToLeft: Bool {
        locale.language.characterDirection == .rightToLeft
    }

    /// The `.lproj` folder of a language inside the app bundle; the app bundle itself when it is missing.
    private static func languageBundle(_ code: String) -> Bundle {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }
}
