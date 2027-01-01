import LiftCore
import SwiftUI
import WidgetKit

/// The Lock Screen kinds. Names and numbers of the training are marked private: the system covers them on a locked
/// iPhone when the person asked for that.
struct TodayRectangularView: View {
    let page: WidgetPage

    private var words: WidgetWords { page.words }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch page.day?.state {
            case .due(let due)?:
                head(words.name(due.name), symbol: true)
                line(words.exercises(due.exercises))
                if let minutes = due.minutes { line(words.aboutMinutes(minutes)) }
            case .open(let open)?:
                head(words.name(open.name), symbol: true)
                line(words.setsOf(open.setsDone, open.setsAll))
                line(words.carryOn)
            case .rest(let next)?:
                head(words.restDay)
                if let next { line(words.next(next)) }
            case .done(let finished, let next)?:
                head(words.doneForToday)
                if let finished { line(words.sets(finished.sets)) }
                if let next { line(words.next(next)) }
            case .weekDone(let next)?:
                head(words.weekDone)
                if let next { line(words.next(next)) }
            case .noPlan?:
                head(words.noPlan)
                line(words.chooseOne)
            case nil:
                head("–")
                line(page.content == .unreadable ? words.unlock : words.openApp)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func head(_ text: String, symbol: Bool = false) -> some View {
        HStack(spacing: 4) {
            if symbol { Image(systemName: "smallcircle.filled.circle").accessibilityHidden(true) }
            Text(verbatim: text).privacySensitive()
        }
        .font(.system(.headline, design: .rounded))
        .lineLimit(1)
        .widgetAccentable()
    }

    private func line(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(.subheadline, design: .rounded, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .opacity(0.82)
            .privacySensitive()
    }
}

/// The line above the clock. The system sets its font and colour and keeps one symbol and one text.
struct TodayInlineView: View {
    let page: WidgetPage

    var body: some View {
        Label {
            Text(verbatim: text).privacySensitive()
        } icon: {
            Image(systemName: "smallcircle.filled.circle")
        }
    }

    private var text: String {
        let words = page.words
        switch page.day?.state {
        case .due(let due)?: return words.nameToday(due.name)
        case .open(let open)?:
            return open.setsDone < open.setsAll
                ? words.setNumber(open.setsDone + 1, open.setsAll) : words.setsOf(open.setsDone, open.setsAll)
        case .rest(let next)?: return next.map(words.next) ?? words.restDay
        case .done?: return words.doneForToday
        case .weekDone?: return words.weekDone
        case .noPlan?: return words.noPlan
        case nil: return page.content == .unreadable ? words.unlock : words.openApp
        }
    }
}

/// Today as a circle: the sets of an open workout as a ring, otherwise a sign for the day.
struct TodayCircularView: View {
    let page: WidgetPage

    @Environment(\.redactionReasons) private var redaction

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            switch page.day?.state {
            case .open(let open)?:
                // Hidden private data: the empty track, or the ring would tell how many sets are done.
                ring(redaction.contains(.privacy) || open.setsAll == 0 ? 0 : Double(open.setsDone) / Double(open.setsAll))
                numbers("\(open.setsDone)/\(open.setsAll)")
            case .due(let due)?:
                VStack(spacing: -1) {
                    Image(systemName: "smallcircle.filled.circle").font(.system(size: 22, weight: .semibold))
                    if let minutes = due.minutes { numbers("\(minutes)′", size: 13) }
                }
                .widgetAccentable()
            case .done?, .weekDone?:
                ring(1)
                Image(systemName: "checkmark").font(.system(size: 24, weight: .bold))
            case .rest?:
                Image(systemName: "moon.zzz.fill").font(.system(size: 24))
            case .noPlan?:
                Image(systemName: "plus").font(.system(size: 24, weight: .semibold))
            case nil:
                numbers("–", size: 22)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: redaction.contains(.privacy) ? page.words.todaysWorkout : page.spokenToday))
    }

    private func ring(_ part: Double) -> some View {
        ZStack {
            Circle().inset(by: 5).stroke(Color.primary.opacity(0.32), lineWidth: 6)
            Circle().inset(by: 5).trim(from: 0, to: part)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
    }

    private func numbers(_ text: String, size: CGFloat = 17) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .environment(\.layoutDirection, .leftToRight)
            .privacySensitive()
    }
}

/// The week as a circle: one segment per workout; more than nine: one ring.
struct WeekCircularView: View {
    let page: WidgetPage

    @Environment(\.redactionReasons) private var redaction

    var body: some View {
        let week = page.day?.week ?? []
        // Hidden private data: no segment is filled.
        let done = redaction.contains(.privacy) ? 0 : page.day?.doneCount ?? 0
        ZStack {
            AccessoryWidgetBackground()
            if week.isEmpty {
                Text(verbatim: "–").font(.system(size: 22, weight: .semibold, design: .rounded))
            } else {
                if week.count <= 9 {
                    let gap = week.count > 1 ? 0.035 : 0
                    ForEach(Array(week.indices), id: \.self) { index in
                        segment(
                            from: Double(index) / Double(week.count) + gap / 2,
                            to: Double(index + 1) / Double(week.count) - gap / 2,
                            isDone: index < done
                        )
                    }
                } else {
                    segment(from: 0, to: 1, isDone: false)
                    segment(from: 0, to: Double(done) / Double(week.count), isDone: true)
                }
                Text(verbatim: "\(done)/\(week.count)")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .environment(\.layoutDirection, .leftToRight)
                    .privacySensitive()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: redaction.contains(.privacy) ? page.words.yourWeek : page.spokenWeek))
    }

    private func segment(from: Double, to: Double, isDone: Bool) -> some View {
        Circle().inset(by: 5)
            .trim(from: from, to: to)
            .stroke(Color.primary.opacity(isDone ? 1 : 0.32), lineWidth: 6)
            .rotationEffect(.degrees(-90))
    }
}

/// The count and a row of plates.
struct WeekRectangularView: View {
    let page: WidgetPage

    @Environment(\.redactionReasons) private var redaction

    var body: some View {
        let week = page.day?.week ?? []
        VStack(alignment: .leading, spacing: 4) {
            if week.isEmpty {
                Text(verbatim: page.day == nil ? "–" : page.words.noPlan)
                    .font(.system(.headline, design: .rounded))
                Text(verbatim: page.day != nil
                    ? page.words.chooseOne : page.content == .unreadable ? page.words.unlock : page.words.openApp)
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .opacity(0.82)
            } else {
                Text(verbatim: page.words.countThisWeek(page.day?.doneCount ?? 0, week.count))
                    .font(.system(.headline, design: .rounded))
                    .widgetAccentable()
                    .privacySensitive()
                HStack(spacing: 5) {
                    ForEach(week.prefix(7)) { item in
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "smallcircle.filled.circle")
                            .font(.system(size: week.count > 5 ? 15 : 22, weight: .semibold))
                            .opacity(item.isDone || item.isToday || item.isOpen ? 1 : 0.6)
                    }
                }
                .privacySensitive()
                .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: redaction.contains(.privacy) ? page.words.yourWeek : page.spokenWeek))
    }
}
