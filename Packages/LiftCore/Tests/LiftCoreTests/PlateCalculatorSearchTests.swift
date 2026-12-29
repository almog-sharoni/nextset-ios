import Foundation
import Testing
@testable import LiftCore

/// A slow, obviously correct plate search to check ``PlateCalculator`` against: it tries every
/// combination of plates.
enum PlateReference {
    /// A plate size in whole hundredths. `pairs == nil` is unlimited.
    struct Size {
        var units: Int
        var pairs: Int?
        var weight: Double { Double(units) / 100 }
        var stock: PlateStock { PlateStock(weight: weight, pairs: pairs) }
    }

    /// The best loading of every reachable per-side weight up to `limit` (hundredths).
    ///
    /// "Best" is the calculator's documented rule: fewest plates; among equally few, more of the
    /// heaviest size, then more of the next heaviest, and so on. A loading is the plate count per
    /// size, heaviest size first.
    static func bestLoadings(sizes: [Size], limit: Int) -> [Int: [Int]] {
        let ordered = sizes.sorted { $0.units > $1.units }
        var best: [Int: [Int]] = [:]
        var counts = [Int](repeating: 0, count: ordered.count)

        func isBetter(_ candidate: [Int], than current: [Int]) -> Bool {
            let candidateTotal = candidate.reduce(0, +)
            let currentTotal = current.reduce(0, +)
            if candidateTotal != currentTotal { return candidateTotal < currentTotal }
            for (a, b) in zip(candidate, current) where a != b { return a > b }
            return false
        }

        func visit(_ index: Int, _ sum: Int) {
            if index == ordered.count {
                if let current = best[sum] {
                    if isBetter(counts, than: current) { best[sum] = counts }
                } else {
                    best[sum] = counts
                }
                return
            }
            let size = ordered[index]
            let most = min(size.pairs ?? Int.max, (limit - sum) / size.units)
            for count in 0...max(0, most) {
                counts[index] = count
                visit(index + 1, sum + count * size.units)
            }
            counts[index] = 0
        }
        visit(0, 0)
        return best
    }

    /// The plates of a loading as the calculator reports them: heaviest first, one entry per plate.
    static func plates(_ loading: [Int], sizes: [Size]) -> [Double] {
        let ordered = sizes.sorted { $0.units > $1.units }
        return zip(ordered, loading).flatMap { size, count in Array(repeating: size.weight, count: count) }
    }

    /// A small deterministic random number generator (SplitMix64), so that failures can be repeated.
    struct Generator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func int(_ range: ClosedRange<Int>) -> Int {
            range.lowerBound + Int(next() % UInt64(range.count))
        }

        mutating func pick<T>(_ values: [T]) -> T {
            values[int(0...(values.count - 1))]
        }
    }

    /// Checks the calculator against the exhaustive search for every target from `from` to `to`
    /// (hundredths) in steps of `step`.
    static func check(
        sizes: [Size], barUnits: Int, from: Int, to: Int, step: Int,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let heaviest = sizes.map(\.units).max() ?? 0
        let limit = max(0, (to - barUnits) / 2) + heaviest
        let best = bestLoadings(sizes: sizes, limit: limit)
        let reachable = best.keys.sorted()
        let stock = sizes.map(\.stock)
        let bar = Double(barUnits) / 100
        let context = "bar \(bar), plates \(sizes.map { "\($0.weight)×\($0.pairs.map(String.init) ?? "∞")" })"

        var targetUnits = from
        while targetUnits <= to {
            defer { targetUnits += step }
            let target = Double(targetUnits) / 100
            let result = PlateCalculator.calculate(target: target, barWeight: bar, plates: stock)
            let both = targetUnits - barUnits

            // The reference answer, in per-side hundredths.
            let exactSide: Int? = both >= 0 && both % 2 == 0 && best[both / 2] != nil ? both / 2 : nil
            let belowSide = reachable.last { 2 * $0 < both }
            let aboveSide = reachable.first { 2 * $0 > both }

            func expect(_ load: PlateLoad?, _ side: Int?, _ label: String) {
                guard let side else {
                    #expect(load == nil, "\(label) of \(target) should be nil; \(context)", sourceLocation: sourceLocation)
                    return
                }
                let total = Double(barUnits + 2 * side) / 100
                #expect(load?.total == total, "\(label) of \(target); \(context)", sourceLocation: sourceLocation)
                #expect(
                    load?.platesPerSide == plates(best[side] ?? [], sizes: sizes),
                    "plates of \(label) of \(target); \(context)", sourceLocation: sourceLocation
                )
                #expect(load?.perSideWeight == Double(side) / 100, "\(label) of \(target); \(context)", sourceLocation: sourceLocation)
            }
            expect(result.exact, exactSide, "exact")
            expect(result.below, belowSide, "below")
            expect(result.above, aboveSide, "above")
        }
    }
}

@Suite("PlateCalculator: checked against an exhaustive search")
struct PlateCalculatorSearchTests {
    typealias Size = PlateReference.Size

    @Test("the reference search itself: fewest plates, then heaviest first")
    func referenceIsSane() {
        let sizes = [Size(units: 2000, pairs: 1), Size(units: 1500, pairs: 2), Size(units: 500, pairs: nil)]
        let best = PlateReference.bestLoadings(sizes: sizes, limit: 4000)
        #expect(best[0] == [0, 0, 0])
        #expect(best[3000] == [0, 2, 0])  // 15 + 15, not 20 + 5 + 5
        #expect(best[2500] == [1, 0, 1])  // 20 + 5
        #expect(best[3500] == [1, 1, 0])  // 20 + 15
        #expect(best[4000] == [1, 1, 1])  // 20 + 15 + 5 beats 15 + 15 + 5 + 5
        #expect(best[1250] == nil)
        #expect(PlateReference.plates([1, 1, 1], sizes: sizes) == [20, 15, 5])
    }

