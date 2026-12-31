import SwiftUI

/// What a screen shows when its data could not be read: a plain sentence, **Try again** and the technical reason, small.
/// An error is always shown, never swallowed (docs/CONTRIBUTING.md section 13).
///
/// ```swift
/// if let failure { ErrorState(failure) { reload() } }
/// ```
struct ErrorState: View {
    private let details: String
    private let isWholeScreen: Bool
    private let retry: (() -> Void)?

    /// - Parameters:
    ///   - isWholeScreen: Nothing else is on the screen: the text stands at its top, inside the margins.
    ///   - retry: Reads the data again; `nil` for no button.
    init(_ error: any Error, isWholeScreen: Bool = false, retry: (() -> Void)? = nil) {
        self.details = String(describing: error)
        self.isWholeScreen = isWholeScreen
        self.retry = retry
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Something went wrong", comment: "Title shown when data could not be read or saved")
                .typeStyle(.heading)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Your data was not changed.", comment: "Shown under the title when data could not be read")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
            if let retry {
                MainButton("Try again", action: retry)
                    .padding(.vertical, Theme.Spacing.m)
            }
            Text(verbatim: details)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Theme.Spacing.l)
        .padding(.horizontal, isWholeScreen ? Theme.Spacing.margin : 0)
        .frame(maxHeight: isWholeScreen ? .infinity : nil, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("errorState")
    }
}

#Preview("Error state") {
    ErrorState(CocoaError(.fileReadCorruptFile)) {}
        .padding(Theme.Spacing.margin)
}
