import SwiftUI

/// What a screen shows when it has nothing to list: an icon, a title, one or two sentences and, when
/// there is something to do about it, one action (docs/DESIGN.md section 2).
///
/// Built on the system's `ContentUnavailableView`, so it follows Dynamic Type and the layout direction.
///
/// ```swift
/// EmptyState(systemImage: "list.bullet.clipboard", title: "No plan yet",
///            message: "Create a plan to see your workouts here.",
///            actionTitle: "Create a plan") { createPlan() }
/// ```
struct EmptyState: View {
    private let systemImage: String
    private let title: Text
    private let message: Text?
    private let actionTitle: LocalizedStringResource?
    private let action: (() -> Void)?

    /// Creates an empty state.
    /// - Parameters:
    ///   - systemImage: The SF Symbol above the title.
    ///   - title: A short title; the English text is the String Catalog key.
    ///   - message: One or two sentences that say why the screen is empty or what will appear here.
    ///   - actionTitle: The title of the action button; `nil` for no button.
    ///   - action: What the button does; the button is shown only when both title and action are given.
    init(
        systemImage: String,
        title: LocalizedStringResource,
        message: LocalizedStringResource? = nil,
        actionTitle: LocalizedStringResource? = nil,
        action: (() -> Void)? = nil
    ) {
        self.systemImage = systemImage
        self.title = Text(title)
        self.message = message.map { Text($0) }
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                title
            } icon: {
                Image(systemName: systemImage)
            }
        } description: {
            if let message {
                message
            }
        } actions: {
            if let actionTitle, let action {
                PrimaryButton(actionTitle, action: action)
            }
        }
    }
}

#Preview("Empty state") {
    EmptyState(
        systemImage: "list.bullet.clipboard",
        title: "No plan yet",
        message: "Create a plan to see your workouts here.",
        actionTitle: "Create a plan"
    ) {}
}
