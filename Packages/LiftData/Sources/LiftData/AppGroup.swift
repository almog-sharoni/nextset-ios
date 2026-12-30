import Foundation

/// The App Group shared by the app, its widgets and its intents: the place of the SwiftData store
/// and of ``SharedSettings``.
///
/// The identifier is not hard-coded. Every target reads it from its own Info.plist (key
/// ``infoPlistKey``), which the build fills from `Config/Shared.xcconfig`.
public enum AppGroup {
    /// Info.plist key that holds the App Group identifier.
    public static let infoPlistKey = "AppGroupIdentifier"

    /// The App Group identifier of the running bundle, for example `group.com.example.nextset`;
    /// `nil` when its Info.plist has no usable value.
    public static var identifier: String? {
        identifier(in: .main)
    }

    /// The App Group identifier named by the Info.plist of `bundle`.
    /// - Returns: The trimmed identifier, or `nil` when the key is missing, empty, not a string, or
    ///   still an unexpanded build setting such as `$(APP_GROUP_ID)`.
    public static func identifier(in bundle: Bundle) -> String? {
        infoString(infoPlistKey, in: bundle)
    }

    /// The shared container folder of the running bundle; `nil` when the group is not available to
    /// this process (no identifier, or the entitlement is missing).
    public static var containerURL: URL? {
        containerURL(in: .main)
    }

    /// The shared container folder of the group named by `bundle`.
    /// - Parameters:
    ///   - bundle: The bundle whose Info.plist names the group.
    ///   - fileManager: The file manager to ask.
    /// - Returns: The folder, or `nil` when the group is not available to this process.
    public static func containerURL(in bundle: Bundle, fileManager: FileManager = .default) -> URL? {
        guard let identifier = identifier(in: bundle) else { return nil }
        return fileManager.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// The `UserDefaults` shared by the app and its extensions; the standard defaults when the
    /// running bundle names no App Group.
    public static var userDefaults: UserDefaults {
        userDefaults(in: .main)
    }

    /// The `UserDefaults` of the group named by `bundle`.
    /// - Returns: The group's defaults, or `UserDefaults.standard` when the bundle names no group.
    public static func userDefaults(in bundle: Bundle) -> UserDefaults {
        guard let identifier = identifier(in: bundle), let defaults = UserDefaults(suiteName: identifier) else {
            return .standard
        }
        return defaults
    }

    /// Reads a non-empty string from the Info.plist of `bundle`. A value that still contains an
    /// unexpanded build setting (`$(…)`) counts as missing.
    static func infoString(_ key: String, in bundle: Bundle) -> String? {
        guard let value = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
        return trimmed
    }

    /// Reads a switch from the Info.plist of `bundle`. Build settings arrive as text, so `YES`,
    /// `TRUE` and `1` (in any letter case) count as on, like a true Boolean; everything else,
    /// a missing key included, is off.
    static func infoFlag(_ key: String, in bundle: Bundle) -> Bool {
        let raw = bundle.object(forInfoDictionaryKey: key)
        if let value = raw as? Bool {
            return value
        }
        guard let text = infoString(key, in: bundle) else { return false }
        return ["YES", "TRUE", "1"].contains(text.uppercased())
    }
}
