import BodyKit
import CoreGraphics
import Metal
import MotionKit
import QuartzCore
import simd
import SwiftUI
import Testing
import UIKit
@testable import NextSet

/// The 3D bodies with Metal. What has no Metal (a machine without a graphics chip) is a failure here: the simulator of CI has it.
@Suite("3D body", .serialized)
struct Body3DTests {
    /// The compute step gives the points of BodyKit on the processor: every exercise, both bodies, three places of the path.
    /// In the plain look, and a few exercises in the look of the app, whose body has another rest shape and muscles that grow.
    @Test(arguments: BodyMesh.Kind.allCases, [false, true])
    func computeStepMovesTheSkinLikeTheProcessor(person: BodyMesh.Kind, plain: Bool) async throws {
        let look: any BodyLook = plain ? NeutralLook() : AnatomyLook()
        let device = try #require(MTLCreateSystemDefaultDevice())
        let families: [(String, MTLGPUFamily)] = [("apple2", .apple2), ("apple3", .apple3), ("apple5", .apple5), ("apple7", .apple7), ("metal3", .metal3)]
        print("BODY3D device: \(device.name), \(families.filter { device.supportsFamily($0.1) }.map(\.0))")
        var far: Float = 0, place = "", turned: Float = 0, chip: [Double] = [], processor: [Double] = []
        for (number, movement) in Movement.all.enumerated() where plain || number % 6 == 0 {
            let figure = try await BodyWorkshop.shared.figure(movement, person, look: look)
            var poser = figure.scene.stage.poser
            for u in [0, 0.6, 1] {
                let (seconds, points) = try await move(figure, to: u)
                chip.append(seconds)
                let begin = CACurrentMediaTime()
                figure.scene.stage.move(&poser, to: figure.scene.stage.moment(atProgress: u))
                processor.append(CACurrentMediaTime() - begin)
                #expect(points.positions.count == poser.positions.count)
                for (v, p) in poser.positions.enumerated() {
                    let d = distance(p, simd_make_float3(points.positions[v]))
                    // Not a number must not pass as "not larger".
                    if !(d <= far) { far = d; place = "\(movement.id) \(u) point \(v)" }
                }
                // A collapsed point has no direction worth comparing: all its triangles together are smaller than a speck.
                let areas = areas(figure.scene.body, poser.positions)
                for (v, n) in poser.normals.enumerated() where areas[v] > 1e-7 { turned = max(turned, distance(n, simd_make_float3(points.normals[v]))) }
            }
        }
        chip.sort(); processor.sort()
        let times = String(format: "chip %.2f ms, processor %.2f ms", chip[chip.count / 2] * 1000, processor[processor.count / 2] * 1000)
        print("BODY3D compute \(person) \(look.name): largest distance \(far * 1000) mm (\(place)), normals \(turned), middle of \(chip.count) pictures: \(times)")
        #expect(far < 0.00002, "\(far * 1000) mm at \(place)")
        #expect(turned < 0.05, "a normal is turned by \(turned)")
    }

    /// Square metres of the triangles at every point.
    private func areas(_ body: BodyMesh, _ points: [SIMD3<Float>]) -> [Float] {
        var list = [Float](repeating: 0, count: points.count)
        for t in stride(from: 0, to: body.triangles.count, by: 3) {
            let a = Int(body.triangles[t]), b = Int(body.triangles[t + 1]), c = Int(body.triangles[t + 2])
            let area: Float = simd_length(simd_cross(points[b] - points[a], points[c] - points[a])) / 2
            list[a] += area; list[b] += area; list[c] += area
        }
        return list
    }

    private func move(_ figure: Body3DFigure, to u: Double) async throws -> (Double, Body3DFigure.Points) {
        try await withCheckedThrowingContinuation { done in
            do {
                let started = try figure.draw(Body3DPicture(progress: u, deep: u, yaw: 0, pitch: 8, colours: VisualColors().body3D), into: nil) { result, points in
                    done.resume(with: result.map { ($0, points!) })
                }
                if !started { done.resume(throwing: Body3DError("busy")) }
            } catch { done.resume(throwing: error) }
        }
    }

