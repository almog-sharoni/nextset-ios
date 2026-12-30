import XCTest

/// The colour scheme a UI test forces (`-uiTestingAppearance`).
enum UITestAppearance: String, Sendable {
    case light
    case dark
}

/// How a UI test launches the app: language, appearance, text size and what the store holds.
///
/// Every launch is in UI-testing mode (`-uiTesting`): the app uses a temporary store and its own settings,
/// never the data of a real install, and starts from scratch unless `keepsData` is set.
///
/// ```swift
/// let app = launchApp(UITestLaunch(language: .hebrew, appearance: .dark))
/// let onboarding = launchApp(UITestLaunch(data: .onboarding))
/// ```
struct UITestLaunch: Sendable {
    /// What the app's store holds at launch.
    enum Data: Sendable {
        /// The exercise library and the example plan; the onboarding is done. The default.
        case examplePlan
        /// Nothing: the onboarding is shown (`-uiTestingOnboarding`).
        case onboarding
        /// The example plan and an open workout of its first day (`-uiTestingOpenWorkout`).
        case openWorkout
        /// The example plan and the synthetic history of `TestFixtures` (`-uiTestingSeedHistory`):
        /// 24 finished workouts over the last six weeks, cardio, body weights, a waist value, a goal.
        case history
        /// The store cannot be opened: the error screen is shown (`-uiTestingStoreFailure`).
        case storeFailure
    }

    /// Text sizes a test can ask for (`-UIPreferredContentSizeCategoryName`).
    enum TextSize: String, Sendable {
        /// The largest accessibility size (AX5).
        case accessibilityXXXL = "UICTContentSizeCategoryAccessibilityXXXL"
        /// The largest non-accessibility size.
        case extraExtraExtraLarge = "UICTContentSizeCategoryXXXL"
        /// The smallest size.
        case extraSmall = "UICTContentSizeCategoryXS"
    }

    /// Language and locale of the app.
    var language: UITestLanguage = .english
    /// Forced colour scheme; `nil` follows the simulator (light).
    var appearance: UITestAppearance?
    /// Forced Dynamic Type size; `nil` is the default size.
    var textSize: TextSize?
    /// What the store holds.
    var data: Data = .examplePlan
    /// Keeps the store and the settings of the previous launch (`-uiTestingKeepData`): for relaunch tests.
    var keepsData = false
    /// Shows the design-system gallery row in the More tab (`-uiTestingGallery`).
    var showsGallery = false
    /// Freezes the clock of the app at this instant (`-uiTestingNow`): an ISO 8601 instant such as
    /// `2026-03-15T09:30:00Z`, or a date alone (`2026-03-15`, 12:00 on that day). Pass it for
    /// screenshots that show dates, so they are the same on every run. Time does not pass in the app
    /// then: a test that waits for a countdown must not set it. `nil` uses the real clock.
    var now: String?
    /// More launch arguments, appended last.
    var extraArguments: [String] = []

    /// The launch arguments of this launch.
    var arguments: [String] {
        var result = language.launchArguments
        switch data {
        case .examplePlan: break
        case .onboarding: result.append("-uiTestingOnboarding")
        case .openWorkout: result.append("-uiTestingOpenWorkout")
        case .history: result.append("-uiTestingSeedHistory")
        case .storeFailure: result.append("-uiTestingStoreFailure")
        }
        if keepsData {
            result.append("-uiTestingKeepData")
        }
        if showsGallery {
            result.append("-uiTestingGallery")
        }
        if let appearance {
            result += ["-uiTestingAppearance", appearance.rawValue]
        }
        if let now {
            result += ["-uiTestingNow", now]
        }
        if let textSize {
            result += ["-UIPreferredContentSizeCategoryName", textSize.rawValue]
        }
        return result + extraArguments
    }

    /// A short, file-name-safe description for screenshot names: `he-dark`, `en-light-ax`.
    var tag: String {
        var parts = [language.code, (appearance ?? .light).rawValue]
        if textSize == .accessibilityXXXL {
            parts.append("ax")
        }
        return parts.joined(separator: "-")
    }
}
