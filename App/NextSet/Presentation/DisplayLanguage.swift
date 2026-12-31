import Foundation

/// The language a presenter writes in.
///
/// Every screen uses ``app``: the language the app is shown in (``AppLanguage``). ``english`` and ``hebrew`` exist so that unit
/// tests and previews can render one text in both languages inside one process; they read the compiled
/// String Catalog of that language from the app bundle.
///
/// ```swift
/// WorkoutWords.answer(set.rir)                     // the app's language
/// WorkoutWords.answer(set.rir, language: .hebrew)  // a test
/// ```
enum DisplayLanguage: String, CaseIterable, Sendable {
    /// The language the app is shown in.
    case app
    /// English, whatever the app runs in.
    case english
    /// Hebrew, whatever the app runs in.
    case hebrew

    /// The bundle the localized strings are looked up in.
    var bundle: Bundle {
        switch self {
        case .app: AppLanguage.bundle
        case .english: AppLanguage.bundle(for: "en")
        case .hebrew: AppLanguage.bundle(for: "he")
        }
    }

    /// The locale numbers, dates and durations are formatted with.
    var locale: Locale {
        switch self {
        case .app: AppLanguage.locale
        case .english: Locale(identifier: "en_US")
        case .hebrew: Locale(identifier: "he_IL")
        }
    }

    /// `true` when the language is written right to left.
    var isRightToLeft: Bool {
        locale.language.characterDirection == .rightToLeft
    }
}
