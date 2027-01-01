@testable import BodyKit
import Foundation
import MotionKit
import Testing

/// The body that lives, as the view drives it: ``AnatomyLife/advance(_:)`` and ``BodyStage/moment(_:)``. `AnatomyTests` holds
/// the single step against the page; here is what the eye sees of it.
@Suite struct LifeTests {
    /// One picture: when, where on the path, and where in the repetition.
    private struct Picture { var time, place: Double, phase, repetitions: Int }

    private func run(_ movement: Movement, pictures rate: Double, seconds: Double) -> [Picture] {
        var life = AnatomyLife(movement), list: [Picture] = []
        for i in 0..<Int(seconds * rate) {
            life.advance(1 / rate)
            list.append(Picture(time: Double(i + 1) / rate, place: life.progress, phase: life.phase, repetitions: life.repetitions))
        }
        return list
    }

    /// Places on the path per second between two pictures.
    private func speeds(_ list: [Picture], _ rate: Double) -> [Double] {
        var out: [Double] = [0]
        for i in 1..<list.count { out.append((list[i].place - list[i - 1].place) * rate) }
        return out
    }

    /// Every exercise at 60, 30 and 20 pictures a second for half a minute: the speed never jumps, least of all where a repetition
    /// begins. The lift is stronger than the lowering, the lowering takes longer, and both ends are held.
    @Test func movesLikeAGoodLifter() throws {
        for rate in [60.0, 30, 20] {
            var change = Worst(), seam = Worst(), past = Worst(), lifting: [Double] = [], lowering: [Double] = []
            for movement in Movement.all {
                let list = run(movement, pictures: rate, seconds: 30), speed = speeds(list, rate)
                var fastestLift = 0.0, fastestLowering = 0.0, lift = 0, lower = 0, top = 0, seams = 0
                for i in 2..<list.count {
                    // How much the step to the next picture differs from the step before, as a part of the whole path.
                    let jolt = abs(speed[i] - speed[i - 1]) / rate
                    change.add(jolt, "\(movement.id) at \(list[i].time)")
                    if list[i].phase != list[i - 1].phase, list[i].phase == 0 || list[i].phase == (movement.tempo.liftFirst ? 3 : 1) {
                        seams += 1
                        for k in max(i - 1, 2)...min(i + 2, list.count - 1) {
                            seam.add(abs(list[k].place - list[k - 1].place), "\(movement.id) at \(list[k].time)")
                        }
                    }
                    switch list[i].phase {
                    case 0: lift += 1; fastestLift = max(fastestLift, abs(speed[i]))
                    case 2: lower += 1; fastestLowering = max(fastestLowering, abs(speed[i]))
                    case 1: top += 1
                    default: break
                    }
                    past.add(max(list[i].place - 1, -list[i].place), movement.id)
                }
                #expect(seams >= 8, "\(movement.id): \(seams) ends of repetitions in half a minute")
                #expect(Double(lower) > 1.25 * Double(lift), "\(movement.id): lowering \(lower), lifting \(lift) pictures")
                #expect(fastestLift > 1.2 * fastestLowering, "\(movement.id): \(fastestLift), \(fastestLowering)")
                #expect(top > 0)
                lifting.append(fastestLift); lowering.append(fastestLowering)
            }
            let fast = lifting.max() ?? 0, calm = lowering.max() ?? 0
            print(String(format: "LIFE %.0f/s: fastest lift %.2f, lowering %.2f paths a second; step differs by at most %.4f of the path (%@); "
                + "at the seam a step is at most %.4f (%@); past the ends %.4f", rate, fast, calm, change.value, change.place, seam.value, seam.place, past.value))
            // A step at the seam is smaller than a hundredth of the path: about 4 mm of a hand that moves 40 cm.
            #expect(seam.value < 0.012)
            #expect(change.value < 11 / rate / rate + 0.002)
            #expect(past.value < 0.01)
        }
    }

    /// The same for what is seen: no point of the body and no piece of equipment jumps between two pictures, and the feet stand.
    @Test func nothingJumps() throws {
        let body = try AnatomyDress(.man)
        var worst = Worst(), fast = Worst(), feet = Worst()
        for movement in Movement.all {
            let stage = BodyStage(movement, dress: body)
            var life = AnatomyLife(movement), before: [SIMD3<Double>] = [], step: [SIMD3<Double>] = [], start: SIMD3<Double>?
            for i in 0..<390 {
                life.advance(1 / 30.0)
                let moment = stage.moment(life)
                var points = moment.skeleton.bones.map(\.origin)
                points += moment.skeleton.bones.map { $0.origin + $0.up * 0.2 }
                points += moment.equipment.map(\.solid.start)
                if !before.isEmpty {
                    let now = zip(points, before).map { $0 - $1 }
                    for k in points.indices {
                        fast.add(RigMath.length(now[k]) * 30, movement.id)
                        if !step.isEmpty { worst.add(RigMath.length(now[k] - step[k]) * 1000, "\(movement.id) picture \(i) point \(k)") }
                    }
                    step = now
                }
                before = points
                if movement.id.contains("curl"), AnatomyLife.standingLifts.contains(movement.id) {
                    let foot = moment.skeleton.bones[BodySkeleton.foot(0)].origin
                    if let start { feet.add(RigMath.length(foot - start) * 1000, movement.id) } else { start = foot }
                }
            }
        }
        print("LIFE points at 30/s: fastest \(fast.value) m/s (\(fast.place)), a step differs from the one before by at most \(worst.value) mm (\(worst.place)), feet \(feet.value) mm")
        // The end of a dumbbell in a palm that turns is the fastest of all.
        #expect(worst.value < 20)
        #expect(feet.value < 0.001)
    }

