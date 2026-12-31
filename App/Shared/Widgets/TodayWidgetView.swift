import LiftCore
import SwiftUI
import WidgetKit

/// "Today" on the Home Screen, small and medium. The background and the margins of the widget are not part of it: it
/// fills the whole widget and keeps its own margins, because plate and person are cut off by the edge.
struct TodayHomeView: View {
    let page: WidgetPage
    let isMedium: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLarge: Bool { dynamicTypeSize >= .xxLarge }
    private var words: WidgetWords { page.words }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear
                art(geometry.size)
                texts(geometry.size)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 15)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            }
        }
        .foregroundStyle(Color.primary)
    }

    // MARK: Words

    @ViewBuilder
    private func texts(_ size: CGSize) -> some View {
        let column = isMedium ? size.width * 0.52 : size.width - 32
        VStack(alignment: .leading, spacing: 1) {
            switch page.day?.state {
            case .due(let due)?:
                head(words.name(due.name))
                if isMedium {
                    second(isLarge
                        ? due.minutes.map(words.aboutMinutes) ?? words.exercises(due.exercises)
                        : words.size(exercises: due.exercises, minutes: due.minutes))
                } else {
                    second(due.minutes.map(words.minutes) ?? words.exercises(due.exercises))
                }
                button(words.start, WidgetLinks.start)
            case .open(let open)?:
                head(words.name(open.name))
                second(isMedium && !isLarge ? words.setsOfDone(open.setsDone, open.setsAll) : words.setsOf(open.setsDone, open.setsAll))
                button(words.carryOn, WidgetLinks.workout)
            case .rest(let next)?:
                head(words.restDay)
                if let next {
                    if isMedium, !isLarge, let minutes = next.day.minutes {
                        second(words.next(next) + ",\n" + words.aboutMinutes(minutes))
                    } else {
                        second(words.next(next))
                    }
                }
            case .done(let finished, _)?:
                head(words.doneForToday)
                if let finished {
                    second(isMedium && !isLarge ? words.finished(finished) : words.sets(finished.sets))
                }
            case .weekDone(let next)?:
                head(words.weekDone)
                if let next { second(words.next(next)) }
            case .noPlan?:
                head(isMedium ? words.whatTraining : words.noPlan)
                if isMedium {
                    button(words.choosePlan, WidgetLinks.today, width: 150)
                } else {
                    Text(verbatim: words.chooseOne)
                        .widgetText(13, .semibold)
                        .foregroundStyle(WorkoutColors.petrol.text)
                        .widgetAccentable()
                        .padding(.top, 3)
                }
            case nil:
                head("–")
                second(page.content == .unreadable ? words.unlock : words.openApp)
            }
        }
        .frame(maxWidth: column, maxHeight: .infinity, alignment: .topLeading)
    }

    private func head(_ text: String) -> some View {
        Text(verbatim: text)
            .widgetText(isMedium ? 27 : 21, .medium)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
    }

    private func second(_ text: String) -> some View {
        Text(verbatim: text)
            .widgetText(isMedium ? 15 : 13)
            .foregroundStyle(page.isTinted ? Color.primary.opacity(0.8) : Neutrals.sub.color)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    /// Medium only: the small widget is one link as a whole.
    @ViewBuilder
    private func button(_ title: String, _ url: URL?, width: CGFloat = 128) -> some View {
        if isMedium, let url {
            Spacer(minLength: 2)
            Link(destination: url) {
                WidgetButtonLabel(title: title, colors: page.colors, width: width, isTinted: page.isTinted)
            }
        }
    }

    // MARK: Pictures

    @ViewBuilder
    private func art(_ size: CGSize) -> some View {
        switch page.day?.state {
        case .due(let due)?:
            cutPlate(due.picture, size)
        case .noPlan?:
            cutPlate(page.idlePicture, size)
        case .open(let open)?:
            let progress = open.setsAll > 0 ? Double(open.setsDone) / Double(open.setsAll) : 0
            WidgetPlate(page: page, picture: open.picture, diameter: isMedium ? 134 : 90, progress: progress, person: 0.84)
                .position(x: size.width - (isMedium ? 81 : 57), y: isMedium ? size.height / 2 : size.height - 55)
        case .rest(let next)?:
            if isLarge, !isMedium {
                if let next { mark(next.day.colorHex, size) }
            } else {
                WidgetPlate(page: page, picture: next?.day.picture ?? page.idlePicture, diameter: isMedium ? 126 : 84, person: 0.9)
                    .position(x: size.width - (isMedium ? 79 : 54), y: isMedium ? size.height / 2 : size.height - 52)
            }
        case .done?:
            let diameter: CGFloat = isMedium ? 94 : 64
            WidgetTick(colors: page.colors, diameter: diameter, isTinted: page.isTinted)
                .position(x: size.width - (isMedium ? 71 : 46), y: isMedium ? size.height / 2 : size.height - 46)
        case .weekDone?:
            let height: CGFloat = isMedium ? 92 : isLarge ? 54 : 68
            WidgetBarbell(
                items: page.day?.week ?? [], height: height, lead: isMedium ? 172 : 39, isTinted: page.isTinted
            )
            .frame(width: size.width, alignment: .leading)
            .position(x: size.width / 2, y: isMedium ? 54 + height / 2 : size.height - 14 - height / 2)
        case nil:
            EmptyView()
        }
    }

    /// The plate cut off by the corner; at large text the small widget shows the mark of the workout instead.
    @ViewBuilder
    private func cutPlate(_ picture: String?, _ size: CGSize) -> some View {
        if isMedium {
            WidgetPlate(page: page, picture: picture, diameter: 188, person: 0.8)
                .position(x: size.width - 79, y: size.height / 2 + 4)
        } else if isLarge {
            if case .due(let due)? = page.day?.state { mark(due.colorHex, size) }
        } else {
            WidgetPlate(page: page, picture: picture, diameter: 122, person: 0.74)
                .position(x: size.width - 45, y: size.height - 39)
        }
    }

    private func mark(_ colorHex: String, _ size: CGSize) -> some View {
        Circle().inset(by: 6)
            .stroke(WorkoutColors(hex: colorHex).plate, lineWidth: 12)
            .widgetAccentable()
            .frame(width: 38, height: 38)
            .position(x: 35, y: size.height - 34)
            .accessibilityHidden(true)
    }
}

/// Where a tap on a small Today widget, or beside the button of a medium one, leads.
extension WidgetPage {
    var link: URL? {
        if case .open? = day?.state { WidgetLinks.workout } else { WidgetLinks.today }
    }
}
