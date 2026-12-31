import Foundation
import LiftCore
import LiftData

/// What a widget found where the app leaves its snapshot.
enum WidgetContent: Hashable, Sendable {
    case snapshot(WidgetSnapshot)
    /// The app has not written anything yet.
    case missing
    /// There is a file and it cannot be read: before the first unlock after a restart.
    case unreadable
}

/// The place of the widgets' snapshot and of its pictures, in the App Group. The app writes, the extension only reads;
/// the extension never opens the database.
struct WidgetSnapshotFile: Sendable {
    let folder: URL

    /// The folder in the App Group; `nil` when the group is not available to this process.
    static var shared: WidgetSnapshotFile? {
        AppGroup.containerURL.map { WidgetSnapshotFile(folder: $0.appendingPathComponent("Widgets", isDirectory: true)) }
    }

    var url: URL { folder.appendingPathComponent("snapshot.json", isDirectory: false) }
    var pictureFolder: URL { folder.appendingPathComponent("pictures", isDirectory: true) }

    func read() -> WidgetContent {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let data = try? Data(contentsOf: url) else { return .unreadable }
        // A file of another version is as good as none: the app writes a new one when it opens.
        return WidgetSnapshot.decode(data).map(WidgetContent.snapshot) ?? .missing
    }

    /// Writes the snapshot. Readable after the first unlock, and left out of the device backup.
    /// - Returns: `false` when the file already holds exactly this.
    @discardableResult
    func write(_ snapshot: WidgetSnapshot) throws -> Bool {
        let data = try snapshot.encoded()
        if let old = try? Data(contentsOf: url), old == data { return false }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var written = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try written.setResourceValues(values)
        return true
    }

    /// The file of a picture for light or dark.
    static func pictureFile(_ name: String, dark: Bool) -> String {
        "\(name)-\(dark ? "dark" : "light").png"
    }
}

/// The kinds of the widgets, and where a tap on them leads (the links of `DeepLink`).
enum WidgetKinds {
    static let today = "NextSetToday"
    static let week = "NextSetWeek"
}

enum WidgetLinks {
    static let today = URL(string: "nextset://today")
    static let start = URL(string: "nextset://today/start")
    static let workout = URL(string: "nextset://workout")
}