    /// Colours come out as the tokens, the page shines through, the picture is not empty, and both ways of moving the skin give
    /// the same picture.
    @Test func picturesAreRight() async throws {
        let movement = try #require(Movement.withID("chest-press-machine")), colours = VisualColors(workout: .red)
        let figure = try await BodyWorkshop.shared.figure(movement, .man, look: NeutralLook())
        var picture = Body3DPicture(progress: 0.5, deep: 0.5, yaw: 30, pitch: 9, colours: colours.body3D)
        let clear = try pixels(await BodyStills.image(figure, picture, width: 300, height: 400))
        #expect(clear[0] == Pixel(red: 0, green: 0, blue: 0, opacity: 0), "the corner is transparent")
        let full: Int = clear.count { $0.opacity == 255 }
        #expect(full > 12_000 && full < 96_000, "\(full) of 120000 pixels are full")
        let wrong: Int = clear.count { $0.red > $0.opacity || $0.green > $0.opacity || $0.blue > $0.opacity }
        #expect(wrong == 0, "no pixel has more colour than opacity")
        let red: Int = clear.count { $0.red > 130 && $0.green < 70 && $0.opacity == 255 }
        #expect(red > 500, "\(red) red pixels: the working muscles")

        picture.page = 0xFDFBF9
        let page = try pixels(await BodyStills.image(figure, picture, width: 300, height: 400))
        #expect(page[0] == Pixel(red: 0xFD, green: 0xFB, blue: 0xF9, opacity: 0xFF), "the page colour is exact")

        let second = try await BodyWorkshop.shared.figure(movement, .man, look: NeutralLook(), skin: .cpu)
        let other = try pixels(await BodyStills.image(second, picture, width: 300, height: 400))
        var different = 0
        for (a, b) in zip(page, other) where a.isFar(from: b) { different += 1 }
        print("BODY3D processor against chip: \(different) of \(page.count) pixels differ by more than 6 steps")
        #expect(different < page.count / 500)
        #expect(try await BodyStills.png(BodyStills.Request(movementID: movement.id)).count > 1000)
        await #expect(throws: Body3DError.self) { try await BodyStills.image(BodyStills.Request(movementID: "nothing")) }
    }

    private struct Pixel: Equatable {
        var red, green, blue, opacity: UInt8
        func isFar(from other: Pixel) -> Bool {
            func gap(_ a: UInt8, _ b: UInt8) -> Int { abs(Int(a) - Int(b)) }
            return max(gap(red, other.red), gap(green, other.green), gap(blue, other.blue)) > 6
        }
    }

    private func pixels(_ picture: UIImage) throws -> [Pixel] {
        let image = try #require(picture.cgImage)
        #expect(image.colorSpace?.name == CGColorSpace.sRGB)
        let data = try #require(image.dataProvider?.data as Data?)
        let bytes = [UInt8](data)
        var list: [Pixel] = []
        list.reserveCapacity(bytes.count / 4)
        for i in stride(from: 0, to: bytes.count, by: 4) { list.append(Pixel(red: bytes[i + 2], green: bytes[i + 1], blue: bytes[i], opacity: bytes[i + 3])) }
        return list
    }

