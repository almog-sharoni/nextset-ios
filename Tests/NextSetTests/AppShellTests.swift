import Foundation
import Testing
@testable import NextSet

/// Tests of the app shell: launch environment, tabs and the compiled String Catalogs.
@Suite("App shell")
struct AppShellTests {
    // MARK: Launch environment

    @Test("The unit tests are detected, and they are not UI tests")
    func launchEnvironmentOfThisProcess() {
        #expect(LaunchEnvironment.isHostingUnitTests)
        #expect(!LaunchEnvironment.isUITesting)
        #expect(LaunchEnvironment.usesEphemeralData)
    }

    @Test("The -uiTesting argument is recognised")
    func uiTestingArgument() {
        #expect(LaunchEnvironment.isUITesting(arguments: ["/path/NextSet", "-uiTesting"]))
        #expect(LaunchEnvironment.isUITesting(arguments: ["-AppleLanguages", "(he)", "-uiTesting"]))
        #expect(!LaunchEnvironment.isUITesting(arguments: ["/path/NextSet"]))
        #expect(!LaunchEnvironment.isUITesting(arguments: ["-uitesting"]))
        #expect(!LaunchEnvironment.isUITesting(arguments: []))
    }

    @Test("A test host is recognised by its environment")
    func unitTestEnvironment() {
        #expect(LaunchEnvironment.isHostingUnitTests(environment: ["XCTestConfigurationFilePath": "/tmp/x"]))
        #expect(LaunchEnvironment.isHostingUnitTests(environment: ["XCTestConfigurationFilePath": ""]))
        #expect(!LaunchEnvironment.isHostingUnitTests(environment: ["HOME": "/"]))
        #expect(!LaunchEnvironment.isHostingUnitTests(environment: [:]))
    }

    // MARK: Tabs

    @Test("There are five tabs in the agreed order")
    func tabOrder() {
        #expect(AppTab.allCases == [.today, .history, .progress, .body, .more])
    }

    @Test("Screen identifiers are stable and tab symbols are unique")
    func tabIdentifiers() {
        #expect(AppTab.allCases.map(\.screenAccessibilityIdentifier)
            == ["screen.today", "screen.history", "screen.progress", "screen.body", "screen.more"])
        // The symbols of docs/DESIGN.md section 3.
        #expect(AppTab.allCases.map(\.systemImage) == [
            "figure.strengthtraining.traditional", "calendar", "chart.line.uptrend.xyaxis", "scalemass", "ellipsis.circle",
        ])
    }

    // MARK: String Catalogs

    @Test("The app bundle contains English and Hebrew")
    func bundleLocalizations() {
        #expect(Set(Bundle.main.localizations).isSuperset(of: ["en", "he"]))
    }

    @Test("Hebrew tab titles come from the String Catalog", arguments: [
        ("Today", "היום"),
        ("History", "היסטוריה"),
        ("Progress", "התקדמות"),
        ("Body", "גוף"),
        ("More", "עוד"),
        ("This screen is not built yet.", "המסך הזה עדיין לא נבנה."),
    ])
    func hebrewStrings(key: String, expected: String) throws {
        let hebrew = try localizedBundle("he")
        #expect(hebrew.localizedString(forKey: key, value: "<missing>", table: nil) == expected)
    }

    @Test("The Home Screen name is NextSet in English and הסט הבא in Hebrew")
    func displayName() throws {
        #expect(Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String == "NextSet")
        let hebrew = try localizedBundle("he")
        #expect(
            hebrew.localizedString(forKey: "CFBundleDisplayName", value: "<missing>", table: "InfoPlist") == "הסט הבא"
        )
        let english = try localizedBundle("en")
        #expect(
            english.localizedString(forKey: "CFBundleDisplayName", value: "<missing>", table: "InfoPlist") == "NextSet"
        )
    }

    /// The `.lproj` bundle of one language inside the app bundle.
    private func localizedBundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }
}
