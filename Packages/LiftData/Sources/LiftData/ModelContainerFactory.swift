import Foundation
import LiftCore
import SwiftData

/// Why ``ModelContainerFactory`` could not create a container. The app shows the failure and can
/// offer to continue with an in-memory container; it never crashes.
public enum ModelContainerError: Error, Hashable, Sendable, CustomStringConvertible {
    /// Neither the App Group container nor Application Support could be used for the store file.
    /// `reason` is the description of the underlying file system error.
    case storeLocationUnavailable(reason: String)
    /// SwiftData could not open or create the store (damaged file, failed migration, CloudKit
    /// set-up that does not fit the schema). `reason` is the description of the underlying error.
    case storeUnavailable(reason: String)

    /// A short English description for logs.
    public var description: String {
        switch self {
        case .storeLocationUnavailable(let reason): "No place for the store file: \(reason)"
        case .storeUnavailable(let reason): "The store could not be opened: \(reason)"
        }
    }
}

/// Creates the app's `ModelContainer` with the schema of ``AppSchema`` and the migration plan
/// ``AppMigrationPlan``.
///
/// Where the data lives:
/// - `inMemory == true`: in memory only, nothing touches the disk (tests, `-uiTesting`, previews).
/// - otherwise: a file named ``storeFileName`` in the App Group container (``AppGroup``), so that
///   the widget extension and the intents read the same store; if the App Group is not available,
///   in Application Support.
///
/// CloudKit: the store is mirrored to the user's private database only when `cloudSync` is `true`
/// and the Info.plist names a CloudKit container; in every other case CloudKit is off (`.none`).
public enum ModelContainerFactory {
    /// Info.plist key that holds the App Group identifier (same as ``AppGroup/infoPlistKey``).
    public static let appGroupInfoKey = AppGroup.infoPlistKey

    /// Info.plist key that holds the CloudKit container identifier (set in `Config/*-Info.plist`).
    public static let iCloudContainerInfoKey = "ICloudContainerIdentifier"

    /// File name of the on-disk store.
    public static let storeFileName = "NextSet.store"

    /// The models stored by the container (``AppSchema/schema``).
    public static var schema: Schema {
        AppSchema.schema
    }

    /// Creates the container of the running app or extension.
    /// - Parameters:
    ///   - inMemory: `true` keeps everything in memory; nothing is read from or written to disk.
    ///   - cloudSync: `true` mirrors the on-disk store to the user's private CloudKit database.
    ///     It is ignored for in-memory containers, and when the Info.plist names no CloudKit
    ///     container. Pass the value of the Info.plist flag `ICloudEnabled`.
    ///   - bundle: The bundle whose Info.plist names the App Group and the CloudKit container.
    /// - Returns: A ready container.
    /// - Throws: ``ModelContainerError`` when no place for the store file can be found or the store
    ///   cannot be opened.
    public static func make(
        inMemory: Bool = false,
        cloudSync: Bool = false,
        bundle: Bundle = .main
    ) throws(ModelContainerError) -> ModelContainer {
        let schema = self.schema
        if inMemory {
            let configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                allowsSave: true,
                groupContainer: .none,
                cloudKitDatabase: .none
            )
            return try container(schema: schema, configuration: configuration)
        }
        let url: URL
        do {
            url = try storeURL(appGroupIdentifier: AppGroup.identifier(in: bundle))
        } catch {
            throw ModelContainerError.storeLocationUnavailable(reason: String(describing: error))
        }
        return try make(
            storeURL: url,
            cloudKitContainerIdentifier: cloudKitContainerIdentifier(cloudSync: cloudSync, bundle: bundle)
        )
    }

    /// The CloudKit container that a store made by ``make(inMemory:cloudSync:bundle:)`` mirrors to.
    /// - Parameters:
    ///   - inMemory: Whether the container is in memory only.
    ///   - cloudSync: Whether sync was asked for.
    ///   - bundle: The bundle whose Info.plist names the CloudKit container.
    /// - Returns: The container identifier when the store is on disk, sync was asked for and the
    ///   Info.plist names a container; `nil`, meaning no CloudKit at all, in every other case.
    public static func cloudKitContainerIdentifier(
        inMemory: Bool = false,
        cloudSync: Bool,
        bundle: Bundle = .main
    ) -> String? {
        guard !inMemory, cloudSync else { return nil }
        return AppGroup.infoString(iCloudContainerInfoKey, in: bundle)
    }

    /// Creates a container whose store is the file at `storeURL`.
    /// - Parameters:
    ///   - storeURL: The store file. It is created when it does not exist; its folder must exist.
    ///   - cloudKitContainerIdentifier: The CloudKit container whose private database mirrors the
    ///     store; `nil` (the default) for no CloudKit.
    /// - Returns: A ready container.
    /// - Throws: ``ModelContainerError/storeUnavailable(reason:)`` when the store cannot be opened.
    public static func make(
        storeURL: URL,
        cloudKitContainerIdentifier: String? = nil
    ) throws(ModelContainerError) -> ModelContainer {
        let schema = self.schema
        let database: ModelConfiguration.CloudKitDatabase
        if let cloudKitContainerIdentifier {
            database = .private(cloudKitContainerIdentifier)
        } else {
            database = .none
        }
        let configuration = ModelConfiguration(
            schema: schema,
            url: storeURL,
            allowsSave: true,
            cloudKitDatabase: database
        )
        return try container(schema: schema, configuration: configuration)
    }

    /// The location of the on-disk store.
    /// - Parameters:
    ///   - appGroupIdentifier: The App Group to use, or `nil` to go straight to the fallback.
    ///   - fileManager: The file manager to ask.
    /// - Returns: `<App Group container>/NextSet.store`, or `<Application Support>/NextSet.store`
    ///   when the group is `nil` or not available to this process. The Application Support folder
    ///   is created if needed.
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

    private static func container(
        schema: Schema,
        configuration: ModelConfiguration
    ) throws(ModelContainerError) -> ModelContainer {
        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: AppMigrationPlan.self,
                configurations: [configuration]
            )
        } catch {
            throw ModelContainerError.storeUnavailable(reason: String(describing: error))
        }
    }
}
