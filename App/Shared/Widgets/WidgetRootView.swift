import LiftCore
import SwiftUI

/// Which of the two widgets.
enum WidgetSubject: String, CaseIterable, Sendable {
    case today, week
}

/// One widget of a kind and size: what the extension puts into the widget and the app's gallery into a frame. It sets
/// the language, the direction and the largest text the layouts hold.
struct WidgetRootView: View {
    let subject: WidgetSubject
    let shape: WidgetShape
    let page: WidgetPage

    var body: some View {
        Group {
            switch (subject, shape) {
            case (.today, .small): one(TodayHomeView(page: page, isMedium: false), page.spokenToday)
            case (.today, .medium): button(TodayHomeView(page: page, isMedium: true), page.spokenToday)
            case (.week, .small): one(WeekHomeView(page: page, isMedium: false), page.spokenWeek)
            case (.week, .medium): one(WeekHomeView(page: page, isMedium: true), page.spokenWeek)
            case (.today, .circular): TodayCircularView(page: page)
            case (.today, .rectangular): TodayRectangularView(page: page)
            case (.today, .inline), (.week, .inline): TodayInlineView(page: page)
            case (.week, .circular): WeekCircularView(page: page)
            case (.week, .rectangular): WeekRectangularView(page: page)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .environment(\.locale, page.words.locale)
        .environment(\.layoutDirection, page.words.direction)
    }

    /// One element for VoiceOver.
    private func one(_ view: some View, _ spoken: String) -> some View {
        view
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
    }

    /// The medium Today widget: one element, then its button.
    private func button(_ view: some View, _ spoken: String) -> some View {
        view
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: spoken))
    }
}
