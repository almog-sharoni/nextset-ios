import LiftData
import SwiftUI
import UIKit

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

    @State private var showsDetails = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 44, weight: .medium))
                        .foregroundStyle(WorkoutColors.petrol.text)
                        .frame(width: 104, height: 104)
                        .background(WorkoutColors.petrol.disc, in: Circle())
                        .accessibilityHidden(true)
                    Text("Your training log won’t open right now", comment: "Title of the screen shown when the database cannot be opened")
                        .typeStyle(.largeSheetTitle)
                        .foregroundStyle(Theme.ink)
                        .balanced()
                        .padding(.top, Theme.Spacing.xl)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("screen.storeError")
                    Text(
                        "Nothing was deleted. Your workouts are still on this iPhone.",
                        comment: "Explanation on the screen shown when the database cannot be opened"
                    )
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .balanced()
                    .padding(.top, Theme.Spacing.s)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.l)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Spacing.s) {
                MainButton("Try again", action: retry)
                    .accessibilityIdentifier("storeError.retry")
                if !storeFiles.isEmpty {
                    ShareLink(items: storeFiles) {
                        Label {
                            Text("Save a copy of the data", comment: "Button: share the raw database files")
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                            .typeStyle(.button)
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.quietButton)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("storeError.export")
                }
                TextButton("Technical details", kind: .neutral) { showsDetails = true }
                    .accessibilityIdentifier("storeError.details")
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.page)
        }
        .opaqueStatusBar()
        .screenBackground()
        .workoutColors(.petrol)
        .sheet(isPresented: $showsDetails) { details }
    }

    private var details: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                SheetHeader("Technical details") { showsDetails = false }
                Text(verbatim: error.description)
                    .font(.footnote.monospaced())
                    .foregroundStyle(Theme.sub)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                QuietButton("Copy", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = error.description
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
