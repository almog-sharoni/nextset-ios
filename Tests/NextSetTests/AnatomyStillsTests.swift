import BodyKit
import Metal
import MotionKit
import UIKit
import XCTest
@testable import NextSet

/// Every exercise with the man and the woman, light and dark, as the still picture the app shows in a list: 148 pictures on contact
/// sheets that stay with the test. `CI_UI_JOB_PATTERN="iOS build" scripts/ci-screenshots.sh <branch>` fetches them.
final class AnatomyStillsTests: XCTestCase {
    private static let size = CGSize(width: 312, height: 368)
    private static let columns = 6, rows = 4
    private static let workouts: [(colours: WorkoutColors, name: String)] = [(.red, "red"), (.blue, "blue"), (.yellow, "yellow"), (.green, "green")]

    private struct Still { let name: String, image: UIImage }

    func testEveryExerciseInLight() async throws { try await sheets(dark: false) }
    func testEveryExerciseInDark() async throws { try await sheets(dark: true) }

    private func sheets(dark: Bool) async throws {
        let page: UInt32 = dark ? 0x0B0D11 : 0xFFFFFF
        var stills: [Still] = []
        for person in BodyMesh.Kind.allCases {
            for (number, movement) in Movement.all.enumerated() {
                let workout = Self.workouts[number % Self.workouts.count], colours = VisualColors(dark: dark, workout: workout.colours)
                let request = BodyStills.Request(movementID: movement.id, person: person, width: Self.size.width, height: Self.size.height, scale: 2, colours: colours, page: page)
                let image = try await BodyStills.image(request)
                let name = "\(movement.id) \(person == .man ? "man" : "woman")"
                try check(image, name, page: page, main: colours.body3D.main)
                stills.append(Still(name: name, image: image))
            }
        }
        XCTAssertEqual(stills.count, Movement.all.count * 2)
        let perSheet = Self.columns * Self.rows
        for (number, first) in stride(from: 0, to: stills.count, by: perSheet).enumerated() {
            let part = Array(stills[first..<min(first + perSheet, stills.count)])
            let sheet = XCTAttachment(data: draw(part, dark: dark), uniformTypeIdentifier: "public.jpeg")
            sheet.name = "stills-\(dark ? "dark" : "light")-\(number + 1).jpg"
            sheet.lifetime = .keepAlways
            add(sheet)
        }
    }

    /// The page is the page, somebody stands on it, and the working muscle is seen in its colour.
    private func check(_ image: UIImage, _ name: String, page: UInt32, main: UInt32) throws {
        let picture = try XCTUnwrap(image.cgImage), data = try XCTUnwrap(picture.dataProvider?.data as Data?)
        func part(_ colour: UInt32, _ shift: UInt32) -> Int { Int(colour >> shift & 0xFF) }
        // Blue, green, red in memory.
        let back = [part(page, 0), part(page, 8), part(page, 16)], want = [Double(part(main, 0)), Double(part(main, 8)), Double(part(main, 16))]
        let strong: Double = (want[0] * want[0] + want[1] * want[1] + want[2] * want[2]).squareRoot()
        var drawn = 0, working = 0
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            XCTAssertEqual([Int(bytes[0]), Int(bytes[1]), Int(bytes[2])], back, "\(name): the corner is the page")
            var i = 0
            while i < bytes.count {
                let b = Int(bytes[i]), g = Int(bytes[i + 1]), r = Int(bytes[i + 2])
                i += 4
                if abs(b - back[0]) + abs(g - back[1]) + abs(r - back[2]) < 24 { continue }
                drawn += 1
                // The same hue, whatever the light: nearly the same direction, and no grey.
                let low: Int = min(b, g, r), high: Int = max(b, g, r)
                if high - low < 60 { continue }
                let x = Double(b), y = Double(g), z = Double(r)
                let along: Double = x * want[0] + y * want[1] + z * want[2]
                let length: Double = (x * x + y * y + z * z).squareRoot()
                if along / (length * strong) > 0.96 { working += 1 }
            }
        }
        let all = picture.width * picture.height
        XCTAssertGreaterThan(drawn, all / 12, "\(name): the picture is nearly empty")
        XCTAssertLessThan(drawn, all * 9 / 10, "\(name): the picture is full")
        XCTAssertGreaterThan(working, all / 1000, "\(name): the working muscle is not seen")
        print("STILLS \(name): \(drawn * 100 / all) % drawn, working muscle \(working * 1000 / all) of 1000")
    }

    private func draw(_ stills: [Still], dark: Bool) -> Data {
        let cell = Self.size, whole = CGSize(width: cell.width * CGFloat(Self.columns), height: cell.height * CGFloat(Self.rows))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: whole, format: format).jpegData(withCompressionQuality: 0.72) { context in
            (dark ? UIColor.black : UIColor.white).setFill()
            context.fill(CGRect(origin: .zero, size: whole))
            context.cgContext.interpolationQuality = .high
            let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: dark ? UIColor.white : UIColor.black]
            for (i, still) in stills.enumerated() {
                let corner = CGPoint(x: CGFloat(i % Self.columns) * cell.width, y: CGFloat(i / Self.columns) * cell.height)
                still.image.draw(in: CGRect(origin: corner, size: cell))
                (still.name as NSString).draw(at: CGPoint(x: corner.x + 4, y: corner.y + 2), withAttributes: style)
            }
        }
    }
}
