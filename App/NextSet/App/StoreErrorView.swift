import LiftData
import SwiftUI

/// Shown instead of the app when the store cannot be opened. The app never crashes on a damaged store
/// and never continues with an empty one: logged sets would be lost without the user noticing.
///
/// The screen says that nothing was deleted, shows the technical reason, offers to try again and to
/// save a copy of the raw store files ("export what we can"): the files can be kept or sent to support
/// before the app is reinstalled.
struct StoreErrorView: View {
    /// Why the store could not be opened.
    let error: ModelContainerError
    /// Tries to open the store again.
    let retry: () -> Void

    /// The store files that exist on disk (the store, its write-ahead log and its index).
    private var storeFiles: [URL] {
        // Under UI testing the app uses a temporary store; that is the one to offer.
        StoreErrorView.existingStoreFiles(
            store: LaunchEnvironment.isUITesting ? AppBootstrap.uiTestStoreURL() : nil
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.system(.largeTitle))
                    .foregroundStyle(Theme.warning)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text("NextSet cannot open your data", comment: "Title of the screen shown when the database cannot be opened")
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("screen.storeError")
                    Text(
                        "Your workouts are still on this iPhone. Nothing was deleted.",
                        comment: "Explanation on the screen shown when the database cannot be opened"
                    )
                    .foregroundStyle(.secondary)
                }

                Card {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Technical details", comment: "Heading above the technical error text")
                            .font(.subheadline.weight(.semibold))
                        Text(verbatim: error.description)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if !storeFiles.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        ReasonLine(
                            .info,
                            text: "Before you reinstall the app, save a copy of the data files. They hold everything you logged."
                        )
                        ShareLink(items: storeFiles) {
                            Label {
                                Text("Save a copy of the data files", comment: "Button: share the raw database files")
                            } icon: {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .font(.headline)
                            .padding(.horizontal, Theme.Spacing.m)
                            .padding(.vertical, Theme.Spacing.xs)
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
                        }
                        .buttonStyle(SecondaryButtonStyle(isDestructive: false))
                        .accessibilityIdentifier("storeError.export")
                    }
                }
            }
            .padding(Theme.Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton("Try again", systemImage: "arrow.clockwise", action: retry)
                .accessibilityIdentifier("storeError.retry")
                .padding(.horizontal, Theme.Spacing.l)
                .padding(.vertical, Theme.Spacing.s)
                // Opaque: at large text sizes the details scroll behind the button.
                .background(Theme.background)
        }
        .opaqueStatusBar()
        .screenBackground()
    }

    /// The files of an on-disk store that exist: `NextSet.store`, `NextSet.store-wal`, `NextSet.store-shm`.
    /// - Parameters:
    ///   - store: The store file; `nil` means the app's store in the App Group container.
    ///   - fileManager: The file manager to ask.
    /// - Returns: The existing files; empty when the store location is not available.
    static func existingStoreFiles(store: URL? = nil, fileManager: FileManager = .default) -> [URL] {
        let location = store ?? (try? ModelContainerFactory.storeURL(
            appGroupIdentifier: AppGroup.identifier,
            fileManager: fileManager
        ))
        guard let location else { return [] }
        return ["", "-wal", "-shm"]
            .map { URL(fileURLWithPath: location.path + $0) }
            .filter { fileManager.fileExists(atPath: $0.path) }
    }
}

#Preview("Store error") {
    StoreErrorView(error: .storeUnavailable(reason: "The file is damaged.")) {}
}
