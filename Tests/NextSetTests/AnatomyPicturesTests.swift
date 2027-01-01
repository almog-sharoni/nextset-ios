import BodyKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
import MotionKit
import QuartzCore
import UIKit
import XCTest
@testable import NextSet

/// The look of the 3D bodies, drawn by Metal, against the ten pictures of the page it was designed on. The list says what they
/// show: same camera, moment, body and colours. `scripts/anatomy-pictures.py` does the same on Linux.
///
/// XCTest and not Swift Testing, because these attachments stay also when a test passes. Each shows the page, the app, and four
/// times the difference; `CI_UI_JOB_PATTERN="iOS build" scripts/ci-screenshots.sh <branch>` fetches them.
final class AnatomyPicturesTests: XCTestCase {
    /// How much further from the page than the list says (`near.metal`) a picture may be: steps of 255, the largest of red, green
    /// and blue, as a mean over all pixels. Small on purpose: without the muscle bellies or the tension, pictures are only 0.1 to
    /// 0.5 further away. After a wanted change of the look or of a pose, write the printed numbers into the list.
    private static let margin = 0.1

    private struct Entry: Decodable {
        struct Near: Decodable { var metal: Double }
        var near: Near
        var file, movement, body, theme, page, main, helping: String
        var glow: String?
        var width, height: Int
        var place, yaw, pitch: Double
        var at: [Double]?
        var size: Double?
    }

    private func resource(_ name: String) throws -> URL {
        let parts = name.split(separator: ".").map(String.init)
        return try XCTUnwrap(Bundle(for: Self.self).url(forResource: parts[0], withExtension: parts[1]), "\(name) is not in the test bundle")
    }

    private func colour(_ text: String) -> UInt32 { UInt32(text.dropFirst(), radix: 16) ?? 0 }

    private func picture(_ q: Entry) -> Body3DPicture {
        // Only the working colours are the app's; a tone that the look forgets to set would be black.
        let none = [UInt32](repeating: 0, count: GearMesh.kinds.count)
        let tokens = BodyColours(body: 0, shade: 0, shorts: 0, top: 0, hair: 0, sock: 0, shoe: 0, sole: 0, main: colour(q.main), helping: colour(q.helping),
                                 glow: q.glow.map(colour), gear: none)
        var picture = Body3DPicture(progress: q.place, deep: q.place, yaw: q.yaw, pitch: q.pitch, dark: q.theme == "dark", colours: tokens, page: colour(q.page), hasEdge: true)
        if let at = q.at, let size = q.size { picture.shot = BodyFraming.Shot(at: SIMD3<Double>(at[0], at[1], at[2]), size: size) }
        return picture
    }

    /// The colours of the list are the tokens of a workout: what is compared here is what the app shows.
    private func isOfTheApp(_ q: Entry) -> Bool {
        let workouts: [WorkoutColors] = [.red, .blue, .yellow, .green]
        for workout in workouts {
            let tokens = VisualColors(dark: q.theme == "dark", workout: workout).body3D
            if tokens.main == colour(q.main), tokens.helping == colour(q.helping), tokens.glow == q.glow.map(colour) { return true }
        }
        return false
    }

