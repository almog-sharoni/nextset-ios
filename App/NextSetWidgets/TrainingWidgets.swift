import LiftCore
import LiftData
import SwiftUI
import WidgetKit

/// "Today" and "Week". Both read the snapshot the app writes into the App Group and never open the database.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        let words = WidgetWords(language: WidgetProvider.chosenLanguage)
        return StaticConfiguration(kind: WidgetKinds.today, provider: WidgetProvider()) { entry in
            TrainingWidgetView(subject: .today, entry: entry)
        }
        .configurationDisplayName(Text(verbatim: String(localized: "Today's workout", bundle: words.bundle, comment: "Widget gallery: name of the Today widget")))
        .description(Text(verbatim: String(localized: "What is next, and a button to start.", bundle: words.bundle, comment: "Widget gallery: description of the Today widget")))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        let words = WidgetWords(language: WidgetProvider.chosenLanguage)
        return StaticConfiguration(kind: WidgetKinds.week, provider: WidgetProvider()) { entry in
            TrainingWidgetView(subject: .week, entry: entry)
        }
        .configurationDisplayName(Text(verbatim: String(localized: "Your week", bundle: words.bundle, comment: "Widget gallery: name of the Week widget")))
        .description(Text(verbatim: String(localized: "A plate on the bar for every workout.", bundle: words.bundle, comment: "Widget gallery: description of the Week widget")))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct WidgetEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

/// Now and the next midnights, so that the day turns without the app.
struct WidgetProvider: TimelineProvider {
    static var chosenLanguage: String? {
        SharedSettings(defaults: AppGroup.userDefaults).languageCode
    }

    private static func read() -> WidgetContent {
        WidgetSnapshotFile.shared?.read() ?? .missing
    }

    func placeholder(in context: Context) -> WidgetEntry {
        WidgetEntry(date: .now, content: .snapshot(WidgetSample.snapshot(at: .now, language: Self.chosenLanguage)))
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        var content = Self.read()
        // In the widget gallery, before the app was ever opened, an example shows what the widget is for.
        if context.isPreview, content == .missing {
            content = .snapshot(WidgetSample.snapshot(at: .now, language: Self.chosenLanguage))
        }
        completion(WidgetEntry(date: .now, content: content))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        let content = Self.read()
        let now = Date()
        let dates = WidgetDay.timelineDates(from: now, calendar: .current)
        let entries = dates.map { WidgetEntry(date: $0, content: content) }
        // The app asks for a reload after each change. Before the first unlock: try again in a while.
        let reload = content == .unreadable ? now.addingTimeInterval(900) : dates.dropFirst().first ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }
}

struct TrainingWidgetView: View {
    let subject: WidgetSubject
    let entry: WidgetEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let shape: WidgetShape = switch family {
        case .systemMedium: .medium
        case .accessoryCircular: .circular
        case .accessoryRectangular: .rectangular
        case .accessoryInline: .inline
        default: .small
        }
        let isHome = shape == .small || shape == .medium
        let page = WidgetPage(
            content: entry.content, date: entry.date, calendar: .current,
            pictureFolder: WidgetSnapshotFile.shared?.pictureFolder, language: WidgetProvider.chosenLanguage,
            isTinted: isHome && renderingMode != .fullColor
        )
        WidgetRootView(subject: subject, shape: shape, page: page)
            .widgetURL(subject == .today ? page.link : WidgetLinks.today)
            .containerBackground(for: .widget) {
                if isHome { Neutrals.surface.color }
            }
    }
}
