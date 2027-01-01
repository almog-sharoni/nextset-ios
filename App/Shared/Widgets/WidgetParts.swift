import LiftCore
import SwiftUI
import UIKit
import WidgetKit

/// The size of a widget. The system's `WidgetFamily` cannot be set in the app, where the gallery draws the same views.
enum WidgetShape: String, CaseIterable, Sendable {
    case small, medium, circular, rectangular, inline
}

/// What every widget view is drawn from.
struct WidgetPage {
    /// `nil` when there is no snapshot to read.
    var day: WidgetDay?
    var content: WidgetContent
    var words: WidgetWords
    var pictureFolder: URL?
    /// The Home Screen is tinted or clear: the system keeps only how opaque a thing is.
    var isTinted = false

    init(content: WidgetContent, date: Date, calendar: Calendar, pictureFolder: URL?, language: String?, isTinted: Bool = false) {
        self.content = content
        self.pictureFolder = pictureFolder
        self.isTinted = isTinted
        if case let .snapshot(snapshot) = content {
            day = WidgetDay(snapshot, at: date, calendar: calendar)
            words = WidgetWords(language: snapshot.language)
        } else {
            words = WidgetWords(language: language)
        }
    }

    var idlePicture: String? {
        if case let .snapshot(snapshot) = content { snapshot.idlePicture } else { nil }
    }

    /// The colours of what is on the page: of the workout that is due, open or done, plain otherwise.
    var colors: WorkoutColors {
        switch day?.state {
        case .open(let open)?: WorkoutColors(hex: open.colorHex)
        case .due(let due)?: WorkoutColors(hex: due.colorHex)
        case .done(let finished, _)?: finished.map { WorkoutColors(hex: $0.colorHex) } ?? .plain
        case .rest(let next)?: next.map { WorkoutColors(hex: $0.day.colorHex) } ?? .plain
        default: .plain
        }
    }
}

/// A font of the widget, scaled by one factor for every text, so that the layout holds.
struct WidgetText: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: .rounded))
    }
}

extension View {
    func widgetText(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(WidgetText(size: size, weight: weight))
    }
}

extension EnvironmentValues {
    /// The app's gallery imitates a tinted Home Screen: the picture of the person keeps its lightness, as the system
    /// does with it there.
    @Entry var widgetSimulatesTint = false
}

/// The person, drawn beforehand by the app.
struct WidgetPerson: View {
    let name: String?
    let folder: URL?
    let side: CGFloat
    let isTinted: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetSimulatesTint) private var simulatesTint

    var body: some View {
        if let name, let folder,
           let image = UIImage(contentsOfFile: folder.appendingPathComponent(
               WidgetSnapshotFile.pictureFile(name, dark: colorScheme == .dark || isTinted)).path) {
            Group {
                if simulatesTint {
                    Image(uiImage: image).resizable().luminanceToAlpha()
                } else {
                    Image(uiImage: image).resizable().widgetAccentedRenderingMode(.desaturated)
                }
            }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
        }
    }
}

/// The plate with the person on it; with `progress`, the ring of an open workout.
struct WidgetPlate: View {
    let page: WidgetPage
    let picture: String?
    let diameter: CGFloat
    var progress: Double? = nil
    /// The person in parts of the plate.
    var person: CGFloat = 0.86

