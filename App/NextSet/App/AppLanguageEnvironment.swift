import LiftData
import SwiftUI
import UIKit

extension View {
    /// Shows the views in the language of the app (``AppLanguage``), also while it differs from the language the
    /// process started in. Attached once, around the screens.
    ///
    /// A change builds the screens anew, so that no text of the old language stays. What the screens stand on
    /// survives: the tab and what is pushed (``AppRouter``), the open workout (``ActiveWorkoutCoordinator``), the
    /// running rest (``AppServices``).
    func appLanguageEnvironment(_ settings: SharedSettings) -> some View {
        modifier(AppLanguageEnvironment(settings: settings))
    }
}

private struct AppLanguageEnvironment: ViewModifier {
    let settings: SharedSettings

    func body(content: Content) -> some View {
        // Read here: this is what draws the screens again after a choice.
        let chosen = settings.languageCode
        let override = AppLanguage.override
        content
            .id(AppLanguage.code)
            .transformEnvironment(\.locale) { locale in
                if override != nil { locale = AppLanguage.locale }
            }
            .transformEnvironment(\.layoutDirection) { direction in
                if let override { direction = AppLanguage.isRightToLeft(override) ? .rightToLeft : .leftToRight }
            }
            .onChange(of: chosen, initial: true) {
                Self.applyToSystemParts(AppLanguage.override)
            }
    }

    /// What UIKit draws (navigation bars, the back swipe, sheets) and what VoiceOver speaks with.
    private static func applyToSystemParts(_ override: String?) {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            if let override {
                scene.traitOverrides.layoutDirection = AppLanguage.isRightToLeft(override) ? .rightToLeft : .leftToRight
            } else {
                scene.traitOverrides.remove(UITraitLayoutDirection.self)
            }
            for window in scene.windows {
                window.accessibilityLanguage = override
            }
        }
    }
}
