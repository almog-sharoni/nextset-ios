import Foundation
import Testing
@testable import NextSet

/// Checks the wiring between Config/Shared.xcconfig, the Info.plist and the running app bundle.
/// The tests run inside the app, so `Bundle.main` is NextSet.app.
@Suite("Bundle configuration")
struct AppConfigurationTests {
    @Test("The app bundle id ends with .nextset")
    func bundleIdentifier() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        #expect(bundleID.hasSuffix(".nextset"))
        #expect(!bundleID.contains("$("))
    }

    @Test("The App Group identifier is group.<bundle id>")
    func appGroupIdentifier() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        let group = try #require(AppGroup.identifier)
        #expect(group == "group.\(bundleID)")
    }

    @Test("The CloudKit container identifier is iCloud.<bundle id>")
    func iCloudContainerIdentifier() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        #expect(AppConfiguration.iCloudContainerIdentifier == "iCloud.\(bundleID)")
    }

    @Test("The iCloud switch in the Info.plist is YES or NO and is read as such")
    func iCloudSwitch() throws {
        let raw = try #require(
            Bundle.main.object(forInfoDictionaryKey: AppConfiguration.iCloudEnabledInfoPlistKey) as? String
        )
        #expect(["YES", "NO"].contains(raw))
        #expect(AppConfiguration.isICloudEnabled == (raw == "YES"))
    }

    @Test("The App Group container is available to the app")
    func appGroupContainer() throws {
        let url = try #require(AppGroup.containerURL)
        #expect(url.isFileURL)
    }

    @Test("The app declares Live Activities, portrait only, and both languages")
    func infoPlistKeys() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["NSSupportsLiveActivities"] as? Bool == true)
        #expect(info["UISupportedInterfaceOrientations"] as? [String] == ["UIInterfaceOrientationPortrait"])
        #expect(Set(info["CFBundleLocalizations"] as? [String] ?? []) == ["en", "he"])
        #expect(info["CFBundleDevelopmentRegion"] as? String == "en")
        #expect(info["UILaunchScreen"] != nil)
    }

    @Test("The version comes from the xcconfig")
    func version() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)
        #expect(!version.isEmpty && !version.contains("$("))
        #expect(!build.isEmpty && !build.contains("$("))
    }

    @Test("Info.plist strings: empty and unexpanded values count as missing", arguments: [
        ("group.com.example.nextset", "group.com.example.nextset"),
        ("  padded  ", "padded"),
        ("", nil),
        ("   ", nil),
        ("$(APP_GROUP_ID)", nil),
        ("group.$(BUNDLE_ID_PREFIX).nextset", nil),
    ] as [(String, String?)])
    func infoPlistString(raw: String, expected: String?) {
        #expect(InfoPlistValue.string(raw) == expected)
    }

    @Test("Info.plist strings: other types count as missing")
    func infoPlistStringWrongType() {
        #expect(InfoPlistValue.string(nil) == nil)
        #expect(InfoPlistValue.string(42) == nil)
        #expect(InfoPlistValue.string(true) == nil)
    }

    @Test("Info.plist flags: text", arguments: [
        ("YES", true), ("yes", true), ("TRUE", true), ("true", true), ("1", true), (" YES ", true),
        ("NO", false), ("no", false), ("false", false), ("0", false), ("", false), ("$(ICLOUD_ENABLED)", false),
    ])
    func infoPlistFlag(raw: String, expected: Bool) {
        #expect(InfoPlistValue.flag(raw) == expected)
    }

    @Test("Info.plist flags: Booleans and missing values")
    func infoPlistFlagOtherTypes() {
        #expect(InfoPlistValue.flag(true))
        #expect(!InfoPlistValue.flag(false))
        #expect(!InfoPlistValue.flag(nil))
    }
}
