import SwiftUI
import WidgetKit

/// Timeline entry of ``PlaceholderWidget``: it carries nothing but the mandatory date.
struct PlaceholderEntry: TimelineEntry {
    let date: Date
}

/// Supplies one static entry; the placeholder widget never refreshes.
struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaceholderEntry {
        PlaceholderEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (PlaceholderEntry) -> Void) {
        completion(PlaceholderEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<PlaceholderEntry>) -> Void) {
        completion(Timeline(entries: [PlaceholderEntry(date: .now)], policy: .never))
    }
}

/// A trivial static widget that shows the app name. It exists so that the extension compiles, embeds
/// and installs; the Release 2 widgets (today's workout, week progress, body weight) replace it.
struct PlaceholderWidget: Widget {
    /// Stable identifier of the widget kind.
    static let kind = "NextSetPlaceholderWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: PlaceholderProvider()) { _ in
            PlaceholderWidgetView()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName(Text("NextSet", comment: "Widget gallery: name of the widget"))
        .description(Text("Opens your training log.", comment: "Widget gallery: what the widget does"))
        .supportedFamilies([.systemSmall])
    }
}

/// Content of ``PlaceholderWidget``.
struct PlaceholderWidgetView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "dumbbell")
                .font(.title)
                .accessibilityHidden(true)
            Text("NextSet", comment: "App name inside the widget")
                .font(.headline)
        }
    }
}
