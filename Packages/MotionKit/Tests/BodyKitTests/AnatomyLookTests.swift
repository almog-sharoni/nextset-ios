@testable import BodyKit
import Foundation
import MotionKit
import MuscleKit
import Testing

/// The Anatomy look as the drawing step gets it, through ``BodyScene``.
@Suite struct AnatomyLookTests {
    private let look = AnatomyLook()
    private func tokens(glow: UInt32? = nil) -> BodyColours {
        BodyColours(body: 1, shade: 2, shorts: 3, top: 4, hair: 5, sock: 6, shoe: 7, sole: 8, main: 0x2456FF, helping: 0x9BBBFE, glow: glow, gear: Array(repeating: 9, count: 9))
    }

    /// The tones are those of the theme, the working muscles those of the app.
    @Test func tonesAndWorkingColours() {
        for dark in [false, true] {
            let theme = dark ? AnatomyTheme.dark : .light, got = look.colours(tokens(glow: 0xFFD91F), dark: dark)
            #expect(got.body == theme.body && got.shade == theme.deep && got.shorts == theme.cloth && got.top == theme.cloth && got.hair == theme.hair)
            #expect(got.sock == theme.sock && got.shoe == theme.shoe && got.sole == theme.sole && got.gear == theme.gear)
            #expect(got.main == 0x2456FF && got.helping == 0x9BBBFE && got.glow == 0xFFD91F)
            let light = look.light(dark: dark)
            #expect(light.key == AnatomyTheme.linear(theme.key) && light.shadow == theme.shade && light.floorDark == theme.floorDark)
        }
        // Gloss and tones are lists by kind.
        #expect(AnatomyTheme.gearGloss.count == GearMesh.kinds.count && AnatomyTheme.light.gear.count == GearMesh.kinds.count)
        #expect(GearMesh.kinds == [.bar, .plate, .weight, .pad, .frame, .cable, .pulley, .handle, .stack])
        #expect(look.shader.contains("anatomyGloss[9] = { 2.4f, 0.7f, 0.7f, 0.35f, 1.0f, 0.35f, 1.0f, 0.6f, 0.35f }"))
    }

    /// Every exercise has its own first angle, also where MotionKit would not turn the flat figure that far.
    @Test func camerasAreTheLooks() throws {
        for movement in Movement.all {
            let view = look.view(of: movement), want = try #require(AnatomyLook.angles[movement.id])
            #expect(view.yaw == want.x && view.pitch == want.y, "\(movement.id)")
        }
        let extensions = try #require(Movement.withID("overhead-db-extension"))
        #expect(look.view(of: extensions).yaw == 30)
    }

    /// Growth, swelling, tables, numbers and rods of all exercises, and the pads with the muscles half way.
    @Test(arguments: BodyMesh.Kind.allCases)
    func everythingIsInItsPlace(_ person: BodyMesh.Kind) throws {
        let dress = try AnatomyDress(person), plain = try BodyMesh(person)
        #expect(dress.body.rest != plain.rest, "the body with the bellies")
        let pictures = try dress.pictures()
        #expect(pictures.map(\.smaller) == [true, true, true, false, true])
        #expect(pictures.map(\.format) == [.grey, .grey, .grey, .rgba, .rgba])
        for p in pictures { #expect(p.bytes.count == p.width * p.height * (p.format == .grey ? 1 : 4)) }
        var movedPads = 0
        for movement in Movement.all {
            let scene = BodyScene(movement, look: look, dress: dress), growth = scene.stage.growth
            #expect(growth.count == 2 && growth.allSatisfy { Set($0.points).count == $0.points.count && $0.points.count == $0.directions.count })
            let tables = dress.tables(in: movement)
            #expect(tables.map(\.count) == [dress.drawing.corners.count * 16, dress.head.corners.count * 80])
            for u in [0.0, 0.5, 1] {
                let moment = scene.stage.moment(atProgress: u), short = movement.tempo.liftFirst ? u : 1 - u
                let bulge = Float(short * 1.25 - 0.25)
                #expect(moment.growth == [0, 0, bulge, bulge], "\(movement.id)")
                #expect(moment.capsules.count <= BodyCapsule.count)
                for (row, run) in dress.body.swells.enumerated() {
                    let muscle = BodyShape.swelling[run.kind].muscle
                    guard (movement.primary + movement.secondary).contains(where: { $0.rawValue == muscle }) else { continue }
                    #expect(moment.body.swelling[row * 2] == 0 && moment.body.swelling[row * 2 + 1] == 0, "\(movement.id): \(muscle) swells twice")
                }
                let picture = Body3DPicture(progress: u, deep: u, yaw: 0, pitch: 8, dark: true, colours: tokens())
                let numbers = scene.numbers(picture)
                #expect(numbers.count == 131 && numbers[0].z == 1 && numbers[0].w == 1 && numbers[1].w == Float(dress.drawing.corners.count) && numbers[2].y < 0)
            }
            if scene.stage.padShift != BodyStage(movement, body: dress.body).padShift { movedPads += 1 }
        }
        #expect(movedPads > 0, "some pads meet the bellies elsewhere than the plain body")
        let glowing = dress.numbers(in: Movement.all[0], effort: BodyEffort(progress: 1, short: 1), points: nil, dark: false, colours: tokens(glow: 0xFFFFFF))
        #expect(glowing[2] == SIMD4(1, 1, 1, 1) && glowing[0].w == 0)
    }

    /// A shot of its own wins over the camera of the exercise, and the floor is there as long as the eye is above it.
    @Test func shotsAndFloor() throws {
        let movement = try #require(Movement.withID("cable-crunch")), scene = BodyScene(movement, look: look, dress: try look.dress(.man))
        let moment = scene.stage.moment(atProgress: 0.5)
        var picture = Body3DPicture(progress: 0.5, deep: 0.5, yaw: 40, pitch: -4, colours: tokens())
        let whole = scene.studio(picture, moment: moment, aspect: 0.8)
        #expect(whole.hasFloor && whole.eye.position.y > 0)
        #expect(scene.studio(picture, moment: moment, aspect: 0.8, fits: scene.fits(picture, aspect: 0.8)).numbers == whole.numbers)
        #expect(whole.numbers[16].w == 1, "gone at the edge")
        picture.hasEdge = true
        #expect(scene.studio(picture, moment: moment, aspect: 0.8).numbers[16].w == 0)
        picture.shot = BodyFraming.Shot(at: SIMD3(0, 0.1, 0), size: 1)
        let low = scene.studio(picture, moment: moment, aspect: 0.8)
        #expect(!low.hasFloor && low.eye.position.y < 0)
        let way = low.eye.position - SIMD3(0, 0.1, 0)
        #expect(abs(RigMath.length(way) - 0.5 / tan(11 * Double.pi / 180) / 0.8) < 1e-9)
    }
}
