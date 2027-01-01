import SwiftUI
import WidgetKit

/// Entry point of the widget extension. Every widget and Live Activity of the app is listed here.
@main
struct NextSetWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WeekWidget()
        RestTimerLiveActivity()
    }
}
