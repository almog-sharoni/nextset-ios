import SwiftUI

/// What a screen shows when its data could not be read: a plain sentence, the technical reason and,
/// when the caller can do something about it, a **Try again** button. An error is always shown, never
/// swallowed (docs/CONTRIBUTING.md section 13).
///
/// ```swift
/// .task(id: services.changes.history) {
///     do { workouts = try services.workouts.history(); failure = nil } catch { failure = error }
/// }
/// // …
/// if let failure { ErrorState(failure) { reload() } }
/// ```
struct ErrorState: View {
    private let details: String
    private let retry: (() -> Void)?

    /// Creates the error state of `error`.
    /// - Parameters:
    ///   - error: What went wrong; its description is shown as the technical details.
    ///   - retry: Reads the data again; `nil` for no button.
    init(_ error: any Error, retry: (() -> Void)? = nil) {
        self.details = String(describing: error)
        self.retry = retry
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Something went wrong", comment: "Title shown when data could not be read or saved")
            } icon: {
                Image(systemName: Theme.Symbol.warning)
            }
        } description: {
            VStack(spacing: Theme.Spacing.xs) {
                Text("Your data was not changed.", comment: "Shown under the title when data could not be read")
                Text(verbatim: details)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
        } actions: {
            if let retry {
                SecondaryButton("Try again", systemImage: "arrow.clockwise", action: retry)
            }
        }
        .accessibilityIdentifier("errorState")
    }
}

#Preview("Error state") {
    ErrorState(CocoaError(.fileReadCorruptFile)) {}
}
