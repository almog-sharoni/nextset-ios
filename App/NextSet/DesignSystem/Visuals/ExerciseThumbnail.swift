import BodyMapKit
import MotionKit
import SwiftUI
import UIKit

/// The size of a picture in a list.
enum ThumbnailSize: CGFloat, CaseIterable, Sendable {
    /// 44 pt: set tables, compact rows.
    case small = 44
    /// 56 pt: list rows.
    case medium = 56
    /// 64 pt: cards.
    case large = 64
}

/// The small still picture of an exercise in a rounded tile: its figure, or its muscle badge when it has no figure.
///
/// ```swift
/// HStack(spacing: Theme.Spacing.s) {
///     ExerciseThumbnail(ExerciseVisual(exercise))
///     Text(verbatim: exercise.name)
/// }
/// ```
///
/// Decoration for VoiceOver: the exercise's name must stand next to it. The size does not follow Dynamic Type, so
/// that the text keeps the room.
struct ExerciseThumbnail: View {
    private let subject: ThumbnailSubject
    private let size: ThumbnailSize

    init(_ visual: ExerciseVisual, size: ThumbnailSize = .medium) {
        subject = visual.movement.map { .figure($0.id) } ?? .badge(visual.focus)
        self.size = size
    }

    var body: some View {
        ThumbnailTile(subject: subject, side: size.rawValue)
    }
}

/// The muscles of an exercise or a muscle group as a small crop of the body: main muscles red, helping ones pale.
///
/// Decoration for VoiceOver: write the names next to it (``MuscleText/list(_:language:)``).
struct MuscleBadge: View {
    private let focus: MuscleFocus
    private let size: ThumbnailSize

    init(_ focus: MuscleFocus, size: ThumbnailSize = .medium) {
        self.focus = focus
        self.size = size
    }

    /// The badge of one or more muscles.
    init(_ muscles: BodyMuscle..., size: ThumbnailSize = .medium) {
        self.init(MuscleFocus(main: muscles), size: size)
    }

    var body: some View {
        ThumbnailTile(subject: .badge(focus), side: size.rawValue)
    }
}

/// What a tile shows.
enum ThumbnailSubject: Hashable, Sendable {
    /// The figure of a movement, by its id.
    case figure(String)
    case badge(MuscleFocus)
    /// The whole picture of a movement in its still position, for a round picture (``PersonCircle``). `room` is the side of
    /// the tile in parts of the person.
    case person(String, room: Double)
}

private struct ThumbnailTile: View {
    let subject: ThumbnailSubject
    let side: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale
    /// The picture this tile made or waited for.
    @State private var made: (key: ThumbnailKey, image: UIImage)?

    private func tile(_ colors: VisualColors) -> UInt32 {
        if case .badge(let focus) = subject, !focus.main.isEmpty { return colors.badgeTile }
        return colors.tile
    }

    var body: some View {
        let colors = VisualColors(colorScheme, contrast)
        let key = ThumbnailKey(subject: subject, side: side, colors: colors, scale: displayScale)
        let image = ThumbnailCache.shared.image(key) ?? (made?.key == key ? made?.image : nil)
        let shape = RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
        ZStack {
            Color(rgb: tile(colors))
            if let image {
                Image(uiImage: image)
            } else if case .badge(let focus) = subject, focus.main.isEmpty {
                // "Other": no muscle to show.
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: side * 0.36))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Theme.ink.opacity(contrast == .increased ? 0.5 : 0.08), lineWidth: 1) }
        .accessibilityHidden(true)
        .task(id: key) {
            guard ThumbnailCache.shared.image(key) == nil, let image = await ThumbnailCache.shared.make(key) else { return }
            made = (key, image)
        }
    }
}

/// Everything a finished thumbnail depends on.
struct ThumbnailKey: Hashable, Sendable {
    let subject: ThumbnailSubject
    let side: CGFloat
    let colors: VisualColors
    let scale: CGFloat
}

/// The finished thumbnails, drawn once each away from the main thread. The system empties it when memory is short.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private final class Box: NSObject {
        let key: ThumbnailKey
        init(_ key: ThumbnailKey) { self.key = key }
        override var hash: Int { key.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? Box)?.key == key }
    }

    private let images = NSCache<Box, UIImage>()
    private var running: [ThumbnailKey: Task<UIImage?, Never>] = [:]

    func image(_ key: ThumbnailKey) -> UIImage? {
        images.object(forKey: Box(key))
    }

    /// Draws the picture, or waits for the drawing that is under way. `nil` when there is nothing to draw.
    func make(_ key: ThumbnailKey) async -> UIImage? {
        if let image = image(key) { return image }
        let task = running[key] ?? Task.detached(priority: .userInitiated) { Self.draw(key) }
        running[key] = task
        let image = await task.value
        running[key] = nil
        if let image { images.setObject(image, forKey: Box(key)) }
        return image
    }

    /// Draws the picture of a tile without the tile itself, on any thread.
    nonisolated static func draw(_ key: ThumbnailKey) -> UIImage? {
        let size = CGSize(width: key.side, height: key.side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = key.scale
        format.opaque = false
        switch key.subject {
        case .figure(let id):
            guard let movement = Movement.withID(id) else { return nil }
            let frame = FigureFrame(movement, progress: movement.still, size: size)
            return UIGraphicsImageRenderer(size: size, format: format).image {
                frame.draw(in: $0.cgContext, colors: key.colors, background: key.colors.tile)
            }
        case .person(let id, let room):
            guard let still = PersonStill.make(id: id) else { return nil }
            let side = max(still.bounds.width, still.bounds.height) * room
            let transform = CGAffineTransform(translationX: side / 2 - still.bounds.midX, y: side / 2 - still.bounds.midY)
                .concatenating(CGAffineTransform(scaleX: key.side / side, y: key.side / side))
            return UIGraphicsImageRenderer(size: size, format: format).image {
                $0.cgContext.concatenate(transform)
                still.frame.draw(in: $0.cgContext, colors: key.colors, background: key.colors.rgb(.gap))
            }
        case .badge(let focus):
            guard let crop = BodyMap.badgeFrame(for: focus.main) else { return nil }
            let scale = key.side / crop.frame.width
            let transform = CGAffineTransform(translationX: -crop.frame.minX, y: -crop.frame.minY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            let picture = BodyPicture(view: crop.view, colors: key.colors, fills: focus.fills(key.colors))
            return UIGraphicsImageRenderer(size: size, format: format).image {
                picture.draw(in: $0.cgContext, transform: transform)
            }
        }
    }
}

extension MuscleFocus {
    /// The colours of the muscle map for this focus.
    func fills(_ colors: VisualColors) -> [BodyMuscle: UInt32] {
        var result = Dictionary(helping.map { ($0, colors.rgb(.workingMuscleSecondary)) }, uniquingKeysWith: { first, _ in first })
        for muscle in main { result[muscle] = colors.rgb(.workingMusclePrimary) }
        return result
    }
}

#Preview("Thumbnails") {
    List(ExerciseVisual.choices) { movement in
        HStack(spacing: Theme.Spacing.s) {
            ExerciseThumbnail(ExerciseVisual(movement))
            MuscleBadge(MuscleFocus(movement.muscles), size: .small)
            Text(verbatim: movement.name)
        }
    }
}
