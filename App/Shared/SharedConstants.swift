import Foundation

// Constants shared by the app and the widget extension (this folder is compiled into both).
// Both targets get the same values from their own Info.plist, which is filled from Config/Shared.xcconfig.

/// The App Group shared by the app and its extensions (SwiftData store, shared settings).
enum AppGroup {
    /// Info.plist key that holds the App Group identifier.
    static let infoPlistKey = "AppGroupIdentifier"

    /// The App Group identifier of the running bundle, for example `group.com.example.nextset`.
    /// `nil` when the Info.plist has no usable value.
    static var identifier: String? {
        identifier(in: .main)
    }

    /// The App Group identifier named by the Info.plist of `bundle`.
    /// - Returns: The identifier, or `nil` when the key is missing, empty or still an unexpanded build setting.
    static func identifier(in bundle: Bundle) -> String? {
        InfoPlistValue.string(bundle.object(forInfoDictionaryKey: infoPlistKey))
    }

    /// The shared container folder, or `nil` when the group is not available to this process
    /// (no identifier, or the entitlement is missing).
    static var containerURL: URL? {
        guard let identifier else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}

/// Build-time switches of the running bundle.
enum AppConfiguration {
    /// Info.plist key that holds the iCloud switch (`ICLOUD_ENABLED` in Config/Shared.xcconfig).
    static let iCloudEnabledInfoPlistKey = "ICloudEnabled"

    /// Info.plist key that holds the CloudKit container identifier.
    static let iCloudContainerInfoPlistKey = "ICloudContainerIdentifier"

    /// Whether this build was made with `ICLOUD_ENABLED = YES`. `false` when the key is missing.
    static var isICloudEnabled: Bool {
        isICloudEnabled(in: .main)
    }

    /// Whether the Info.plist of `bundle` switches iCloud sync on.
    static func isICloudEnabled(in bundle: Bundle) -> Bool {
        InfoPlistValue.flag(bundle.object(forInfoDictionaryKey: iCloudEnabledInfoPlistKey))
    }

    /// The CloudKit container identifier of the running bundle, for example `iCloud.com.example.nextset`.
    /// `nil` when the Info.plist has no usable value.
    static var iCloudContainerIdentifier: String? {
        InfoPlistValue.string(Bundle.main.object(forInfoDictionaryKey: iCloudContainerInfoPlistKey))
    }
}

/// Reads raw Info.plist values. Build settings arrive as strings (`YES`, `NO`, identifiers).
enum InfoPlistValue {
    /// A non-empty string.
    /// - Returns: The trimmed string, or `nil` when `raw` is not a string, is empty, or still contains an
    ///   unexpanded build setting such as `$(APP_GROUP_ID)`.
    static func string(_ raw: Any?) -> String? {
        guard let value = raw as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
        return trimmed
    }

    /// A switch.
    /// - Returns: `true` for a true Boolean or number, and for the strings `YES`, `TRUE` and `1` in any
    ///   letter case; `false` for everything else, including a missing value.
    static func flag(_ raw: Any?) -> Bool {
        if let value = raw as? Bool { return value }
        if let value = raw as? String {
            return ["YES", "TRUE", "1"].contains(value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
        }
        return false
    }
}
