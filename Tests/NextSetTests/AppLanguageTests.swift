import Foundation
import LiftData
import Testing
@testable import NextSet

/// The language chosen inside the app. The unit tests run in English; every test binds its own
/// `AppLanguage.store`, so that no other test sees a language it did not choose.
@MainActor
@Suite("The language of the app")
struct AppLanguageTests {
    private func world(_ body: (SharedSettings, UserDefaults) throws -> Void) throws {
        let name = "NextSet.tests.language.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try AppLanguage.$store.withValue(AppLanguage.Store()) {
            try body(SharedSettings(defaults: defaults), defaults)
        }
    }

    @Test("Hebrew is stored in the App Group settings, and words and formats follow at once")
    func hebrew() throws {
        try world { settings, defaults in
            AppLanguage.choose(.hebrew, settings: settings, defaults: defaults)
            #expect(settings.languageCode == "he")
            #expect(defaults.string(forKey: SharedSettings.Key.appLanguage.rawValue) == "he")
            #expect(defaults.stringArray(forKey: AppLanguage.systemKey) == ["he"])
            #expect(AppLanguage.code == "he")
            #expect(DisplayLanguage.app.locale.language.languageCode?.identifier == "he")
            #expect(DisplayLanguage.app.isRightToLeft)
            #expect(AppTab.plan.title.inAppLanguage == "תוכנית")
            #expect(String(localized: "Settings", bundle: .appLanguage) == "הגדרות")
            #expect(DateText.weekdayName(1) == DateText.weekdayName(1, language: .hebrew))
            #expect(DateText.weekdayName(1) != DateText.weekdayName(1, language: .english))
            #expect(LTR.measure("45 kg").hasPrefix("\u{2067}"))
        }
    }

    @Test("Automatic removes the choice completely")
    func automatic() throws {
        try world { settings, defaults in
            AppLanguage.choose(.hebrew, settings: settings, defaults: defaults)
            AppLanguage.choose(.automatic, settings: settings, defaults: defaults)
            #expect(settings.languageCode == nil)
            #expect(defaults.object(forKey: SharedSettings.Key.appLanguage.rawValue) == nil)
            #expect(defaults.object(forKey: AppLanguage.systemKey) as? [String] != ["he"])
            #expect(AppLanguage.code == "en")
            #expect(AppTab.plan.title.inAppLanguage == "Plan")
        }
    }

    @Test("A stored choice is applied at the start; a language of the launch arguments wins over it")
    func launch() throws {
        try world { settings, defaults in
            settings.languageCode = "he"
            AppLanguage.applyAtLaunch(settings, arguments: ["app", "-AppleLanguages", "(en)"], defaults: defaults)
            #expect(AppLanguage.code == "en")
            AppLanguage.applyAtLaunch(settings, arguments: ["app"], defaults: defaults)
            #expect(AppLanguage.code == "he")
            #expect(defaults.stringArray(forKey: AppLanguage.systemKey) == ["he"])
        }
        try world { settings, defaults in
            AppLanguage.applyAtLaunch(settings, arguments: ["app"], defaults: defaults)
            #expect(AppLanguage.override == nil)
            #expect(defaults.stringArray(forKey: AppLanguage.systemKey) != ["he"])
        }
    }

    @Test("The iPhone's languages decide what Automatic is")
    func systemLanguage() {
        #expect(AppLanguage.systemCode(preferred: ["he-IL", "en-US"]) == "he")
        #expect(AppLanguage.systemCode(preferred: ["en-IL", "he-IL"]) == "en")
        #expect(AppLanguage.systemCode(preferred: ["fr-FR"]) == "en")
    }

    @Test("The app and its widgets carry both languages")
    func bundles() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widgets = try FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil)
            .first { $0.pathExtension == "appex" && $0.lastPathComponent.contains("Widgets") }
        let bundle = try #require(widgets.flatMap { Bundle(url: $0) })
        for code in ["en", "he"] {
            #expect(AppLanguage.bundle(for: code) != .main)
            #expect(bundle.path(forResource: code, ofType: "lproj") != nil, "widgets: \(code).lproj")
        }
    }
}
