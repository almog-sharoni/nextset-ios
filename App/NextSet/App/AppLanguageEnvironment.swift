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
                AppLanguageSystemParts.apply()
            }
    }
}

/// What UIKit draws (navigation bars, the back swipe, sheets) and what VoiceOver speaks with, in the language the app
/// is shown in. Called right after a choice, before the screens are built anew.
@MainActor
enum AppLanguageSystemParts {
    static func apply() {
        let override = AppLanguage.override
        let isRightToLeft = override.map(AppLanguage.isRightToLeft)
        // The arrow of the back button does not follow the traits: without this it keeps pointing the way of the
        // language the app started in.
        let bars: UISemanticContentAttribute = isRightToLeft.map { $0 ? .forceRightToLeft : .forceLeftToRight }
            ?? .unspecified
        UINavigationBar.appearance().semanticContentAttribute = bars
        let arrow = isRightToLeft.flatMap { isRightToLeft in
            UIImage(
                systemName: isRightToLeft ? "chevron.right" : "chevron.left",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            )
        }
        UINavigationBar.appearance().backIndicatorImage = arrow
        UINavigationBar.appearance().backIndicatorTransitionMaskImage = arrow
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            if let isRightToLeft {
                scene.traitOverrides.layoutDirection = isRightToLeft ? .rightToLeft : .leftToRight
            } else {
                scene.traitOverrides.remove(UITraitLayoutDirection.self)
            }
            for window in scene.windows {
                window.accessibilityLanguage = override
                set(bars, arrow, ofNavigationBarsIn: window)
            }
        }
    }

    private static func set(
        _ attribute: UISemanticContentAttribute, _ arrow: UIImage?, ofNavigationBarsIn view: UIView
    ) {
        if let bar = view as? UINavigationBar {
            bar.semanticContentAttribute = attribute
            bar.backIndicatorImage = arrow
            bar.backIndicatorTransitionMaskImage = arrow
        }
        for subview in view.subviews {
            set(attribute, arrow, ofNavigationBarsIn: subview)
        }
    }
}
