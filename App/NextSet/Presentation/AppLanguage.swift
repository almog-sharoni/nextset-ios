import Foundation
import LiftData
import os

/// The languages offered in Settings.
enum AppLanguageChoice: CaseIterable, Identifiable, Sendable {
    /// As the iPhone: the app has no choice of its own.
    case automatic
    case english
    case hebrew

    var id: Self { self }

    /// The code that is stored in the settings; `nil` for ``automatic``.
    var code: String? {
        switch self {
        case .automatic: nil
        case .english: "en"
        case .hebrew: "he"
        }
    }

    /// The choice of a stored code. No code, and a code the app does not know, mean ``automatic``.
    init(code: String?) {
        self = Self.allCases.first { $0.code == code } ?? .automatic
    }
}

/// The language the app is shown in right now, and the way to change it (docs/decisions/language.md).
///
/// iOS fixes the language of a process when it starts. A language chosen later is therefore applied by hand:
/// strings are looked up in its `.lproj` bundle (`Bundle.appLanguage`), formats use ``locale``, and the root
/// view sets the locale and the direction (`appLanguageEnvironment`). The choice is also written to
/// `AppleLanguages`, so that everything the system draws follows from the next start.
///
/// Anything that writes words must ask here, not `Bundle.main` or `Locale.current`: use
/// `String(localized:bundle:)` with `.appLanguage`, or a `DisplayLanguage`.
enum AppLanguage {
    /// The `UserDefaults` key iOS reads the languages of an app from.
    static let systemKey = "AppleLanguages"

    /// The override. One for the process; a test binds its own to `store`, so that it disturbs no other.
    final class Store: Sendable {
        fileprivate let code = OSAllocatedUnfairLock<String?>(initialState: nil)
    }

    @TaskLocal static var store = Store()

    /// The language code that differs from the one the process started in; `nil` while they are the same.
    static var override: String? {
        store.code.withLock { $0 }
    }

    /// The language the process started in: "en" or "he".
    static var processCode: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }

    /// The language the app is shown in: "en" or "he".
    static var code: String {
        override ?? processCode
    }

    /// Whether a language is written from the right.
    static func isRightToLeft(_ code: String) -> Bool {
        Locale.Language(identifier: code).characterDirection == .rightToLeft
    }

    /// Where the words of the app's language are.
    static var bundle: Bundle {
        override.map(bundle(for:)) ?? .main
    }

    /// The locale of dates, numbers and durations: the app's language with the region of the iPhone.
    static var locale: Locale {
        override.map { locale(for: $0, region: Locale.current.region) } ?? .current
    }

    /// Shows the app in `code` from now on. Views are not redrawn by this: see `appLanguageEnvironment`.
    static func show(_ code: String) {
        let differs = code == processCode ? nil : code
        store.code.withLock { $0 = differs }
    }

    /// Applies the stored choice at the start of the app. A language given as a launch argument (the tests)
    /// wins over it.
    static func applyAtLaunch(
        _ settings: SharedSettings,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        defaults: UserDefaults = .standard
    ) {
        guard !arguments.contains("-" + systemKey), let code = settings.languageCode,
              AppLanguageChoice(code: code) != .automatic
        else { return }
        defaults.set([code], forKey: systemKey)
        show(code)
    }

    /// The user chose a language in the app: saved, and shown at once.
    ///
    /// ``AppLanguageChoice/automatic`` removes the choice completely, from the settings and from
    /// `AppleLanguages`.
    static func choose(
        _ choice: AppLanguageChoice,
        settings: SharedSettings,
        defaults: UserDefaults = .standard
    ) {
        if let code = choice.code {
            defaults.set([code], forKey: systemKey)
            show(code)
        } else {
            defaults.removeObject(forKey: systemKey)
            show(systemCode(preferred: Locale.preferredLanguages))
        }
        // Last: this is what redraws the screens.
        settings.languageCode = choice.code
    }

    /// The language iOS would show the app in for these preferred languages.
    static func systemCode(preferred: [String]) -> String {
        let available = Bundle.main.localizations.filter { $0 != "Base" }
        return Bundle.preferredLocalizations(from: available, forPreferences: preferred).first ?? "en"
    }

    /// The `.lproj` bundle of a language inside the app; the app bundle itself when it is missing.
    static func bundle(for code: String) -> Bundle {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) else {
            return .main
        }
        return bundle
    }

    /// The locale of a language in a region, e.g. "he_IL", "en_IL".
    static func locale(for code: String, region: Locale.Region?) -> Locale {
        var components = Locale.Components(languageCode: Locale.LanguageCode(code))
        components.region = region
        return Locale(components: components)
    }
}

extension Bundle {
    /// The strings of the language the app is shown in. Every `String(localized:)` of the app passes it.
    static var appLanguage: Bundle {
        AppLanguage.bundle
    }
}

extension LocalizedStringResource {
    /// The text in the language the app is shown in.
    var inAppLanguage: String {
        var resource = self
        resource.locale = AppLanguage.locale
        return String(localized: resource)  // l10n:ignore (the resource carries the language)
    }
}
