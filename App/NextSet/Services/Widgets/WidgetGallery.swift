#if DEBUG
import LiftCore
import MotionKit
import SwiftUI

/// The widgets drawn inside the app, for pictures: `-uiTestingWidgets <page>`. The system cannot be asked to put a
/// widget on the Home Screen of a test, so the same views stand here in frames of the widgets' sizes. A page name that
/// ends in "-tinted" shows what is left of them on a tinted Home Screen (how opaque each part is). Debug builds only.
struct WidgetGallery: View {
    let page: String

    @Environment(AppServices.self) private var services
    @Environment(\.colorScheme) private var colorScheme
    @State private var tiles: [Tile] = []
    @State private var failure: String?

    private struct Tile: Identifiable {
        let id: Int
        let title: String
        let subject: WidgetSubject
        let shape: WidgetShape
        let page: WidgetPage
        var size: CGSize
        var isRedacted = false
    }

    private var name: String { page.replacingOccurrences(of: "-tinted", with: "") }
    private var isTinted: Bool { page.hasSuffix("-tinted") }

    var body: some View {
        ScrollView {
            if let failure {
                Text(verbatim: failure)
            }
            GalleryFlow {
                ForEach(tiles) { tile in
                    VStack(spacing: 3) {
                        frame(tile)
                        Text(verbatim: tile.title)
                            .font(.system(size: 11))
                            .foregroundStyle(isOnWallpaper ? Color.white : Theme.sub)
                            .dynamicTypeSize(.large)
                    }
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("widgetGallery")
        }
        .background {
            if isOnWallpaper {
                LinearGradient(colors: [Color(white: 0.4), Color(white: 0.18)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            } else {
                Color(white: colorScheme == .dark ? 0.04 : 0.84).ignoresSafeArea()
            }
        }
        .environment(\.layoutDirection, AppLanguage.isRightToLeft(AppLanguage.code) ? .rightToLeft : .leftToRight)
        .task {
            do {
                tiles = try makeTiles()
            } catch {
                failure = String(describing: error)
            }
        }
    }

    private var isOnWallpaper: Bool { isTinted || name == "lock" }

    @ViewBuilder
    private func frame(_ tile: Tile) -> some View {
        let widget = WidgetRootView(subject: tile.subject, shape: tile.shape, page: tile.page)
            .frame(width: tile.size.width, height: tile.size.height)
        switch tile.shape {
        case .small, .medium:
            let corner = RoundedRectangle(cornerRadius: 22, style: .continuous)
            if isTinted {
                // The system keeps how opaque every part is and paints it in one colour.
                Color.white
                    .mask { widget.environment(\.widgetSimulatesTint, true).environment(\.colorScheme, .dark) }
                    .frame(width: tile.size.width, height: tile.size.height)
                    .background(Color.black.opacity(0.35))
                    .clipShape(corner)
            } else {
                widget
                    .background(Neutrals.surface.color)
                    .clipShape(corner)
            }
        case .circular, .rectangular, .inline:
            widget
                .redacted(reason: tile.isRedacted ? .privacy : [])
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .clipShape(RoundedRectangle(cornerRadius: tile.shape == .circular ? 36 : 4))
        }
    }

    // MARK: Made-up states

    /// Sunday, 15 March 2026, 9:41.
    private var now: Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 9, minute: 41)) ?? Date()
    }

    private var pictures: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("WidgetGallery", isDirectory: true)
    }

    private func picture(_ movement: String, _ colorHex: String) -> String? {
        var jobs: [WidgetSnapshotWriter.PictureJob] = []
        let name = Movement.withID(movement).flatMap {
            WidgetSnapshotWriter.plan(ExerciseVisual($0), colorHex: colorHex, into: pictures, jobs: &jobs)
        }
        WidgetSnapshotWriter.render(jobs)
        return name
    }

    private static let colors = ["#C8202F", "#1550C0", "#F4B400", "#0B7A3E", "#C8202F", "#1550C0"]

