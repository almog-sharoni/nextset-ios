import MotionKit
import SwiftUI

/// Makes the pictures of one ``ExerciseFigureView`` away from the main thread and keeps the loop of the current angle.
///
/// A repetition goes out and back on the same path, so ``steps`` pictures are the whole loop (an estimated 7 MB). The picture that
/// is needed next is always made first; the rest of the loop follows while the figure moves.
@MainActor
@Observable
final class FigurePlayer {
    /// Pictures from the start to the turning point.
    nonisolated static let steps = 60

    /// Moves when a picture arrives that a view is waiting for.
    private(set) var revision = 0

    private struct Key: Hashable, Sendable {
        var yaw: Int
        var step: Int
    }

    @ObservationIgnored private let movement: Movement
    @ObservationIgnored private var size = CGSize.zero
    @ObservationIgnored private var frames: [Key: FigureFrame] = [:]
    @ObservationIgnored private var latest: FigureFrame?
    @ObservationIgnored private var wanted: Key?
    @ObservationIgnored private var fillsLoop = false
    @ObservationIgnored private var yaw = 0
    @ObservationIgnored private var worker: Task<Void, Never>?

    @ObservationIgnored private let personOnly: Bool

    /// - Parameter personOnly: Without the floor and the line of the way (see ``FigureFrame``).
    init(movement: Movement, personOnly: Bool = false) {
        self.movement = movement
        self.personOnly = personOnly
    }

    /// The picture at a place on the path, or the last one while it is being made; `nil` before the very first.
    /// - Parameters:
    ///   - yaw: The angle in whole degrees.
    ///   - size: The size in points.
    ///   - fillsLoop: `true` while the figure moves at a fixed angle: the rest of the loop is made ahead.
    func frame(progress: Double, yaw: Int, size: CGSize, fillsLoop: Bool) -> FigureFrame? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        if size != self.size {
            self.size = size
            frames = [:]
        }
        if yaw != self.yaw {
            self.yaw = yaw
            frames = frames.filter { $0.key.yaw == yaw }
        }
        self.fillsLoop = fillsLoop
        let key = Key(yaw: yaw, step: Int((min(max(progress, 0), 1) * Double(Self.steps)).rounded()))
        if let frame = frames[key] {
            latest = frame
            wanted = nil
        } else {
            wanted = key
        }
        if worker == nil, next() != nil {
            worker = Task { [weak self] in await self?.work() }
        }
        return latest
    }

    /// Frees the loop; the last picture stays.
    func rest() {
        fillsLoop = false
        frames = [:]
    }

    private func next() -> Key? {
        if let wanted { return wanted }
        guard fillsLoop else { return nil }
        return (0...Self.steps).lazy.map { Key(yaw: self.yaw, step: $0) }.first { self.frames[$0] == nil }
    }

    private func work() async {
        while let key = next() {
            let movement = movement, size = size, personOnly = personOnly
            let frame = await Task.detached(priority: .userInitiated) {
                FigureFrame(movement, progress: Double(key.step) / Double(Self.steps), yaw: Double(key.yaw), size: size, personOnly: personOnly)
            }.value
            guard size == self.size else { continue }
            if key.yaw == yaw { frames[key] = frame }
            if key == wanted || key.yaw != yaw {
                // While the figure is turned the angle runs ahead: show what is there.
                if key == wanted { wanted = nil }
                latest = frame
                revision += 1
            }
        }
        worker = nil
    }
}
