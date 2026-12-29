import Foundation
import LiftCore
import SwiftData

/// Creates the app's `ModelContainer`.
///
/// This is the first, small version. The container holds only the placeholder model ``SchemaProbe``;
/// the versioned schema, the migration plan and the real models are added to ``schema`` later.
///
/// Where the data lives:
/// - `inMemory == true`: in memory only, nothing touches the disk (tests, `-uiTesting`, previews).
/// - otherwise: a file named ``storeFileName`` in the App Group container, so that the widget
///   extension reads the same store; if the App Group is not available, in Application Support.
public enum ModelContainerFactory {
    /// Info.plist key that holds the App Group identifier (set in `Config/*-Info.plist`).
    public static let appGroupInfoKey = "AppGroupIdentifier"

    /// Info.plist key that holds the CloudKit container identifier (set in `Config/*-Info.plist`).
    public static let iCloudContainerInfoKey = "ICloudContainerIdentifier"

    /// File name of the on-disk store.
    public static let storeFileName = "NextSet.store"

    /// The models stored by the container.
    public static var schema: Schema {
        Schema([SchemaProbe.self])
    }

    /// Creates a container.
    /// - Parameters:
    ///   - inMemory: `true` keeps everything in memory; nothing is read from or written to disk.
    ///   - cloudSync: `true` mirrors the on-disk store to the user's private CloudKit database.
    ///     It is ignored for in-memory containers, and when the Info.plist names no CloudKit container.
    ///   - bundle: The bundle whose Info.plist names the App Group and the CloudKit container.
    /// - Returns: A ready container.
    /// - Throws: The SwiftData error when the store cannot be opened, or a file system error when the
    ///   fallback folder cannot be created.
    public static func make(
        inMemory: Bool = false,
        cloudSync: Bool = false,
        bundle: Bundle = .main
    ) throws -> ModelContainer {
        let schema = self.schema
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                allowsSave: true,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
        } else {
            let url = try storeURL(appGroupIdentifier: infoString(appGroupInfoKey, in: bundle))
            let database = cloudKitDatabase(
                cloudSync: cloudSync,
                containerIdentifier: infoString(iCloudContainerInfoKey, in: bundle)
            )
            configuration = ModelConfiguration(
                schema: schema,
                url: url,
                allowsSave: true,
                cloudKitDatabase: database
            )
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// The location of the on-disk store.
    /// - Parameters:
    ///   - appGroupIdentifier: The App Group to use, or `nil` to go straight to the fallback.
    ///   - fileManager: The file manager to ask.
    /// - Returns: `<App Group container>/NextSet.store`, or `<Application Support>/NextSet.store` when the
    ///   group is `nil` or not available to this process. The Application Support folder is created if needed.
    /// - Throws: A file system error when the Application Support folder cannot be found or created.
    public static func storeURL(
        appGroupIdentifier: String?,
        fileManager: FileManager = .default
    ) throws -> URL {
        if let appGroupIdentifier,
           let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            return container.appendingPathComponent(storeFileName, isDirectory: false)
        }
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appendingPathComponent(storeFileName, isDirectory: false)
    }

    /// The CloudKit setting for an on-disk store.
    /// - Parameters:
    ///   - cloudSync: Whether sync was asked for.
    ///   - containerIdentifier: The CloudKit container, or `nil` when the Info.plist names none.
    /// - Returns: The private database of the container when sync is asked for and a container is named;
    ///   otherwise no CloudKit at all.
    static func cloudKitDatabase(
        cloudSync: Bool,
        containerIdentifier: String?
    ) -> ModelConfiguration.CloudKitDatabase {
        guard cloudSync, let containerIdentifier else { return .none }
        return .private(containerIdentifier)
    }

    /// Reads a non-empty string from the Info.plist of `bundle`.
    /// A value that still contains an unexpanded build setting (`$(…)`) counts as missing.
    static func infoString(_ key: String, in bundle: Bundle) -> String? {
        guard let value = bundle.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
        return trimmed
    }
}
