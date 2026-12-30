import Foundation
import LiftCore
import Testing
@testable import BodyMapKit

private func samples(_ box: VectorRect, step: Double) -> [VectorPoint] {
    stride(from: box.minY + step / 2, to: box.maxY, by: step).flatMap { y in
        stride(from: box.minX + step / 2, to: box.maxX, by: step).map { VectorPoint($0, y) }
    }
}

@Test func everyGroupButOtherHasARegion() {
    let drawn = Set(BodyView.allCases.flatMap { BodyMap.regions($0).map(\.group) })
    #expect(drawn == Set(MuscleGroup.allCases).subtracting([.other]))
    for group in MuscleGroup.allCases where group != .other {
        let view = BodyMap.primaryView(of: group)!
        #expect(BodyMap.region(group, view) != nil, "\(group)")
        #expect(BodyMap.badgeFrame(for: group) != nil, "\(group)")
    }
    #expect(BodyMap.badgeFrame(for: .other) == nil)
}

@Test(arguments: BodyView.allCases) func shapesStayInsideTheSilhouette(view: BodyView) {
    let all = BodyMap.regions(view).flatMap(\.paths) + BodyMap.details(view)
    for path in all {
        let out = path.polygon.filter {
            !BodyMap.silhouette.contains($0) && BodyMap.silhouette.edgeDistance(to: $0) > 0.25
        }
        #expect(out.isEmpty, "\(view): outside at \(out.first.map { "\($0.x - 50), \($0.y)" } ?? "")")
    }
}

@Test(arguments: BodyView.allCases) func shapesDoNotOverlap(view: BodyView) {
    let named: [(String, VectorPath)] = BodyMap.regions(view).flatMap { r in r.paths.map { (r.group.rawValue, $0) } }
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
            #expect(!inside.isEmpty)
            #expect(inside.allSatisfy { BodyMap.group(at: $0, in: view) == region.group }, "\(region.group)")
        }
    }
    #expect(BodyMap.group(at: VectorPoint(2, 2), in: view) == nil)
    #expect(BodyMap.group(at: VectorPoint(2, 2), in: view, tolerance: 3) == nil)
}

@Test func nearMissPicksTheClosestRegion() {
    let gap = VectorPoint(50, 50) // between the two halves of the chest
    #expect(BodyMap.group(at: gap, in: .front) == nil)
    #expect(BodyMap.group(at: gap, in: .front, tolerance: 2) == .chest)
}

@Test func drawingIsMirrored() {
    for view in BodyView.allCases {
        for p in samples(VectorRect(minX: 0, minY: 0, maxX: 50, maxY: 200), step: 1.7) {
            let q = VectorPoint(100 - p.x, p.y)
            #expect(BodyMap.group(at: p, in: view) == BodyMap.group(at: q, in: view))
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
                ($0.group.rawValue, $0.paths.map(\.svgData))
            }),
            "details": BodyMap.details(view).map(\.svgData),
        ]
    }
    var badges: [String: Any] = [:]
    for group in MuscleGroup.allCases {
        guard let badge = BodyMap.badgeFrame(for: group) else { continue }
        badges[group.rawValue] = ["view": badge.view.rawValue,
                                  "box": [badge.frame.minX, badge.frame.minY, badge.frame.width, badge.frame.height]]
    }
    let json: [String: Any] = ["silhouette": BodyMap.silhouette.svgData, "views": views, "badges": badges]
    try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        .write(to: URL(fileURLWithPath: file))
}
