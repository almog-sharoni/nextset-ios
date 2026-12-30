import BodyMapKit
import Foundation
import LiftCore
import MotionKit
import SwiftUI
import Testing
import UIKit
@testable import NextSet

/// The exercise figures, thumbnails, badges and the muscle map: what they show and how fast they are made.
@MainActor
@Suite("Visuals")
struct VisualsTests {
    // MARK: Which picture

    @Test("Every seeded exercise has its own figure, whatever movement is stored on it")
    func seededExercises() throws {
        for exercise in SeedData.exerciseLibrary() {
            var changed = exercise
            changed.movementID = "barbell-back-squat"
            let movement = try #require(ExerciseVisual(changed).movement, "\(exercise.name)")
            #expect(movement.name == exercise.name)
            #expect(!ExerciseVisual(exercise).focus.main.isEmpty)
        }
    }

    @Test("An own exercise shows the picked figure; without one or with an unknown id the badge of its group")
    func ownExercises() {
        let own = UUID(uuidString: "00000000-0000-4000-8000-000000000001")
        let picked = ExerciseVisual(exerciseID: own, movementID: "leg-press", group: .glutes)
        #expect(picked.movement?.id == "leg-press")
        #expect(picked.focus.main == [.quads, .glutes])

        for id in [nil, "", "from-a-later-version"] as [String?] {
            let badge = ExerciseVisual(exerciseID: own, movementID: id, group: .chest)
            #expect(badge.movement == nil)
            #expect(badge.focus == MuscleFocus(main: [.chest]))
        }
        #expect(ExerciseVisual(group: .other).focus.main.isEmpty)
        #expect(Set(ExerciseVisual.choices.map(\.id)).count == ExerciseVisual.choices.count)
    }

    // MARK: Words

    @Test("Muscles and angles have names in both languages")
    func names() {
        for muscle in Muscle.allCases {
            #expect(muscle.displayName(in: .english) != muscle.displayName(in: .hebrew), "\(muscle)")
        }
        for muscle in BodyMuscle.allCases {
            #expect(muscle.displayName(in: .english) != muscle.displayName(in: .hebrew), "\(muscle)")
        }
        #expect(Set(FigureAngle.allCases.map { $0.displayName(in: .hebrew) }).count == 8)
        #expect(FigureAngle(yaw: 0) == .front)
        #expect(FigureAngle(yaw: 90) == .left)
        #expect(FigureAngle(yaw: 180) == .back)
        #expect(FigureAngle(yaw: 230) == .backRight)
        #expect(FigureAngle(yaw: -28) == .frontRight)
        #expect(FigureAngle(yaw: 350) == .front)
    }

