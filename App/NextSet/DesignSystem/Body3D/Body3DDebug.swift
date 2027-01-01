import BodyKit
import MotionKit
import SwiftUI

/// The settings of `-body3d "<settings>"`, separated by commas:
///
/// `exercise=<movement id>, person=man|woman, moment=<0...1>, angle=<degrees>, pitch=<degrees>, zoom=<factor>,
/// colour=red|blue|yellow|green|plain|<hex>, dark, touch=none|sideways|free, look=neutral, skin=cpu, moving, stats, broken, sheet, page`
///
/// `moment` stands still at that place on the path; `stats` shows times and memory; `look=neutral` draws the plain look of the
/// tests; `skin=cpu` moves the points on the processor; `broken` pretends that Metal is not there; `sheet` (gallery) shows five
/// exercises with both bodies as still pictures; `page` draws on the page's colour instead of transparent.
struct Body3DOptions: Equatable, Sendable {
    static let argument = "-body3d"

    var exercise: String?
    var person = BodyMesh.Kind.man
    var moment, angle, pitch: Double?
    var zoom = 1.0
    var colour: WorkoutColors?
    var isDark = false
    var touch = BodyTouch.sideways
    var skin = BodySkin.gpu
    var isPlain = false
    var isMoving = false
    var measures = false
    var isBroken = false
    var isSheet = false
    var hasPage = false

    init() {}

    var look: any BodyLook { isPlain ? NeutralLook() : AnatomyLook() }

    /// What cannot be read is left out.
    init(_ text: String) {
        for part in text.split(separator: ",") {
            let pair = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let key = pair.first else { continue }
            let value = pair.count > 1 ? pair[1] : ""
            let number = Double(value).flatMap { $0.isFinite ? $0 : nil }
            switch key {
            case "exercise": exercise = Movement.withID(value)?.id
            case "person": person = value == "woman" ? .woman : .man
            case "moment": moment = number.map { min(max($0, 0), 1) }
            case "angle": angle = number
            case "pitch": pitch = number
            case "zoom": zoom = number.map { min(max($0, 0.2), 8) } ?? 1
            case "colour":
                let names: [String: WorkoutColors] = ["red": .red, "blue": .blue, "yellow": .yellow, "green": .green, "plain": .plain]
                colour = names[value] ?? WorkoutColors(hex: value)
            case "dark": isDark = true
            case "touch": touch = BodyTouch(rawValue: value) ?? .sideways
            case "skin": skin = BodySkin(rawValue: value) ?? .gpu
            case "look": isPlain = value == "neutral"
            case "moving": isMoving = true
            case "stats": measures = true
            case "broken": isBroken = true
            case "sheet": isSheet = true
            case "page": hasPage = true
            default: break
            }
        }
    }
}

#if DEBUG
/// What a screen gives the person on its plate so that it is a 3D body: the settings, and what a swipe down on it does.
struct BodyStage3D: Sendable {
    let options: Body3DOptions
    let swipeDown: @MainActor () -> Void
    init(options: Body3DOptions, swipeDown: @escaping @MainActor () -> Void) { self.options = options; self.swipeDown = swipeDown }
}

extension EnvironmentValues {
    /// Set by the workout (``SwiftUICore/View/workoutBody3D(swipeDown:)``); `nil` everywhere else.
    @Entry var bodyStage: BodyStage3D?
}

/// The 3D body in the place of today's person. It gets more room at the sides than the person, because its camera shows the whole machine; above it stands the name.
struct BodyOnStage<Today: View>: View {
    let stage: BodyStage3D
    let movement: Movement
    let height: CGFloat
    let maxWidth: CGFloat
    let isPaused: Bool
    @ViewBuilder let today: () -> Today

    var body: some View {
        let o = stage.options, movement = o.exercise.flatMap { Movement.withID($0) } ?? self.movement
        let time: BodyTime = o.moment.map { .still($0) } ?? (isPaused ? .paused : .runs)
        Body3DView(movement, person: o.person, time: time, touch: o.touch, yaw: o.angle,
                   pitch: o.pitch, zoom: o.zoom, onDisc: true, look: o.look, skin: o.skin, measures: o.measures, isBroken: o.isBroken, fallback: today)
            .onSwipeDown(stage.swipeDown)
            .frame(width: maxWidth * 1.1, height: height)
            .frame(width: maxWidth, height: height)
            .environment(\.figureMotion, o.isMoving ? .moving : .automatic)
    }
}

/// `-uiTestingDesign body3d -body3d "<settings>"`: one body that moves, or a sheet of still pictures.
struct Body3DPage: View {
    let options: Body3DOptions

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if options.isSheet { Body3DSheet(options: options) } else { single }
        }
        .workoutColors(options.colour ?? .red)
        .background(Theme.page)
        .environment(\.colorScheme, options.isDark ? .dark : scheme)
    }

    private var single: some View {
        let movement = options.exercise.flatMap { Movement.withID($0) } ?? Movement.all[0]
        let time: BodyTime = options.moment.map { .still($0) } ?? .runs
        return Body3DView(movement, person: options.person, time: time, touch: options.touch, yaw: options.angle, pitch: options.pitch,
                          zoom: options.zoom, page: options.hasPage ? Theme.page : nil, look: options.look, skin: options.skin, measures: options.measures, isBroken: options.isBroken)
            .environment(\.figureMotion, options.isMoving ? .moving : .automatic)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Five exercises with both bodies, drawn off screen: the pictures for lists and widgets, and the sheet that is compared with
/// the web page.
struct Body3DSheet: View {
    let options: Body3DOptions
    /// The moments of the web page.
    static let moments: [(id: String, progress: Double)] = [
        ("barbell-back-squat", 0.92), ("chest-press-machine", 0.5), ("wide-grip-lat-pulldown", 0.85), ("seated-db-shoulder-press", 0.3), ("db-biceps-curl", 0.66),
    ]

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    /// The forced appearance arrives after the first layout.
    private struct Key: Equatable { let size: CGSize, isDark: Bool }
    @State private var pictures: [Int: UIImage] = [:]
    @State private var problem: String?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width / 3, height = geometry.size.height / 4
            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { column in
                            Group {
                                if let picture = pictures[row * 3 + column] { Image(uiImage: picture) } else { Color.clear }
                            }
                            .frame(width: width, height: height)
                        }
                    }
                }
            }
            .task(id: Key(size: geometry.size, isDark: scheme == .dark)) { await draw(width, height) }
        }
        .overlay(alignment: .bottom) {
            Text(verbatim: problem ?? (pictures.count == 10 ? "done" : "drawing")).font(.system(size: 4)).accessibilityIdentifier("body3D.sheet")
        }
    }

    private func draw(_ width: CGFloat, _ height: CGFloat) async {
        guard width > 1, height > 1 else { return }
        pictures = [:]
        for (i, person) in [BodyMesh.Kind.man, .woman].enumerated() {
            for (k, moment) in Self.moments.enumerated() {
                let request = BodyStills.Request(movementID: moment.id, person: person, width: width, height: height, scale: displayScale, progress: moment.progress,
                                                 yaw: options.angle, colours: VisualColors(dark: scheme == .dark, workout: options.colour ?? .red, onDisc: false))
                do {
                    let picture = try await BodyStills.image(request, look: options.look)
                    guard !Task.isCancelled else { return }
                    pictures[i * 5 + k] = picture
                } catch is CancellationError {
                    return // The page has another size or mode by now; that one is being drawn.
                } catch { problem = "\(error)" }
            }
        }
    }
}
#endif