    /// A plan of `count` workouts from today on, of which the first `done` are finished; `firstDay` is the weekday of
    /// the first one relative to today.
    private func sample(
        count: Int = 4, done: Int = 0, firstDay: Int = 0, open: Bool = false, finishedToday: Bool = false,
        firstName: String = "Upper A"
    ) -> WidgetSnapshot {
        let names = [firstName, "Lower A", "Upper B", "Lower B", "Arms", "Full body"]
        let movements = [
            "chest-press-machine", "leg-press", "shoulder-press-machine", "goblet-squat", "incline-db-press",
            "leg-press",
        ]
        let today = DayKey(now, calendar: .current).weekday
        // Weeks start today, so that the finished ones stay in this week.
        let days = (0..<count).map { index in
            WidgetSnapshot.Day(
                id: UUID(uuidString: "6A000000-0000-0000-0000-00000000000\(index)")!, name: names[index],
                colorHex: Self.colors[index], weekday: (today - 1 + firstDay + index) % 7 + 1, sortOrder: index,
                exercises: 7, sets: 17, minutes: index == 2 ? 45 : 50,
                picture: picture(movements[index], Self.colors[index])
            )
        }
        var finished = (0..<done).map { index in
            WidgetSnapshot.Finished(
                planDayID: days[index].id, name: names[index], colorHex: Self.colors[index], startedAt: now,
                sets: 17, minutes: 48
            )
        }
        if finishedToday, finished.isEmpty {
            finished = [WidgetSnapshot.Finished(
                planDayID: days[0].id, name: names[0], colorHex: Self.colors[0], startedAt: now, sets: 17, minutes: 48
            )]
        }
        return WidgetSnapshot(
            language: AppLanguage.code, firstWeekday: today, days: days, finished: finished,
            open: open ? WidgetSnapshot.Open(
                planDayID: days[0].id, name: names[0], colorHex: Self.colors[0], startedAt: now, setsDone: 5,
                setsAll: 17, picture: picture("neutral-grip-lat-pulldown", Self.colors[0])
            ) : nil,
            idlePicture: picture("goblet-squat", "")
        )
    }

    private var noPlan: WidgetSnapshot {
        WidgetSnapshot(
            language: AppLanguage.code, firstWeekday: 1, days: [], finished: [], open: nil,
            idlePicture: picture("goblet-squat", "")
        )
    }

    private var todayStates: [(String, WidgetContent)] {
        [
            ("training day", .snapshot(sample())),
            ("workout open", .snapshot(sample(open: true))),
            ("rest day", .snapshot(sample(firstDay: 1))),
            ("done today", .snapshot(sample(done: 1, finishedToday: true))),
            ("week done", .snapshot(sample(done: 4))),
            ("no plan", .snapshot(noPlan)),
            ("before unlock", .unreadable),
            ("never opened", .missing),
        ]
    }

    private var weekStates: [(String, WidgetContent)] {
        [
            ("start of the week", .snapshot(sample())),
            ("two done", .snapshot(sample(done: 2))),
            ("all done", .snapshot(sample(done: 4))),
            ("six workouts", .snapshot(sample(count: 6, done: 3))),
            ("two workouts", .snapshot(sample(count: 2, done: 1))),
            ("no plan", .snapshot(noPlan)),
        ]
    }