    @Test("standard kg plates, every 0.25 kg from 0 to 150")
    func standardKilograms() {
        let sizes = [2500, 2000, 1500, 1000, 500, 250, 125].map { Size(units: $0, pairs: nil) }
        PlateReference.check(sizes: sizes, barUnits: 2000, from: 0, to: 15_000, step: 25)
    }

    @Test("standard lb plates, every 0.5 lb from 0 to 330")
    func standardPounds() {
        let sizes = [4500, 3500, 2500, 1000, 500, 250].map { Size(units: $0, pairs: nil) }
        PlateReference.check(sizes: sizes, barUnits: 4500, from: 0, to: 33_000, step: 50)
    }

    @Test("a small home gym with limited pairs, every 0.25 kg")
    func homeGym() {
        let sizes = [
            Size(units: 2000, pairs: 1), Size(units: 1500, pairs: 2), Size(units: 1000, pairs: 2),
            Size(units: 500, pairs: 1), Size(units: 250, pairs: 2), Size(units: 125, pairs: 1),
        ]
        PlateReference.check(sizes: sizes, barUnits: 2000, from: 0, to: 20_000, step: 25)
    }

    @Test("plates only with limited pairs, every 0.25 kg")
    func platesOnlyLimited() {
        let sizes = [Size(units: 2500, pairs: 1), Size(units: 2000, pairs: 3), Size(units: 500, pairs: 1)]
        PlateReference.check(sizes: sizes, barUnits: 0, from: -500, to: 22_000, step: 25)
    }

    @Test("plate sizes without a convenient common divisor")
    func awkwardSizes() {
        let sizes = [Size(units: 700, pairs: nil), Size(units: 300, pairs: 2), Size(units: 110, pairs: 3)]
        PlateReference.check(sizes: sizes, barUnits: 1250, from: 0, to: 8_000, step: 5)
    }

    @Test("a single plate size", arguments: [nil, 1, 3] as [Int?])
    func singleSize(_ pairs: Int?) {
        PlateReference.check(sizes: [Size(units: 750, pairs: pairs)], barUnits: 1000, from: 0, to: 9_000, step: 25)
    }

    @Test("200 random plate sets, limited and unlimited, kg and lb sized")
    func randomSets() {
        var generator = PlateReference.Generator(state: 0x4E58_5453)
        let pool = [125, 250, 500, 750, 1000, 1500, 2000, 2500, 3500, 4500, 110, 300, 50]
        for _ in 0..<200 {
            // Up to five different sizes; each unlimited or with 1 to 3 pairs.
            var sizes: [Size] = []
            var taken: Set<Int> = []
            for _ in 0..<generator.int(1...5) {
                let units = generator.pick(pool)
                guard taken.insert(units).inserted else { continue }
                let pairs: Int? = generator.int(0...2) == 0 ? nil : generator.int(1...3)
                sizes.append(Size(units: units, pairs: pairs))
            }
            let barUnits = generator.pick([0, 750, 1500, 2000, 4500])
            // Targets on a grid that hits and misses the reachable loads, from below the bar upward.
            let step = generator.pick([25, 50, 125, 35])
            let from = barUnits - 300
            PlateReference.check(sizes: sizes, barUnits: barUnits, from: from, to: from + step * 120, step: step)
        }
    }

    @Test("results satisfy their invariants for every target, with limited plates")
    func invariants() {
        let plates = [
            PlateStock(weight: 25, pairs: 2), PlateStock(weight: 20, pairs: 1), PlateStock(weight: 10, pairs: 2),
            PlateStock(weight: 5, pairs: 1), PlateStock(weight: 2.5, pairs: 1), PlateStock(weight: 1.25, pairs: 1),
        ]
        let available = Dictionary(uniqueKeysWithValues: plates.map { ($0.weight, $0.pairs ?? Int.max) })
        let maximum = PlateCalculator.maximumLoad(barWeight: 20, plates: plates)
        #expect(maximum == 217.5)

        for tenth in 0...2400 {
            let target = Double(tenth) / 10
            let result = PlateCalculator.calculate(target: target, barWeight: 20, plates: plates)
            for load in [result.exact, result.below, result.above].compactMap({ $0 }) {
                // Adds up, heaviest first, within the available pairs.
                #expect(load.total == 20 + 2 * load.platesPerSide.reduce(0, +), "\(target)")
                #expect(load.platesPerSide == load.platesPerSide.sorted(by: >), "\(target)")
                for plate in load.perSide {
                    #expect(plate.count >= 1 && plate.count <= available[plate.weight] ?? 0, "\(target)")
                }
            }
            if let exact = result.exact { #expect(exact.total == target, "\(target)") }
            if let below = result.below { #expect(below.total < target, "\(target)") }
            if let above = result.above { #expect(above.total > target, "\(target)") }
            #expect((result.below == nil) == (target <= 20), "\(target)")
            #expect((result.above == nil) == (target >= 217.5), "\(target)")
            // closest is one of the three and never farther than the other neighbour.
            if let closest = result.closest {
                let distance = abs(closest.total - target)
                for other in [result.below, result.above].compactMap({ $0 }) {
                    #expect(distance <= abs(other.total - target) + 1e-9, "\(target)")
                }
            } else {
                Issue.record("closest is nil for \(target)")
            }
        }
    }
}
