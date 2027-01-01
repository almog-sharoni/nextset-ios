import LiftCore
import SwiftUI
import WidgetKit

/// "Week" on the Home Screen: the count and the bar; medium adds up to six rows.
struct WeekHomeView: View {
    let page: WidgetPage
    let isMedium: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLarge: Bool { dynamicTypeSize >= .xxLarge }
    private var words: WidgetWords { page.words }
    private var week: [WidgetDay.WeekItem] { page.day?.week ?? [] }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear
                VStack(alignment: .leading, spacing: 1) {
                    if week.isEmpty {
                        line(page.day == nil ? "–" : words.noPlan, 21, .medium)
                        second(page.day != nil ? words.chooseOne : page.content == .unreadable ? words.unlock : words.openApp)
                    } else {
                        line(words.count(page.day?.doneCount ?? 0, week.count), 21, .medium)
                        second(words.thisWeek)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 15)
                .frame(width: isMedium ? 150 : geometry.size.width, alignment: .leading)
                if !week.isEmpty {
                    let height: CGFloat = isLarge ? 56 : 70
                    WidgetBarbell(items: week, height: height, isTinted: page.isTinted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.bottom, isLarge ? 12 : 18)
                    if isMedium {
                        rows(geometry.size)
                    }
                }
            }
        }
        .foregroundStyle(Color.primary)
    }

    /// With more than six workouts the list starts at the first one that is not done.
    private var shown: [WidgetDay.WeekItem] {
        guard week.count > 6 else { return week }
        let first = min(week.firstIndex { !$0.isDone } ?? week.count, week.count - 6)
        return Array(week[first..<first + 6])
    }

    private func rows(_ size: CGSize) -> some View {
        VStack(spacing: 0) {
            ForEach(shown) { item in
                HStack(spacing: 9) {
                    WidgetWeekPlate(item: item, size: shown.count <= 4 ? 21 : 18, isTinted: page.isTinted)
                    Text(verbatim: item.day.name)
                        .font(.system(size: 15, weight: item.isToday || item.isOpen ? .semibold : .medium, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if !isLarge {
                        Text(verbatim: words.note(item))
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(page.isTinted ? Color.primary.opacity(0.8) : Neutrals.sub.color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            // "Not done yet" is the longest: the name gives way first.
                            .layoutPriority(1)
                    }
                }
                .frame(height: shown.count <= 4 ? 32 : 22)
            }
        }
        // Rows of a fixed height: the text stops growing where it would be cut.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.trailing, 16)
        // The bar ends about 120 from the leading edge; the rows have the rest.
        .frame(width: size.width - 134, height: size.height)
        .frame(width: size.width, alignment: .trailing)
    }

    private func line(_ text: String, _ size: CGFloat, _ weight: Font.Weight) -> some View {
        Text(verbatim: text)
            .widgetText(size, weight)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
    }

    private func second(_ text: String) -> some View {
        Text(verbatim: text)
            .widgetText(13)
            .foregroundStyle(page.isTinted ? Color.primary.opacity(0.8) : Neutrals.sub.color)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }
}

/// What VoiceOver reads for a whole widget.
extension WidgetPage {
    var spokenToday: String {
        switch day?.state {
        case .due(let due)?:
            [words.nameToday(due.name), words.size(exercises: due.exercises, minutes: due.minutes)].joined(separator: ", ")
        case .open(let open)?:
            [words.name(open.name), words.openNow, words.setsOfDone(open.setsDone, open.setsAll)].joined(separator: ", ")
        case .rest(let next)?:
            [words.restDay, next.map(words.next)].compactMap(\.self).joined(separator: ", ")
        case .done(let finished, _)?:
            [words.doneForToday, finished.map(words.finished)].compactMap(\.self).joined(separator: ", ")
        case .weekDone(let next)?:
            [words.weekDone, next.map(words.next)].compactMap(\.self).joined(separator: ", ")
        case .noPlan?:
            "\(words.noPlan), \(words.chooseOne)"
        case nil:
            content == .unreadable ? words.unlock : words.openApp
        }
    }

    var spokenWeek: String {
        guard let day else { return content == .unreadable ? words.unlock : words.openApp }
        guard !day.week.isEmpty else { return "\(words.noPlan), \(words.chooseOne)" }
        return ([words.countThisWeek(day.doneCount, day.week.count)] + day.week.map(words.spoken)).joined(separator: ". ")
    }
}