    func testTenPicturesLookLikeThePage() async throws {
        let list = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: resource("anatomy-pictures.json")))
        XCTAssertEqual(list.count, 10)
        for q in list {
            let movement = try XCTUnwrap(Movement.withID(q.movement))
            let figure = try await BodyWorkshop.shared.figure(movement, q.body == "woman" ? .woman : .man)
            XCTAssertTrue(isOfTheApp(q), "\(q.file): no workout of the app has these colours")
            let drawn = try await BodyStills.image(figure, picture(q), width: q.width, height: q.height)
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(resource(q.file) as CFURL, nil))
            let want = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let a = try bytes(want), b = try bytes(XCTUnwrap(drawn.cgImage))
            XCTAssertEqual(a.count, b.count)
            let result = compare(a, b)
            let name = String(q.file.dropLast(4))
            print(String(format: "ANATOMY %@: mean %.2f of 255, over 24: %.2f %%, red %+.2f green %+.2f blue %+.2f", name, result.mean, result.far * 100,
                         result.tone.x, result.tone.y, result.tone.z))
            let sheet = try XCTAttachment(data: side(a, b, width: q.width, height: q.height), uniformTypeIdentifier: "public.jpeg")
            sheet.name = "anatomy-\(name).jpg"
            sheet.lifetime = .keepAlways
            add(sheet)
            XCTAssertLessThan(result.mean, q.near.metal + Self.margin, name)
        }
    }

    /// On a page the picture is clear and its frame cannot be seen; the page of the look cuts the shade there. In the first picture a
    /// long shadow crosses the right edge.
    func testClearPictureHasNoFrame() async throws {
        let list = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: resource("anatomy-pictures.json"))), q = list[0]
        let figure = try await BodyWorkshop.shared.figure(XCTUnwrap(Movement.withID(q.movement)), .man)
        var strongest: [Int] = []
        for hasEdge in [true, false] {
            var clear = picture(q)
            clear.page = nil
            clear.hasEdge = hasEdge
            let image = try await BodyStills.image(figure, clear, width: q.width, height: q.height)
            let all = try bytes(XCTUnwrap(image.cgImage))
            var most = 0
            for y in 0..<q.height {
                let last: Int = (y + 1) * q.width - 1
                most = max(most, Int(all[last * 4 + 3]))
            }
            strongest.append(most)
        }
        print("ANATOMY opacity at the right edge: \(strongest[0]) cut, \(strongest[1]) as in the app, of 255")
        XCTAssertGreaterThan(strongest[0], 10)
        XCTAssertLessThanOrEqual(strongest[1], 1)
    }

    /// As far as a simulator can tell: it draws with the graphics chip of a Mac, and reads files from its disk. It gives no time of
    /// the chip that means anything and counts no memory of Metal, so the time is that from the call to the finished picture, and
    /// the memory is worked out from the sizes of the pictures.
    func testLoadingAndTimes() async throws {
        let movement = try XCTUnwrap(Movement.withID("barbell-back-squat")), look = AnatomyLook()
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        func megabytes(_ bytes: Int) -> Double { Double(bytes) / 1_048_576 }
        let families: [(String, MTLGPUFamily)] = [("apple2", .apple2), ("apple5", .apple5), ("apple7", .apple7), ("apple9", .apple9), ("metal3", .metal3)]
        print("ANATOMY device: \(device.name), \(families.filter { device.supportsFamily($0.1) }.map { $0.0 })")
        for person in BodyMesh.Kind.allCases {
            // Everything new, nothing of the workshop.
            let start = CACurrentMediaTime(), before: Double = BodyMeter.footprint
            let engine = try BodyEngine(look)
            let compiled = CACurrentMediaTime()
            let outfit = try BodyOutfit(engine, person)
            let read = CACurrentMediaTime()
            let figure = try Body3DFigure(outfit, movement)
            let ready = CACurrentMediaTime()
            let width = 1206, height = 1200
            let targets = try BodyTargets(engine, width: width, height: height)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: BodyEngine.colour, width: width, height: height, mipmapped: false)
            d.usage = .renderTarget
            d.storageMode = .private
            let texture = try XCTUnwrap(engine.device.makeTexture(descriptor: d))
            var whole: [Double] = [], processor: [Double] = []
            for i in 0..<60 {
                let u = Double(i) / 59, view = look.view(of: movement), begin = CACurrentMediaTime()
                let picture = Body3DPicture(progress: u, deep: u, yaw: view.yaw, pitch: view.pitch, colours: VisualColors(workout: .blue).body3D)
                let _: Double = try await withCheckedThrowingContinuation { done in
                    do {
                        let started = try figure.draw(picture, into: (texture, targets)) { result, _ in done.resume(with: result) }
                        if started { processor.append(CACurrentMediaTime() - begin) } else { done.resume(throwing: Body3DError("busy")) }
                    } catch { done.resume(throwing: error) }
                }
                whole.append(CACurrentMediaTime() - begin)
            }
            let first = whole[0]
            whole.sort(); processor.sort()
            func ms(_ seconds: Double) -> String { String(format: "%.1f ms", seconds * 1000) }
            let app: Double = BodyMeter.footprint
            var pictures = 0
            for t in outfit.pictures {
                let bytes: Int = t.width * t.height * (t.pixelFormat == .r8Unorm ? 1 : 4)
                // All smaller copies together are a third.
                pictures += t.mipmapLevelCount > 1 ? bytes * 4 / 3 : bytes
            }
            print("ANATOMY \(person) load: shaders \(ms(compiled - start)), files and textures \(ms(read - compiled)), exercise \(ms(ready - read))")
            print("ANATOMY \(person) \(width) x \(height): whole picture \(ms(whole[30])), first \(ms(first)), slowest \(ms(whole[59])), of it the processor \(ms(processor[30]))")
            print(String(format: "ANATOMY \(person) memory: pictures %.1f MB by their sizes, app without Metal %.1f -> %.1f MB", megabytes(pictures), before, app))
            XCTAssertLessThan(processor[30], 0.1)
        }
    }

    // MARK: Pictures as bytes

    /// Red, green, blue, opacity, without a change of colour space.
    private func bytes(_ image: CGImage) throws -> [UInt8] {
        let space = try XCTUnwrap(image.colorSpace), width = image.width, height = image.height
        XCTAssertEqual(space.model, .rgb)
        var out = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = out.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        XCTAssertTrue(drawn)
        return out
    }

    /// Plain loops over raw bytes: this is half a million pixels ten times, not optimised.
    private func compare(_ a: [UInt8], _ b: [UInt8]) -> (mean: Double, far: Double, tone: SIMD3<Double>) {
        var sum = 0, far = 0, red = 0, green = 0, blue = 0
        let count = min(a.count, b.count)
        a.withUnsafeBufferPointer { p in
            b.withUnsafeBufferPointer { q in
                var i = 0
                while i < count {
                    let x = Int(q[i]) - Int(p[i]), y = Int(q[i + 1]) - Int(p[i + 1]), z = Int(q[i + 2]) - Int(p[i + 2])
                    i += 4
                    if x == 0, y == 0, z == 0 { continue }
                    red += x; green += y; blue += z
                    let worst = max(abs(x), abs(y), abs(z))
                    sum += worst
                    if worst > 24 { far += 1 }
                }
            }
        }
        let n = Double(max(count / 4, 1))
        return (Double(sum) / n, Double(far) / n, SIMD3<Double>(Double(red) / n, Double(green) / n, Double(blue) / n))
    }

    /// The page, the app, and four times the difference, side by side.
    private func side(_ a: [UInt8], _ b: [UInt8], width: Int, height: Int) throws -> Data {
        var out = [UInt8](repeating: 255, count: width * 3 * height * 4)
        let row = width * 4
        out.withUnsafeMutableBytes { to in
            a.withUnsafeBytes { p in
                b.withUnsafeBytes { q in
                    for y in 0..<height {
                        let from = y * row, line = y * row * 3
                        to.baseAddress!.advanced(by: line).copyMemory(from: p.baseAddress!.advanced(by: from), byteCount: row)
                        to.baseAddress!.advanced(by: line + row).copyMemory(from: q.baseAddress!.advanced(by: from), byteCount: row)
                        var i = 0
                        while i < row {
                            let d: Int = abs(Int(p[from + i]) - Int(q[from + i])) * 4
                            to[line + row * 2 + i] = UInt8(min(d, 255))
                            i += 1
                        }
                    }
                }
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: Data(out) as CFData)), space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try XCTUnwrap(CGImage(width: width * 3, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 12, space: space,
                                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil,
                                          shouldInterpolate: false, intent: .defaultIntent))
        return try XCTUnwrap(UIImage(cgImage: image).jpegData(compressionQuality: 0.8))
    }
}