    @Test("VoiceOver hears the exercise as entered and its muscles in the language of the app")
    func description() {
        let press = ExerciseVisual(exerciseID: SeedData.ExerciseID.legPress, movementID: nil, group: .quads)
        #expect(MuscleText.description(of: "Leg Press", focus: press.focus, language: .english)
            == "Leg Press. Main muscles: Quads, Glutes. Also working: Hamstrings.")
        let hebrew = MuscleText.description(of: "Leg Press", focus: press.focus, language: .hebrew)
            .filter { !"\u{2066}\u{2067}\u{2068}\u{2069}".contains($0) }
        #expect(hebrew.hasPrefix("Leg Press. שרירים עיקריים: ארבע ראשי"))
        #expect(MuscleText.description(of: "Sample", focus: MuscleFocus(main: []), language: .english) == "Sample")
    }

    // MARK: Rules

    @Test("A figure starts still with Reduce Motion, in Low Power Mode and in UI tests")
    func motion() {
        #expect(FigureMotion.automatic.startsMoving(reduceMotion: false, lowPower: false, uiTesting: false))
        #expect(!FigureMotion.automatic.startsMoving(reduceMotion: true, lowPower: false, uiTesting: false))
        #expect(!FigureMotion.automatic.startsMoving(reduceMotion: false, lowPower: true, uiTesting: false))
        #expect(!FigureMotion.automatic.startsMoving(reduceMotion: false, lowPower: false, uiTesting: true))
        #expect(FigureMotion.moving.startsMoving(reduceMotion: true, lowPower: true, uiTesting: true))
        #expect(!FigureMotion.still.startsMoving(reduceMotion: false, lowPower: false, uiTesting: false))
    }

    @Test("The muscles of a workout: a main muscle is not listed as a helping one too")
    func merged() {
        let all = MuscleFocus.merged([
            MuscleFocus(main: [.lats], helping: [.biceps, .rearDelts]),
            MuscleFocus(main: [.biceps], helping: [.forearms]),
        ])
        #expect(all == MuscleFocus(main: [.lats, .biceps], helping: [.rearDelts, .forearms]))
    }

    @Test("The rows of the map: most sets first, every group but Other")
    func order() {
        let order = BodyMapView.ordered([.abs: 3, .back: 9, .other: 40])
        #expect(order.prefix(3) == [.back, .abs, .chest])
        #expect(order.count == MuscleGroup.allCases.count - 1)
    }

    @Test("With Increase Contrast a working muscle stands out from the body around it")
    func contrast() {
        func luminance(_ rgb: UInt32) -> Double {
            PlateColor(red: UInt8(rgb >> 16 & 0xFF), green: UInt8(rgb >> 8 & 0xFF), blue: UInt8(rgb & 0xFF)).relativeLuminance
        }
        for dark in [false, true] {
            let colors = VisualColors(dark: dark, increasedContrast: true)
            let pair = [colors.rgb(.workingMusclePrimary), colors.rgb(.body)].map(luminance).sorted()
            #expect((pair[1] + 0.05) / (pair[0] + 0.05) >= 3, "dark \(dark)")
        }
    }

    // MARK: Pictures

    @Test("Every movement and every muscle has a thumbnail with something on it")
    func thumbnails() throws {
        let subjects = Movement.all.map { ThumbnailSubject.figure($0.id) } + BodyMuscle.allCases.map { .badge(MuscleFocus(main: [$0])) }
        for subject in subjects {
            let key = ThumbnailKey(subject: subject, side: 56, colors: VisualColors(), scale: 2)
            let image = try #require(ThumbnailCache.draw(key), "\(subject)")
            #expect(image.size == CGSize(width: 56, height: 56))
            #expect(image.scale == 2)
            #expect(try covered(image) > 0.1, "\(subject) is nearly empty")
        }
        #expect(ThumbnailCache.draw(ThumbnailKey(subject: .figure("none"), side: 44, colors: VisualColors(), scale: 2)) == nil)
        #expect(ThumbnailCache.draw(ThumbnailKey(subject: .badge(MuscleFocus(main: [])), side: 44, colors: VisualColors(), scale: 2)) == nil)
    }

    @Test("A thumbnail is drawn once and then comes from the cache")
    func cache() async throws {
        let key = ThumbnailKey(subject: .figure("leg-press"), side: 44, colors: VisualColors(dark: true), scale: 3)
        let first = try #require(await ThumbnailCache.shared.make(key))
        #expect(ThumbnailCache.shared.image(key) === first)
        #expect(await ThumbnailCache.shared.make(key) === first)
    }

    /// The part of the pixels that are not clear.
    private func covered(_ image: UIImage) throws -> Double {
        let source = try #require(image.cgImage)
        let width = source.width, height = source.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        let drawn = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            ) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn)
        return Double(alpha.filter { $0 > 8 }.count) / Double(alpha.count)
    }

    // MARK: Speed

    @Test("The player delivers the picture that is asked for and then the whole loop")
    func player() async throws {
        let movement = try #require(Movement.withID("barbell-back-squat"))
        let player = FigurePlayer(movement: movement), size = CGSize(width: 200, height: 200)
        #expect(player.frame(progress: 0, yaw: 52, size: size, fillsLoop: true) == nil)
        for _ in 0..<200 where player.frame(progress: 0, yaw: 52, size: size, fillsLoop: true) == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        let frame = try #require(player.frame(progress: 0, yaw: 52, size: size, fillsLoop: true))
        #expect(frame.size == size)
        #expect(player.revision > 0)
    }

    @Test("Time per frame of the moving figure, printed as FIGURE-TIMING")
    func timing() async {
        let size = CGSize(width: 340, height: 300)
        let results = await Task.detached(priority: .userInitiated) { () -> [(id: String, compute: Double, draw: Double, shapes: Int)] in
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            let clock = ContinuousClock()
            return Movement.all.map { movement in
                var frames: [FigureFrame] = []
                let compute = clock.measure {
                    for step in 0..<10 { frames.append(FigureFrame(movement, progress: Double(step) / 9, size: size)) }
                }
                let draw = clock.measure {
                    _ = UIGraphicsImageRenderer(size: size, format: format).image { context in
                        for frame in frames { frame.draw(in: context.cgContext, colors: VisualColors(), background: 0xFFFFFF) }
                    }
                }
                return (movement.id, compute / .milliseconds(10), draw / .milliseconds(10), frames[0].shapes.count)
            }
        }.value
        let compute = results.map(\.compute).sorted(), draw = results.map(\.draw).sorted()
        let slowest = results.max { $0.compute < $1.compute }
        print("FIGURE-TIMING compute ms/frame median \(compute[compute.count / 2]) max \(compute.last ?? 0) (\(slowest?.id ?? "-")); bitmap drawing ms/frame median \(draw[draw.count / 2]) max \(draw.last ?? 0); shapes \(results.map(\.shapes).max() ?? 0); \(results.count) movements, 340 x 300 pt @3x")
        // Not a benchmark of a phone: it catches a library that lost its optimisation (about ten times slower).
        #expect(compute[compute.count / 2] < 40)
    }
}