    /// As far as a simulator can tell: it draws with the graphics chip of a Mac.
    @Test func timesAndMemory() async throws {
        let movement = try #require(Movement.withID("barbell-back-squat"))
        let first = CACurrentMediaTime()
        _ = try BodyEngine(NeutralLook())
        print("BODY3D compiling the shader and its pipelines: \((CACurrentMediaTime() - first) * 1000) ms")
        let before = BodyMeter.footprint, begin = CACurrentMediaTime()
        let figure = try await BodyWorkshop.shared.figure(movement, .woman, look: NeutralLook())
        let load = CACurrentMediaTime() - begin
        let targets = try BodyTargets(figure.engine, width: 1206, height: 1200)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: BodyEngine.colour, width: 1206, height: 1200, mipmapped: false)
        d.usage = .renderTarget
        let texture = try #require(figure.engine.device.makeTexture(descriptor: d))
        var chip: [Double] = [], processor: [Double] = []
        for i in 0..<60 {
            let u = Double(i) / 59, start = CACurrentMediaTime()
            let seconds: Double = try await withCheckedThrowingContinuation { done in
                do {
                    try figure.draw(Body3DPicture(progress: u, deep: u, yaw: 43, pitch: 8, colours: VisualColors().body3D), into: (texture, targets)) { result, _ in done.resume(with: result) }
                    processor.append(CACurrentMediaTime() - start)
                } catch { done.resume(throwing: error) }
            }
            chip.append(seconds)
        }
        chip.sort(); processor.sort()
        func ms(_ seconds: Double) -> String { String(format: "%.2f ms", seconds * 1000) }
        let metal = String(format: "%.1f MB", Double(figure.engine.device.currentAllocatedSize) / 1_048_576)
        let app = String(format: "%.1f -> %.1f MB", before, BodyMeter.footprint)
        print("BODY3D 1206 x 1200: load \(ms(load)), chip \(ms(chip[30])), slowest \(ms(chip[59])), processor \(ms(processor[30])), Metal \(metal), app \(app)")
        #expect(processor[30] < 0.1)
    }

    /// A still picture shows the telling moment; the lift goes on from there, and a pause keeps the moment.
    @Test @MainActor func liftGoesOnFromTheStillPicture() async throws {
        let movement = try #require(Movement.withID("barbell-back-squat"))
        let figure = try await BodyWorkshop.shared.figure(movement, .man)
        let telling: Double = TellingMoment.progress(of: movement)
        var state = BodySurfaceState(runs: false, place: telling, home: BodyCamera(yaw: 0, pitch: 8), touch: .none, colours: VisualColors(), reduceMotion: true, isShown: true, measures: false)
        let surface = BodySurface(figure, state)
        #expect(surface.place == telling)
        state.runs = true
        state.place = nil
        surface.apply(state)
        #expect(surface.place == nil)
        #expect(abs(surface.life.progress - telling) < 0.001)
        state.runs = false
        surface.apply(state)
        #expect(surface.place == nil, "a pause keeps the moment")
        #expect(abs(surface.life.progress - telling) < 0.001)
        #expect(figure.close(points: 54, yaw: 20, pitch: 8) != nil, "small pictures come close")
    }

    /// The longest gap counts after the first second, and never the time it stood still.
    @Test func slowestPictureIsAGapWhileItMoves() {
        var meter = BodyMeter()
        meter.drew(processor: 0.001, after: nil, now: 10)
        meter.drew(processor: 0.001, after: 0.4, now: 10.4)
        #expect(meter.slowest == 0, "getting ready does not count")
        meter.drew(processor: 0.001, after: 0.05, now: 12)
        meter.drew(processor: 0.001, after: 0.033, now: 12.033)
        #expect(meter.slowest == 0.05)
        meter.drew(processor: 0.001, after: nil, now: 90)
        #expect(meter.slowest == 0.05, "a pause is no slow picture")
        #expect(BodyPace.mustRest(.critical) && !BodyPace.mustRest(.serious))
    }

    /// The trial: off at first, kept in the settings, and the launch argument wins.
    @Test func trialSwitch() throws {
        #expect(Body3DTrial.options(argument: nil, inWorkouts: false, woman: true) == nil)
        #expect(Body3DTrial.options(argument: nil, inWorkouts: true, woman: true)?.person == .woman)
        #expect(Body3DTrial.options(argument: nil, inWorkouts: true, woman: false)?.person == .man)
        #expect(Body3DTrial.options(argument: Body3DOptions("broken"), inWorkouts: false, woman: false)?.isBroken == true)
    }

    /// The words of the readout, in both languages; what the phone does not tell is a dash.
    @Test func trialReadout() {
        var notes = Body3DNotes()
        #expect(notes.lines(in: .english).filter { $0.value == "–" }.map(\.id) == ["pictures", "slowest", "chip", "memory", "battery", "batteryAtStart"])
        notes.take(BodyReading(pictures: 29.6, wanted: 30, processor: 2, chip: 3.24, slowest: 51.2, metal: 90, app: 181.4))
        notes.take(BodyReading(pictures: 30, wanted: 30, processor: 2, chip: 3.24, slowest: 0, metal: 90, app: 181.4))
        // A pause before the screenshot keeps the number.
        notes.take(BodyReading(pictures: 0.4, wanted: 0, processor: 2, chip: 3.24, slowest: 0, metal: 90, app: 181.4))
        notes.battery = 0.81; notes.batteryAtStart = 0.84; notes.heat = .fair; notes.moved = 725
        func plain(_ text: String) -> String { text.filter { $0 != "\u{2066}" && $0 != "\u{2069}" } }
        let values = notes.lines(in: .english).map { plain($0.value) }
        #expect(values == ["30 of 30", "51 ms", "3.2 ms", "181 MB", "A little warm", "81%", "84%", "12:05"])
        let hebrew = notes.lines(in: .hebrew)
        #expect(hebrew.map(\.title) != notes.lines(in: .english).map(\.title))
        #expect(plain(hebrew[4].value) == "קצת חם")
    }

    /// A fourth picture is refused, never waited for.
    @Test func onlyThreePicturesAreOnTheirWay() async throws {
        let figure = try await BodyWorkshop.shared.figure(Movement.all[0], .man, look: NeutralLook())
        let picture = Body3DPicture(progress: 0.2, deep: 0.2, yaw: 0, pitch: 8, colours: VisualColors().body3D)
        var drawn = 0
        for _ in 0..<40 {
            if try figure.draw(picture, into: nil, finished: { _, _ in }) { drawn += 1 }
        }
        #expect(drawn >= Body3DFigure.onTheirWay && drawn <= 40)
        try await Task.sleep(for: .seconds(1))
        #expect(try figure.draw(picture, into: nil, finished: { _, _ in }), "the room is free again")
    }

    /// A look whose file or shader is broken ends in an error, and with it in today's figure. What works goes on working.
    @Test func brokenLooksAreRefused() async throws {
        struct NoFile: BodyLook {
            let name = "no file", shader = BodyShaders.neutral, fragment = "neutralBody"
            func light(dark: Bool) -> BodyLight { NeutralLook().light(dark: dark) }
            func dress(_ person: BodyMesh.Kind) throws -> any BodyDress { PlainDress(body: try BodyMesh(data: Data([1, 2, 3]))) }
        }
        struct NoShader: BodyLook {
            let name = "no shader", shader = "this is no Metal", fragment = "nothing"
            func light(dark: Bool) -> BodyLight { NeutralLook().light(dark: dark) }
        }
        let movement = Movement.all[0]
        await #expect(throws: BodyFileError.self) { try await BodyWorkshop.shared.figure(movement, .man, look: NoFile()) }
        await #expect(throws: (any Error).self) { try await BodyWorkshop.shared.figure(movement, .man, look: NoShader()) }
        _ = try await BodyWorkshop.shared.figure(movement, .man)
    }

    /// The camera of the look is the first one, and a finger that turns sideways does not tilt it.
    @Test func lowCamerasStayLow() throws {
        let movement = try #require(Movement.withID("seated-leg-curl")), view = AnatomyLook().view(of: movement)
        #expect(view.pitch == -5)
        var camera = BodyCamera(yaw: view.yaw, pitch: view.pitch)
        camera.turn(yaw: 10)
        #expect(camera.pitch == -5)
    }

    @Test func cameraStaysInItsLimits() {
        var camera = BodyCamera(yaw: 350, pitch: 8)
        camera.turn(yaw: 30, pitch: 100)
        #expect(camera.yaw == 20 && camera.pitch == 50)
        camera.zoom(by: 100)
        #expect(camera.zoom == 3.2)
        camera.zoom(by: .nan); camera.zoom(by: 0); camera.zoom(by: 0.0001)
        #expect(camera.zoom == 0.85)
        #expect(BodyPace.pictures(turning: false, saving: false) == 30 && BodyPace.pictures(turning: true, saving: false) == 60)
        #expect(BodyPace.pictures(turning: false, saving: true) < 30 && BodyPace.pictures(turning: true, saving: true) < 60)
    }

    @Test func settingsAreRead() {
        let o = Body3DOptions("exercise=barbell-back-squat, person=woman,moment=0.5,angle=-30,colour=blue,dark,touch=free,skin=cpu,stats,nonsense=4,zoom=nan")
        #expect(o.exercise == "barbell-back-squat")
        #expect(o.person == .woman)
        #expect(o.moment == 0.5)
        #expect(o.angle == -30)
        #expect(o.colour == WorkoutColors.blue)
        #expect(o.isDark)
        #expect(o.touch == .free)
        #expect(o.skin == .cpu)
        #expect(o.measures)
        #expect(!o.isBroken)
        #expect(o.look.name == "anatomy")
        #expect(Body3DOptions("look=neutral").look.name == "neutral")
        #expect(o.zoom == 1)
        #expect(Body3DOptions("exercise=none,moment=7").exercise == nil)
        #expect(Body3DOptions("moment=7").moment == 1)
        #expect(LaunchOptions(arguments: ["NextSet"], environment: [:]).body3D == nil)
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d"], environment: [:]).body3D == Body3DOptions())
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d", "-uiTesting"], environment: [:]).body3D == Body3DOptions())
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d", "person=woman"], environment: [:]).body3D?.person == .woman)
    }

    /// The colours are tokens, in light and dark.
    @Test func coloursAreTokens() {
        let light = VisualColors(workout: .blue).body3D, dark = VisualColors(dark: true, workout: .blue).body3D
        #expect(light.main == WorkoutColors.blue.musclePair.light.value)
        #expect(dark.helping == WorkoutColors.blue.helperPair.dark.value)
        #expect(light.shorts == Neutrals.Person.cloth.light.value)
        #expect(light.gear.count == GearMesh.kinds.count)
        // Only yellow has a second tone.
        #expect(light.glow == nil && VisualColors(workout: .plain).body3D.glow == nil)
        #expect(VisualColors(workout: .yellow).body3D.glow == WorkoutColors.yellow.platePair.light.value)
        #expect(VisualColors(dark: true, workout: .yellow).body3D.glow == WorkoutColors.yellow.platePair.dark.value)
    }
}
