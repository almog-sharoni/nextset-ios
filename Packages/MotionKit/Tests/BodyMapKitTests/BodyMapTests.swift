import Foundation
import LiftCore
import Testing
@testable import BodyMapKit

private func samples(_ box: VectorRect, step: Double) -> [VectorPoint] {
    stride(from: box.minY + step / 2, to: box.maxY, by: step).flatMap { y in
        stride(from: box.minX + step / 2, to: box.maxX, by: step).map { VectorPoint($0, y) }
    }
}

@Test func everyMuscleAndGroupHasARegion() {
    let drawn = Set(BodyView.allCases.flatMap { BodyMap.regions($0).map(\.muscle) })
    #expect(drawn == Set(BodyMuscle.allCases))
    #expect(Set(drawn.map(\.group)) == Set(MuscleGroup.allCases).subtracting([.other]))
    for muscle in BodyMuscle.allCases {
        #expect(BodyMap.region(muscle, BodyMap.primaryView(of: muscle)) != nil, "\(muscle)")
        #expect(BodyMap.badgeFrame(for: [muscle]) != nil, "\(muscle)")
    }
    #expect(BodyMap.badgeFrame(for: []) == nil)
}

@Test func backIsSplit() {
    #expect(BodyMuscle.lit(by: .back) == [.lats, .upperBack])
    #expect(BodyMap.regions(.front).allSatisfy { $0.group != .back }) // front traps stay neutral
    let pulldown = MuscleFocus.of(exerciseID: SeedData.ExerciseID.wideGripLatPulldown, group: .back)
    #expect(pulldown.main == [.lats])
    #expect(pulldown.helping.contains(.upperBack))
    #expect(!(pulldown.main + pulldown.helping).contains(.lowerBack))
    #expect(MuscleFocus.of(exerciseID: nil, group: .back).main == [.lats, .upperBack])
}

