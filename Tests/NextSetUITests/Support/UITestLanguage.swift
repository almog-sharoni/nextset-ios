import Foundation

/// A language the UI tests run the app in.
struct UITestLanguage: Sendable {
    /// Language code passed with `-AppleLanguages`, also used in screenshot names (`en`, `he`).
    let code: String
    /// Locale identifier passed with `-AppleLocale`.
    let locale: String
    /// Whether the layout must be right-to-left.
    let isRightToLeft: Bool
    /// Expected tab titles, keyed by the tab's accessibility identifier, in display order.
    let tabTitles: [(identifier: String, title: String)]

    static let english = UITestLanguage(
        code: "en",
        locale: "en_US",
        isRightToLeft: false,
        tabTitles: [
            ("tab.today", "Today"),
            ("tab.history", "History"),
            ("tab.progress", "Progress"),
            ("tab.body", "Body"),
            ("tab.more", "More"),
        ]
    )

    static let hebrew = UITestLanguage(
        code: "he",
        locale: "he_IL",
        isRightToLeft: true,
        tabTitles: [
            ("tab.today", "היום"),
            ("tab.history", "היסטוריה"),
            ("tab.progress", "התקדמות"),
            ("tab.body", "גוף"),
            ("tab.more", "עוד"),
        ]
    )

    /// Launch arguments that put the app into UI-testing mode in this language.
    var launchArguments: [String] {
        ["-uiTesting", "-AppleLanguages", "(\(code))", "-AppleLocale", locale]
    }
}
