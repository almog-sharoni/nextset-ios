import SwiftUI

/// The top of a sheet: title, one line below it, and the cross (docs/DESIGN.md 2.4, 4.1).
///
/// ```swift
/// SheetHeader("Machine taken?", second: "Same muscles, last results") { dismiss() }
/// ```
///
/// Leave `onClose` out where nothing can be thrown away and **Done** closes the sheet.
struct SheetHeader: View {
    private let title: Text
    private let second: Text?
    private let onClose: (() -> Void)?

    init(_ title: LocalizedStringResource, second: LocalizedStringResource? = nil, onClose: (() -> Void)? = nil) {
        self.title = Text(title)
        self.second = second.map { Text($0) }
        self.onClose = onClose
    }

    init(verbatim title: String, second: String? = nil, onClose: (() -> Void)? = nil) {
        self.title = Text(verbatim: title)
        self.second = second.map { Text(verbatim: $0) }
        self.onClose = onClose
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 4) {
                title
                    .typeStyle(.sheetTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                second?
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .balanced()
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, onClose == nil ? 0 : 6)
            if let onClose {
                RoundButton("Close", systemImage: "xmark", action: onClose)
                    .accessibilityIdentifier("sheet.close")
            }
        }
        .padding(.top, 26)
    }
}

/// Nothing here yet: a sentence and one button, never an icon alone.
///
/// ```swift
/// EmptyHint("It starts with one workout", action: "Go to Today") { router.open(.tab(.today)) }
/// ```
struct EmptyHint: View {
    private let sentence: Text
    private let more: Text?
    private let actionTitle: LocalizedStringResource?
    private let action: () -> Void

    init(
        _ sentence: LocalizedStringResource, more: LocalizedStringResource? = nil, action actionTitle: LocalizedStringResource? = nil,
        perform action: @escaping () -> Void = {}
    ) {
        self.sentence = Text(sentence)
        self.more = more.map { Text($0) }
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sentence
                .typeStyle(.heading)
                .foregroundStyle(Theme.ink)
                .balanced()
            more?
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .balanced()
            if let actionTitle {
                MainButton(actionTitle, action: action)
                    .padding(.top, Theme.Spacing.m)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("emptyHint")
    }
}

extension View {
    /// Something could not be saved: a system alert that says what, that the rest is safe, and offers another try
    /// (docs/DESIGN.md 6.5). The numbers stay on the screen.
    ///
    /// ```swift
    /// .saveFailedAlert("Set \(number) was not saved", message: "Saving went wrong. Your other sets are safe.", isPresented: $failed) { log() }
    /// ```
    func saveFailedAlert(
        _ title: LocalizedStringResource, message: LocalizedStringResource, isPresented: Binding<Bool>, retry: @escaping () -> Void
    ) -> some View {
        alert(Text(title), isPresented: isPresented) {
            Button(action: retry) {
                Text("Try again", comment: "Button of an error message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: {
            Text(message)
        }
    }
}