@Test(arguments: [false, true]) func weeklyRampGetsStronger(dark: Bool) {
    func linear(_ byte: UInt32) -> Double {
        let v: Double = Double(byte) / 255.0
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    func luminance(_ rgb: UInt32) -> Double {
        let r: Double = linear((rgb >> 16) & 0xFF)
        let g: Double = linear((rgb >> 8) & 0xFF)
        let b: Double = linear(rgb & 0xFF)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
    let values = WeeklySetsStep.allCases.map { luminance($0.rgb(dark: dark)) }
    #expect(values == values.sorted(by: dark ? { $0 < $1 } : { $0 > $1 }))
}

@Test(arguments: BodyView.allCases) func shapesStayInsideTheSilhouette(view: BodyView) {
    var all: [VectorPath] = BodyMap.regions(view).flatMap(\.paths)
    all += BodyMap.details(view)
    all += BodyMap.hair(view)
    for path in all {
        let out = path.polygon.filter {
            !BodyMap.silhouette.contains($0) && BodyMap.silhouette.edgeDistance(to: $0) > 0.25
        }
        #expect(out.isEmpty, "\(view): outside at \(out.first.map { "\($0.x - 50), \($0.y)" } ?? "")")
    }
}

@Test(arguments: BodyView.allCases) func shapesDoNotOverlap(view: BodyView) {
    let named: [(String, VectorPath)] = BodyMap.regions(view).flatMap { r in r.paths.map { (r.muscle.rawValue, $0) } }
        + BodyMap.details(view).map { ("detail", $0) }
    let step = 0.25
    for (i, a) in named.enumerated() {
        for b in named.dropFirst(i + 1) {
            let box = VectorRect(minX: max(a.1.bounds.minX, b.1.bounds.minX), minY: max(a.1.bounds.minY, b.1.bounds.minY),
                                 maxX: min(a.1.bounds.maxX, b.1.bounds.maxX), maxY: min(a.1.bounds.maxY, b.1.bounds.maxY))
            guard box.width > 0, box.height > 0 else { continue }
            let shared = samples(box, step: step).filter { a.1.contains($0) && b.1.contains($0) }
            let area = Double(shared.count) * step * step
            #expect(area < 0.6, "\(view): \(a.0)/\(b.0) \(area) near \(shared.first.map { "\($0.x - 50), \($0.y)" } ?? "")")
        }
    }
}

@Test(arguments: BodyView.allCases) func hitTestingMatchesTheDrawing(view: BodyView) {
    for region in BodyMap.regions(view) {
        for path in region.paths {
            let inside = samples(path.bounds, step: 0.5).filter {
                path.contains($0) && path.edgeDistance(to: $0) > 0.5
            }
            #expect(!inside.isEmpty, "\(region.muscle)")
            #expect(inside.allSatisfy { BodyMap.muscle(at: $0, in: view) == region.muscle }, "\(region.muscle)")
        }
    }
    #expect(BodyMap.muscle(at: VectorPoint(2, 2), in: view) == nil)
    #expect(BodyMap.muscle(at: VectorPoint(2, 2), in: view, tolerance: 3) == nil)
}

@Test func nearMissPicksTheClosestRegion() {
    let gap = VectorPoint(50, 50) // between the two halves of the chest
    #expect(BodyMap.muscle(at: gap, in: .front) == nil)
    #expect(BodyMap.muscle(at: gap, in: .front, tolerance: 2) == .chest)
}

@Test func drawingIsMirrored() {
    for view in BodyView.allCases {
        for p in samples(VectorRect(minX: 0, minY: 0, maxX: 50, maxY: 200), step: 1.7) {
            let q = VectorPoint(100 - p.x, p.y)
            #expect(BodyMap.muscle(at: p, in: view) == BodyMap.muscle(at: q, in: view))
        }
    }
}

@Test func setSteps() {
    #expect([0, 1, 5, 6, 9, 10, 15, 16].map { WeeklySetsStep(sets: $0) }
        == [.none, .low, .low, .medium, .medium, .high, .high, .veryHigh])
}

/// Writes the outlines as JSON for the mock-ups when `BODYMAP_EXPORT` names a file.
@Test func exportOutlines() throws {
    guard let file = ProcessInfo.processInfo.environment["BODYMAP_EXPORT"] else { return }
    var views: [String: Any] = [:]
    for view in BodyView.allCases {
        views[view.rawValue] = [
            "regions": Dictionary(uniqueKeysWithValues: BodyMap.regions(view).map {
                ($0.muscle.rawValue, $0.paths.map(\.svgData))
            }),
            "details": BodyMap.details(view).map(\.svgData),
            "hair": BodyMap.hair(view).map(\.svgData),
        ]
    }
    func badge(_ muscles: [BodyMuscle]) -> [String: Any] {
        let badge = BodyMap.badgeFrame(for: muscles)!
        return ["view": badge.view.rawValue, "muscles": muscles.map(\.rawValue),
                "box": [badge.frame.minX, badge.frame.minY, badge.frame.width, badge.frame.height]]
    }
    var badges: [String: Any] = [:]
    for muscle in BodyMuscle.allCases { badges[muscle.rawValue] = badge([muscle]) }
    var exercises: [String: Any] = [:]
    typealias ID = SeedData.ExerciseID
    for (name, id, group) in [("bench", ID.dbBenchPress, MuscleGroup.chest),
                              ("pulldown", ID.wideGripLatPulldown, .back), ("row", ID.seatedCableRow, .back),
                              ("raise", ID.standingLateralRaises, .sideDelts), ("curl", ID.dbBicepsCurl, .biceps),
                              ("pushdown", ID.tricepsRopePushdown, .triceps), ("legPress", ID.legPress, .quads)] {
        let focus = MuscleFocus.of(exerciseID: id, group: group)
        var entry = badge(focus.main)
        entry["helping"] = focus.helping.map(\.rawValue)
        exercises[name] = entry
    }
    let ramps = [false, true].map { dark in
        WeeklySetsStep.allCases.map { String(format: "#%06X", $0.rgb(dark: dark)) }
    }
    let json: [String: Any] = ["silhouette": BodyMap.silhouette.svgData, "views": views, "badges": badges,
                               "exercises": exercises, "ramp": ["light": ramps[0], "dark": ramps[1]]]
    try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        .write(to: URL(fileURLWithPath: file))
}
