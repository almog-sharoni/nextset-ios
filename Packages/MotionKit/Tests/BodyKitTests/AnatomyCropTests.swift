@testable import BodyKit
import Foundation
import MotionKit
import Testing

private let people: [BodyMesh.Kind] = [.man, .woman]

/// The numbers of `scripts/anatomy-crop-golden.mjs`.
private struct CropGolden: Decodable {
    struct Exercise: Decodable {
        var id: String
        /// Lowest and highest corner.
        var focus, whole: [Double]
        /// By place, camera and width: the point looked at and the size.
        var shots: [[[[Double]]]]
    }
    var places: [Double]
    var widths: [Double]
    /// Degrees added to the yaw of the exercise, and the second pitch.
    var other: [Double]
    var people: [String: [Exercise]]

    init() throws {
        let data = try Data(contentsOf: AnatomyGolden.fixture("anatomy-crop.json"))
        self = try JSONDecoder().decode(CropGolden.self, from: data)
    }
}

private func off(_ box: AnatomyCrop.Box, _ want: [Double]) -> Double {
    let got = [box.low.x, box.low.y, box.low.z, box.high.x, box.high.y, box.high.z]
    return zip(got, want).reduce(0.0) { worst, pair in max(worst, abs(pair.0 - pair.1)) }
}

/// The crop of the page, number by number, with MotionKit's poses as the app computes them.
@Test(arguments: people)
func cropMatchesThePage(_ kind: BodyMesh.Kind) throws {
    let golden = try CropGolden()
    let (body, drawing, _) = try AnatomyGolden.files(kind)
    let exercises = golden.people[AnatomyGolden.who(kind)]!
    #expect(exercises.count == 37)
    #expect(golden.widths == [48, 92, 160])
    var boxes = Worst(), middles = Worst(), sizes = Worst()
    var compared = 0, heads = 0
    for e in exercises {
        let movement = try #require(Movement.withID(e.id))
        let crop = AnatomyCrop(movement, body: body, drawing: drawing)
        boxes.add(off(crop.focus, e.focus) * 1000, "\(e.id) focus")
        boxes.add(off(crop.whole, e.whole) * 1000, "\(e.id) whole")
        let camera = try #require(AnatomyLook.angles[e.id])
        for (p, u) in golden.places.enumerated() {
            let skeleton = BodySkeleton(movement.pose(atProgress: u))
            for (c, turn) in [SIMD2<Double>(0, camera.y), SIMD2(golden.other[0], golden.other[1])].enumerated() {
                for (w, width) in golden.widths.enumerated() {
                    let shot = crop.near(skeleton, yaw: camera.x + turn.x, pitch: turn.y, points: width)
                    let want = e.shots[p][c][w]
                    let place = "\(e.id) u \(u) camera \(c) \(width) points"
                    let d: SIMD3<Double> = shot.at - SIMD3(want[0], want[1], want[2])
                    middles.add((d * d).sum().squareRoot() * 1000, place)
                    sizes.add(abs(shot.size - want[3]) * 1000, place)
                    compared += 1
                    let without = crop.near(skeleton, yaw: camera.x + turn.x, pitch: turn.y, points: width, wholeHead: false)
                    if abs(without.size - shot.size) > 1e-9 { heads += 1 }
                }
            }
        }
    }
    print("Crop \(kind): boxes \(boxes.value) mm (\(boxes.place)), middles \(middles.value) mm (\(middles.place)), "
        + "sizes \(sizes.value) mm (\(sizes.place)), \(compared) shots, \(heads) with the head brought in")
    #expect(compared == 37 * 3 * 2 * 3)
    // The rule for a head at the edge is among what was compared.
    #expect(heads > 20, "\(heads)")
    #expect(boxes.value < 1, "\(boxes)")
    #expect(middles.value < 0.5, "\(middles)")
    #expect(sizes.value < 0.5, "\(sizes)")
}

@Test func everyExerciseHasATellingMoment() {
    #expect(Set(TellingMoment.progress.keys) == Set(Movement.all.map(\.id)))
    #expect(Movement.all.count == 37)
    #expect(TellingMoment.progress.values.allSatisfy { $0 >= 0 && $0 <= 1 })
    #expect(TellingMoment.progress["cable-crunch"] == 0.5)
    #expect(Set(AnatomyCrop.corrections.keys).isSubset(of: Set(TellingMoment.progress.keys)))
}