    private func makeTiles() throws -> [Tile] {
        let small = CGSize(width: 158, height: 158), medium = CGSize(width: 338, height: 158)
        var result: [Tile] = []
        func add(
            _ title: String, _ subject: WidgetSubject, _ shape: WidgetShape, _ content: WidgetContent, _ size: CGSize,
            folder: URL? = nil, redacted: Bool = false
        ) {
            let page = WidgetPage(
                content: content, date: now, calendar: .current, pictureFolder: folder ?? pictures,
                language: AppLanguage.code, isTinted: isTinted
            )
            result.append(Tile(
                id: result.count, title: title, subject: subject, shape: shape, page: page, size: size,
                isRedacted: redacted
            ))
        }
        switch name {
        case "small":
            for (title, content) in todayStates { add(title, .today, .small, content, small) }
        case "medium":
            for (title, content) in todayStates.prefix(4) { add(title, .today, .medium, content, medium) }
        case "medium2":
            for (title, content) in todayStates.suffix(4) { add(title, .today, .medium, content, medium) }
        case "week":
            for (title, content) in weekStates { add(title, .week, .small, content, small) }
        case "weekMedium":
            for (title, content) in weekStates.dropFirst().prefix(4) { add(title, .week, .medium, content, medium) }
        case "lock":
            let rectangle = CGSize(width: 172, height: 72), circle = CGSize(width: 72, height: 72)
            for (title, content) in todayStates.prefix(7) { add(title, .today, .rectangular, content, rectangle) }
            add("private", .today, .rectangular, todayStates[0].1, rectangle, redacted: true)
            add("week", .week, .rectangular, .snapshot(sample(done: 2)), rectangle)
            add("week, six", .week, .rectangular, .snapshot(sample(count: 6, done: 3)), rectangle)
            for (title, content) in todayStates.prefix(4) { add(title, .today, .circular, content, circle) }
            add("week", .week, .circular, .snapshot(sample(done: 2)), circle)
            add("six", .week, .circular, .snapshot(sample(count: 6, done: 3)), circle)
            add("no plan", .week, .circular, .snapshot(noPlan), circle)
            add("private", .week, .circular, .snapshot(sample(done: 2)), circle, redacted: true)
            for (title, content) in todayStates.prefix(3) {
                add(title, .today, .inline, content, CGSize(width: 230, height: 22))
            }
        case "tight":
            let smallest = CGSize(width: 148, height: 148), narrow = CGSize(width: 321, height: 148)
            let long = sample(firstName: "Upper body push and pull day")
            add("long name", .today, .small, .snapshot(long), smallest)
            add("done, smallest", .today, .small, todayStates[3].1, smallest)
            add("open, smallest", .today, .small, todayStates[1].1, smallest)
            add("week, smallest", .week, .small, .snapshot(sample(count: 6, done: 3)), smallest)
            add("long name", .today, .medium, .snapshot(long), narrow)
            add("rest, narrow", .today, .medium, todayStates[2].1, narrow)
            add("week, narrow", .week, .medium, .snapshot(sample(count: 6, done: 3)), narrow)
        default:
            // "live": the store of this launch, written and read the way the app and the extension do it.
            let file = WidgetSnapshotFile(
                folder: FileManager.default.temporaryDirectory
                    .appendingPathComponent("WidgetGalleryLive", isDirectory: true)
            )
            var jobs: [WidgetSnapshotWriter.PictureJob] = []
            let snapshot = try WidgetSnapshotWriter.snapshot(services, pictureFolder: file.pictureFolder, jobs: &jobs)
            WidgetSnapshotWriter.render(jobs)
            try file.write(snapshot)
            let content = file.read()
            let at = services.now()
            for (subject, shape, size) in [
                (WidgetSubject.today, WidgetShape.small, small), (.week, .small, small), (.today, .medium, medium),
                (.week, .medium, medium),
            ] {
                result.append(Tile(
                    id: result.count, title: subject.rawValue, subject: subject, shape: shape,
                    page: WidgetPage(
                        content: content, date: at, calendar: .current, pictureFolder: file.pictureFolder,
                        language: AppLanguage.code, isTinted: isTinted
                    ),
                    size: size
                ))
            }
        }
        return result
    }
}

/// Rows of tiles, as many in a row as fit.
private struct GalleryFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.width ?? 402
        let rows = rows(width, subviews)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [Row] {
        var result = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = result[result.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if result[result.count - 1].width + needed > width, !result[result.count - 1].indices.isEmpty {
                result.append(Row())
            }
            let last = result.count - 1
            result[last].width += result[last].indices.isEmpty ? size.width : size.width + spacing
            result[last].height = max(result[last].height, size.height)
            result[last].indices.append(index)
        }
        return result
    }
}
#endif