    /// What a hand holds stays in it: late arm, lean and breath take it along.
    @Test func weightsStayInTheHands() throws {
        let dress = PlainDress(body: try BodyMesh(.man))
        var off = Worst(), held = 0, leaned = 0.0
        for movement in Movement.all where AnatomyLife(movement).lateRight || AnatomyLife(movement).standing {
            let stage = BodyStage(movement, dress: dress)
            var life = AnatomyLife(movement)
            for _ in 0..<260 {
                life.advance(1 / 30.0)
                let moment = stage.moment(life), places = life.moment { BodySkeleton(movement.pose(atProgress: $0)) }
                if let lean = places.lean { leaned = max(leaned, RigMath.length(lean.apply(SIMD3(0, 1.4, 0)) - SIMD3(0, 1.4, 0))) }
                for s in 0..<2 {
                    let scene = movement.scene(atProgress: s == 1 ? places.rightProgress : places.progress)
                    let plain = BodySkeleton(scene.pose).bones[BodySkeleton.hand(s)], living = moment.skeleton.bones[BodySkeleton.hand(s)]
                    for (i, part) in scene.equipment.enumerated() where [.handle, .weight, .bar].contains(part.kind) {
                        // A bar reaches past the hand, so its ends are far away; only what the fist is round counts.
                        guard (part.solid.start.x < 0) == (s == 1) || part.kind == .bar, RigMath.length(part.solid.start - plain.origin) < 0.3 || part.kind == .bar else { continue }
                        let want = place(part.solid.start, plain), got = place(moment.equipment[i].solid.start, living)
                        off.add(RigMath.length(got - want) * 1000, "\(movement.id) part \(i) hand \(s)")
                        held += 1
                    }
                }
            }
        }
        print("LIFE weights leave the hands by at most \(off.value) mm (\(off.place)), \(held) compared; the lean moves the shoulders by up to \(leaned * 1000) mm")
        #expect(held > 5000)
        #expect(off.value < 1)
        #expect(leaned > 0.003 && leaned < 0.04)
    }

    private func place(_ p: SIMD3<Double>, _ bone: BodySkeleton.Bone) -> SIMD3<Double> {
        let d = p - bone.origin
        let side: SIMD3<Double> = RigMath.cross(bone.up, bone.front)
        return SIMD3((d * side).sum(), (d * bone.up).sum(), (d * bone.front).sum())
    }

    /// From a still picture into movement: the place, the tension and the chest are the same, and the first steps are small. A
    /// pause keeps everything.
    @Test func goesOnFromAStillPicture() {
        for movement in Movement.all {
            for place in [TellingMoment.progress(of: movement), 0, 0.3, 0.7, 1] {
                var life = AnatomyLife(movement)
                life.start(from: place)
                #expect(life.progress == place && life.load == 1 && life.chest == 0, "\(movement.id)")
                var last = life.progress, step = 0.0
                for i in 0..<30 {
                    life.advance(1 / 30.0)
                    let now = life.progress - last
                    #expect(abs(now - step) < 0.012, "\(movement.id) from \(place), picture \(i): \(now) after \(step)")
                    if i == 0 { #expect(abs(now) < 0.002, "\(movement.id) from \(place)") }
                    step = now; last = life.progress
                }
            }
        }
        // A long gap is no jump, and no time is no change.
        var life = AnatomyLife(Movement.all[0])
        for _ in 0..<60 { life.advance(1 / 30.0) }
        let place = life.progress, load = life.load
        life.advance(0); life.advance(-3)
        #expect(life.progress == place && life.load == load)
        life.advance(40)
        #expect(abs(life.progress - place) < 0.15)
    }

    /// Breath, load and the belly reach the look; a still picture has none of it. A small picture has less detail.
    @Test func lifeReachesTheLook() throws {
        let look = AnatomyLook(), movement = try #require(Movement.withID("db-biceps-curl"))
        let scene = BodyScene(movement, look: look, dress: try look.dress(.woman))
        let tokens = BodyColours(body: 0, shade: 0, shorts: 0, top: 0, hair: 0, sock: 0, shoe: 0, sole: 0, main: 1, helping: 2, gear: Array(repeating: 0, count: 9))
        var life = AnatomyLife(movement), chests: [Float] = [], tensions: [Float] = [], matrices: Set<[Float]> = []
        for _ in 0..<200 {
            life.advance(1 / 30.0)
            let picture = Body3DPicture(progress: 0, deep: 0, yaw: 0, pitch: 8, colours: tokens, life: life)
            let moment = scene.moment(picture), numbers = scene.numbers(picture)
            #expect(moment.growth[0] == Float(life.chest) && moment.growth[2] == AnatomyShapes.bulgeValue(short: life.short))
            #expect(numbers[0].z == Float(life.load))
            chests.append(moment.growth[0]); tensions.append(numbers[0].z); matrices.insert(moment.body.matrices)
        }
        #expect(chests.max()! > 0.4 && chests.min()! < -0.3, "\(chests.min()!) to \(chests.max()!)")
        #expect(tensions.max()! > 0.9 && tensions.min()! < 0.7)
        #expect(matrices.count == 200, "it never stands quite still")
        var still = Body3DPicture(progress: 0.5, deep: 0.5, yaw: 0, pitch: 8, colours: tokens)
        #expect(scene.moment(still).growth[0] == 0 && scene.numbers(still)[0] == SIMD4(1.25, 1, 1, 0))
        still.points = 92
        let small = scene.numbers(still)
        #expect(small[0].x < 0.6 && small[0].y == 0 && small[2].x < 0.4)
        still.points = 400
        #expect(scene.numbers(still)[0] == SIMD4(1.25, 1, 1, 0))
        #expect(scene.dress.crop(in: movement) != nil && PlainDress(body: scene.body).crop(in: movement) == nil)
    }
}