/// The still pictures of lists and widgets: square, 48 and 92 points. Of the working muscle's points nearly all lie inside.
/// (Whether something stands in front of them is not seen here; that was looked at.)
@Test(arguments: people)
func theWorkingMuscleIsInEverySmallStill(_ kind: BodyMesh.Kind) throws {
    let (body, drawing, _) = try AnatomyGolden.files(kind)
    var poser = BodyPoser(body)
    var least = 1.0, where_ = ""
    for movement in Movement.all {
        let crop = AnatomyCrop(movement, body: body, drawing: drawing)
        let u = TellingMoment.progress(of: movement)
        let scene = movement.scene(atProgress: u)
        poser.pose(BodySkeleton(scene.pose), hands: BodyHands(movement), bar: BodyStage.backBar(scene.equipment))
        let angle = AnatomyLook.angle(of: movement)
        for points in [48.0, 92] {
            let shot = crop.still(movement, points: points)
            let eye = BodyEye(shot, yaw: angle.x, pitch: angle.y, fieldOfView: 22, aspect: 1)
            var inside = 0, all = 0
            for v in 0..<body.vertexCount {
                let strap = Int(drawing.strap[v]) - 1
                guard strap >= 0, let group = drawing.muscles[strap].group, movement.primary.contains(group),
                      movement.sides.contains(body.rest[v].x >= 0 ? .left : .right) else { continue }
                all += 1
                let clip = eye.view * SIMD4<Float>(poser.positions[v], 1)
                if abs(clip.x) <= clip.w, abs(clip.y) <= clip.w { inside += 1 }
            }
            #expect(all > 0, "\(movement.id)")
            let share = Double(inside) / Double(max(all, 1))
            if share < least { least = share; where_ = "\(movement.id) \(points)" }
            #expect(share > 0.9, "\(movement.id) \(points) points: \(share)")
        }
    }
    print("Crop \(kind): least of a working muscle inside \(least) (\(where_))")
}

/// Six cameras of the look lie outside the range the flat figure may be turned in. The 3D body is not held to it.
@Test func the3DCameraIsNotHeldByTheRangeOfTheFlatFigure() throws {
    let (body, _, _) = try AnatomyGolden.files(.man)
    var outside: Set<String> = []
    for movement in Movement.all {
        let angle = try #require(AnatomyLook.angles[movement.id], "\(movement.id)")
        #expect(AnatomyLook.angle(of: movement) == angle)
        // The same yaw, written once around if need be.
        if !movement.turn.contains(angle.x), !movement.turn.contains(angle.x - 360) { outside.insert(movement.id) }
        let stage = BodyStage(movement, body: body)
        // The look's angle, and the far side of both ends of the flat figure's range.
        for yaw in [angle.x, movement.turn.lowerBound - 90, movement.turn.upperBound + 90] {
            let got = stage.shot(yaw: yaw, fieldOfView: 22, aspect: 0.8)
            let want = stage.framing.shot(yaw: yaw, pitch: movement.view.pitch, fieldOfView: 22, aspect: 0.8)
            #expect(got == want, "\(movement.id) \(yaw)")
            let eye = BodyEye(got, yaw: yaw, pitch: angle.y, fieldOfView: 22, aspect: 0.8)
            let way: SIMD3<Double> = eye.position - got.at
            var off = atan2(way.x, way.z) * 180 / .pi - yaw
            off -= (off / 360).rounded() * 360
            #expect(abs(off) < 0.01, "\(movement.id) \(yaw): \(off)")
        }
        // The flat figure stays as it was.
        #expect(movement.camera(yaw: movement.turn.upperBound + 90).yaw == movement.turn.upperBound, "\(movement.id)")
        #expect(movement.camera(yaw: movement.turn.lowerBound - 90).yaw == movement.turn.lowerBound, "\(movement.id)")
    }
    let six: Set<String> = ["overhead-db-extension", "seated-curl", "cable-lateral-raises", "total-abdominal", "cable-crunch",
                            "reverse-crunch"]
    #expect(outside == six, "\(outside.sorted())")
}