    var body: some View {
        let colors = page.colors
        let unit = diameter / 200
        ZStack {
            // Tinted, a pale fill would be as white as the person on it.
            Circle().fill(page.isTinted ? Color.primary.opacity(0.28) : progress == nil ? colors.rim : colors.waiting)
            Circle().inset(by: 5.5 * unit)
                .fill(page.isTinted ? Color.clear : colors.disc)
            Circle().inset(by: 30 * unit)
                .stroke(page.isTinted ? Color.primary.opacity(0.2) : colors.rim, lineWidth: 1.3 * unit)
            if let progress {
                Circle().inset(by: 3.5 * unit)
                    .trim(from: 0, to: min(max(progress, 0), 1))
                    .stroke(colors.plate, style: StrokeStyle(lineWidth: 7 * unit, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }
            WidgetPerson(name: picture, folder: page.pictureFolder, side: diameter * person, isTinted: page.isTinted)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// The full plate with a tick of a workout that is done.
struct WidgetTick: View {
    let colors: WorkoutColors
    let diameter: CGFloat
    let isTinted: Bool

    var body: some View {
        ZStack {
            if isTinted {
                Circle().inset(by: diameter * 0.05).stroke(Color.primary, lineWidth: diameter * 0.1).widgetAccentable()
            } else {
                Circle().fill(colors.plate)
                Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5)
            }
            Image(systemName: "checkmark")
                .font(.system(size: diameter * 0.45, weight: .heavy))
                .foregroundStyle(isTinted ? Color.primary : colors.onPlate)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// The small plate of a workout: full with a tick when done, a thick ring today, a ring and a dot when waiting.
struct WidgetWeekPlate: View {
    let item: WidgetDay.WeekItem
    let size: CGFloat
    let isTinted: Bool

    var body: some View {
        let colors = WorkoutColors(hex: item.day.colorHex)
        let unit = size / 26
        ZStack {
            if item.isDone, !item.isOpen {
                WidgetTick(colors: colors, diameter: size, isTinted: isTinted)
            } else if item.isToday || item.isOpen {
                Circle().inset(by: 4 * unit).stroke(colors.plate, lineWidth: 8 * unit).widgetAccentable()
                if !isTinted { Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5) }
            } else {
                Circle().inset(by: 1.8 * unit).fill(isTinted ? Color.clear : colors.tint)
                Circle().inset(by: 1.8 * unit).stroke(colors.plate, lineWidth: 2.4 * unit)
                Circle().inset(by: 10 * unit).fill(colors.plate)
                if !isTinted { Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The bar of the week: one plate per workout, the biggest inside; a done one full, a waiting one pale (tinted: an
/// outline). It starts at the leading edge and, unlike the plates of a calculator, mirrors in Hebrew: the days run
/// from the right too.
struct WidgetBarbell: View {
    let items: [WidgetDay.WeekItem]
    let height: CGFloat
    /// Where the first plate starts, from the edge of the widget.
    var lead: CGFloat = 35
    let isTinted: Bool

    var body: some View {
        let count = max(items.count, 1)
        let step: CGFloat = count <= 4 ? 18.5 : 76 / CGFloat(count)
        let width = step * 0.76
        let scale = height / 70
        HStack(spacing: 0) {
            Rectangle().fill(metal).frame(width: max(lead - 13 * scale, 0), height: 4 * scale)
            RoundedRectangle(cornerRadius: 3).fill(metalDark).frame(width: 6 * scale, height: 19 * scale)
            Rectangle().fill(metal).frame(width: 7 * scale, height: 7 * scale)
            HStack(spacing: (step - width) * scale) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    plate(item, width: width * scale, height: plateHeight(index) * scale)
                }
            }
            .background(Rectangle().fill(metal).frame(height: 7 * scale))
            Rectangle().fill(metal).frame(width: 4 * scale, height: 7 * scale)
            RoundedRectangle(cornerRadius: 2).fill(metalDark).frame(width: 5 * scale, height: 13 * scale)
            RoundedRectangle(cornerRadius: 3).fill(metal).frame(width: 7 * scale, height: 7 * scale)
        }
        .frame(height: height)
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var metal: Color { isTinted ? Color.primary.opacity(0.35) : Neutrals.Person.machine.color }
    private var metalDark: Color { isTinted ? Color.primary.opacity(0.5) : Neutrals.Person.machineDark.color }

    private func plateHeight(_ index: Int) -> CGFloat {
        let four: [CGFloat] = [70, 62, 54, 46]
        if items.count <= 4 { return four[min(index, 3)] }
        return 70 - 25 * CGFloat(index) / CGFloat(items.count - 1)
    }

    @ViewBuilder
    private func plate(_ item: WidgetDay.WeekItem, width: CGFloat, height: CGFloat) -> some View {
        let colors = WorkoutColors(hex: item.day.colorHex)
        let shape = RoundedRectangle(cornerRadius: min(5, width * 0.35), style: .continuous)
        Group {
            if item.isDone {
                shape.fill(colors.plate).widgetAccentable()
                    .overlay { shape.strokeBorder(isTinted ? Color.clear : colors.plateEdge, lineWidth: 1.2) }
            } else if isTinted {
                shape.strokeBorder(Color.primary, lineWidth: 2)
            } else {
                shape.fill(colors.waiting)
                    .overlay { shape.strokeBorder(colors.plateEdge, lineWidth: 1.2) }
            }
        }
        .frame(width: width, height: height)
    }
}

/// The capsule of a button, 44 high.
struct WidgetButtonLabel: View {
    let title: String
    let colors: WorkoutColors
    var width: CGFloat = 128
    let isTinted: Bool

    var body: some View {
        Text(verbatim: title)
            .widgetText(17, .semibold)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 10)
            .foregroundStyle(isTinted ? Color.primary : colors.onButton)
            .frame(width: width, height: 44)
            // Tinted, a full capsule would swallow its own words.
            .background {
                Capsule().fill(isTinted ? Color.primary.opacity(0.25) : colors.button).widgetAccentable()
            }
    }
}
