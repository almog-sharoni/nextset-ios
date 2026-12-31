import LiftData
import SwiftUI

/// The choice of the app's language: Automatic (as the iPhone), English, עברית. A row for a `Form`; the choice is
/// saved and shown at once. Settings has it; any screen with the `SharedSettings` in its environment can.
///
/// While the app is shown in another language than it started in, what the system draws itself (the file picker,
/// the share sheet) keeps the old one until the next start; a sentence under the choice says so.
struct LanguagePicker: View {
    /// The identifier of the row for the UI tests.
    var identifier = "settings.language"

    @Environment(SharedSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Picker(selection: Binding(
                get: { AppLanguageChoice(code: settings.languageCode) },
                set: { choice in
                    AppLanguage.choose(choice, settings: settings)
                    AppLanguageSystemParts.apply()
                }
            )) {
                ForEach(AppLanguageChoice.allCases) { choice in
                    name(of: choice).tag(choice)
                }
            } label: {
                Text("Language", comment: "Settings: the app's language")
            }
            .tint(Theme.sub)
            .accessibilityIdentifier(identifier)

            if settings.languageCode != nil, AppLanguage.override != nil {
                Text(
                    "Some iPhone screens change at the next start.",
                    comment: "Settings: below the language, while the system's own screens are still in the old one"
                )
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .accessibilityIdentifier("\(identifier).nextStart")
            }
        }
    }

    /// Each language is named in itself.
    private func name(of choice: AppLanguageChoice) -> Text {
        switch choice {
        case .automatic: Text("Automatic (as the iPhone)", comment: "Settings: the language of the iPhone")
        case .english: Text(verbatim: "English")
        case .hebrew: Text(verbatim: "עברית")
        }
    }
}

#Preview("Language") {
    Form {
        LanguagePicker()
    }
    .shellPreviewEnvironment()
}
