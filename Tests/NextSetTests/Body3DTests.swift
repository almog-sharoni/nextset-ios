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
    @Test(arguments: BodyMesh.Kind.allCases)
    func computeStepMovesTheSkinLikeTheProcessor(person: BodyMesh.Kind) async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        print("BODY3D device: \(device.name), apple3 \(device.supportsFamily(.apple3)), apple5 \(device.supportsFamily(.apple5)), metal3 \(device.supportsFamily(.metal3)), 4 samples \(device.supportsTextureSampleCount(4))")
        var far: Float = 0, place = "", turned: Float = 0, chip: [Double] = [], processor: [Double] = []
        for movement in Movement.all {
            let figure = try await BodyWorkshop.shared.figure(movement, person)
            var poser = figure.scene.stage.poser
            for u in [0, 0.6, 1] {
                let (seconds, points) = try await move(figure, to: u)
                chip.append(seconds)
                let begin = CACurrentMediaTime()
                poser.pose(figure.scene.stage.moment(atProgress: u).body)
                processor.append(CACurrentMediaTime() - begin)
                #expect(points.positions.count == poser.positions.count)
                for (v, p) in poser.positions.enumerated() {
                    let d = distance(p, simd_make_float3(points.positions[v]))
                    // Not a number must not pass as "not larger".
                    if !(d <= far) { far = d; place = "\(movement.id) \(u) point \(v)" }
                    // A collapsed point has no direction worth comparing.
                    let n = poser.normals[v], m = simd_make_float3(points.normals[v])
                    if length(n) > 0.5, length(m) > 0.5 { turned = max(turned, distance(n, m)) }
                }
            }
        }
        chip.sort(); processor.sort()
        print("BODY3D compute \(person): largest distance \(far * 1000) mm (\(place)), normals \(turned); middle time chip \(chip[chip.count / 2] * 1000) ms, processor \(processor[processor.count / 2] * 1000) ms, \(chip.count) pictures")
        #expect(far < 0.00002, "\(far * 1000) mm at \(place)")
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
        let figure = try await BodyWorkshop.shared.figure(movement, .man)
        var picture = Body3DPicture(progress: 0.5, deep: 0.5, yaw: 30, pitch: 9, colours: colours.body3D)
        let clear = try pixels(await BodyStills.image(figure, picture, width: 300, height: 400))
        #expect(clear[0] == 0 && clear[3] == 0, "the corner is transparent")
        let full = stride(from: 3, to: clear.count, by: 4).count { clear[$0] == 255 }
        #expect(full > 300 * 400 / 10 && full < 300 * 400 * 8 / 10, "\(full) full pixels")
        // No pixel has more colour than opacity: premultiplied.
        #expect(stride(from: 0, to: clear.count, by: 4).allSatisfy { clear[$0] <= clear[$0 + 3] && clear[$0 + 1] <= clear[$0 + 3] && clear[$0 + 2] <= clear[$0 + 3] })
        // Red muscles are there.
        #expect(stride(from: 0, to: clear.count, by: 4).count { clear[$0] > 150 && clear[$0 + 1] < 80 && clear[$0 + 3] == 255 } > 500)

        picture.page = 0xFDFBF9
        let page = try pixels(await BodyStills.image(figure, picture, width: 300, height: 400))
        #expect(Array(page[0..<4]) == [0xFD, 0xFB, 0xF9, 0xFF], "the page colour is exact: \(page[0..<4])")

        let other = try pixels(await BodyStills.image(try await BodyWorkshop.shared.figure(movement, .man, skin: .cpu), picture, width: 300, height: 400))
        let different = zip(page, other).count { abs(Int($0) - Int($1)) > 6 }
        print("BODY3D processor against chip: \(different) of \(page.count) bytes differ by more than 6")
        #expect(different < page.count / 1000)
        #expect(try await BodyStills.png(BodyStills.Request(movementID: movement.id)).count > 1000)
        await #expect(throws: Body3DError.self) { try await BodyStills.image(BodyStills.Request(movementID: "nothing")) }
    }

    /// Bytes red, green, blue, opacity.
    private func pixels(_ picture: UIImage) throws -> [UInt8] {
        let image = try #require(picture.cgImage)
        #expect(image.colorSpace?.name == CGColorSpace.sRGB)
        let data = try #require(image.dataProvider?.data as Data?), bytes = [UInt8](data)
        return stride(from: 0, to: bytes.count, by: 4).flatMap { [bytes[$0 + 2], bytes[$0 + 1], bytes[$0], bytes[$0 + 3]] }
    }

    /// As far as a simulator can tell: it draws with the graphics chip of a Mac.
    @Test func timesAndMemory() async throws {
        let movement = try #require(Movement.withID("barbell-back-squat"))
        let before = BodyMeter.footprint, begin = CACurrentMediaTime()
        let figure = try await BodyWorkshop.shared.figure(movement, .woman)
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
        print("BODY3D 1206 x 1200: load \(load * 1000) ms, chip \(chip[30] * 1000) ms (slowest \(chip[59] * 1000)), processor \(processor[30] * 1000) ms; Metal \(Double(figure.engine.device.currentAllocatedSize) / 1_048_576) MB, app \(before) -> \(BodyMeter.footprint) MB")
        #expect(processor[30] < 0.1)
    }

    /// A fourth picture is refused, never waited for.
    @Test func onlyThreePicturesAreOnTheirWay() async throws {
        let figure = try await BodyWorkshop.shared.figure(Movement.all[0], .man)
        let picture = Body3DPicture(progress: 0.2, deep: 0.2, yaw: 0, pitch: 8, colours: VisualColors().body3D)
        var drawn = 0
        for _ in 0..<40 {
            if try figure.draw(picture, into: nil, finished: { _, _ in }) { drawn += 1 }
        }
        #expect(drawn >= Body3DFigure.onTheirWay && drawn <= 40)
        try await Task.sleep(for: .seconds(1))
        #expect(try figure.draw(picture, into: nil, finished: { _, _ in }), "the room is free again")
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
        #expect(o.exercise == "barbell-back-squat" && o.person == .woman && o.moment == 0.5 && o.angle == -30 && o.colour == .blue && o.isDark)
        #expect(o.touch == .free && o.skin == .cpu && o.measures && !o.isBroken && o.zoom == 1)
        #expect(Body3DOptions("exercise=none,moment=7").exercise == nil && Body3DOptions("moment=7").moment == 1)
        #expect(LaunchOptions(arguments: ["NextSet"], environment: [:]).body3D == nil)
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d"], environment: [:]).body3D == Body3DOptions())
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d", "-uiTesting"], environment: [:]).body3D == Body3DOptions())
        #expect(LaunchOptions(arguments: ["NextSet", "-body3d", "person=woman"], environment: [:]).body3D?.person == .woman)
    }

    /// The colours are tokens, in light and dark.
    @Test func coloursAreTokens() {
        let light = VisualColors(workout: .blue).body3D, dark = VisualColors(dark: true, workout: .blue).body3D
        #expect(light.main == WorkoutColors.blue.musclePair.light.value && dark.helping == WorkoutColors.blue.helperPair.dark.value)
        #expect(light.shorts == Neutrals.Person.cloth.light.value && light.gear.count == GearMesh.kinds.count)
    }
}
