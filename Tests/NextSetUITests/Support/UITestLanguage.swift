import Foundation

/// A language the UI tests run the app in.
struct UITestLanguage: Sendable {
    /// Language code passed with `-AppleLanguages`, also used in screenshot names (`en`, `he`).
    let code: String
    /// Locale identifier passed with `-AppleLocale`.
    let locale: String
    /// Whether the layout must be right-to-left.
    let isRightToLeft: Bool
    /// Expected tab titles, in the order of `UITestTab.allCases`.
    let tabTitles: [String]

    static let english = UITestLanguage(
        code: "en",
        locale: "en_US",
        isRightToLeft: false,
        tabTitles: ["Today", "History", "Progress", "Body", "More"]
    )

    static let hebrew = UITestLanguage(
        code: "he",
        locale: "he_IL",
        isRightToLeft: true,
        tabTitles: ["היום", "היסטוריה", "התקדמות", "גוף", "עוד"]
    )

    /// Expected title of a tab in this language.
    func title(of tab: UITestTab) -> String {
        tabTitles[tab.rawValue]
    }

    /// Launch arguments that put the app into UI-testing mode in this language.
    var launchArguments: [String] {
        ["-uiTesting", "-AppleLanguages", "(\(code))", "-AppleLocale", locale]
    }
}
