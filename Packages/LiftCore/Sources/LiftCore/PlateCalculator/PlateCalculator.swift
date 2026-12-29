import Foundation

// MARK: - Input

/// One plate size a gym has, and how many pairs of it can go on the bar.
///
/// The weight is in whatever unit the calculation runs in (kg or lb); the calculator never
/// converts. A pair is one plate for each side of the bar.
public struct PlateStock: Codable, Hashable, Sendable {
    /// The weight of a single plate.
    public var weight: Double
    /// How many pairs are available, or `nil` for "as many as needed".
    public var pairs: Int?

    /// Creates a plate size.
    ///
    /// - Parameters:
    ///   - weight: The weight of a single plate.
    ///   - pairs: The number of pairs available. `nil` (the default) means unlimited.
    public init(weight: Double, pairs: Int? = nil) {
        self.weight = weight
        self.pairs = pairs
    }

    /// Creates a plate size from the number of single plates the gym owns. An odd plate cannot be
    /// loaded symmetrically, so `plateCount` 5 gives 2 pairs.
    public init(weight: Double, plateCount: Int) {
        self.init(weight: weight, pairs: max(0, plateCount) / 2)
    }
}

// MARK: - Output

/// A number of equal plates on one side of the bar.
public struct PlateCount: Codable, Hashable, Sendable {
    /// The weight of a single plate.
    public var weight: Double
    /// How many of them go on **each** side.
    public var count: Int

    /// Creates a plate count.
    public init(weight: Double, count: Int) {
        self.weight = weight
        self.count = count
    }
}

/// A way to load the bar: the plates for each side, and the weights that result.
public struct PlateLoad: Codable, Hashable, Sendable {
    /// The weight of the empty bar (0 in plates-only mode).
    public let barWeight: Double
    /// The plates on each side, heaviest first. Empty for the bare bar.
    public let perSide: [PlateCount]
    /// The weight of the plates on one side.
    public let perSideWeight: Double
    /// The whole load: the bar plus the plates of both sides.
    public let total: Double

    /// The weight of all plates on both sides, without the bar.
    public var platesWeight: Double { total - barWeight }

    /// How many plates go on each side.
    public var plateCountPerSide: Int { perSide.reduce(0) { $0 + $1.count } }

    /// Whether no plate is loaded (the bare bar).
    public var isBarOnly: Bool { perSide.isEmpty }

    /// The plates of one side written out one by one, heaviest first: `[20, 20, 5, 1.25]`.
    public var platesPerSide: [Double] {
        perSide.flatMap { Array(repeating: $0.weight, count: $0.count) }
    }

    /// Creates a load. Weights are summed in hundredths, so `total` carries no floating-point
    /// drift. Entries with a count below 1 are dropped and the rest are sorted heaviest first.
    ///
    /// - Parameters:
    ///   - barWeight: The weight of the empty bar. A negative or non-finite value counts as 0.
    ///   - perSide: The plates on each side.
    public init(barWeight: Double, perSide: [PlateCount]) {
        let barUnits = Int64(PlateCalculator.units(barWeight).map { max(0, $0) } ?? 0)
        let plates = perSide.filter { $0.count > 0 }.sorted { $0.weight > $1.weight }
        let sideUnits = plates.reduce(Int64(0)) { sum, plate in
            sum + Int64(PlateCalculator.units(plate.weight) ?? 0) * Int64(plate.count)
        }
        self.barWeight = PlateCalculator.value(barUnits)
        self.perSide = plates
        self.perSideWeight = PlateCalculator.value(sideUnits)
        self.total = PlateCalculator.value(barUnits + 2 * sideUnits)
    }
}

/// The answer of ``PlateCalculator``: how to load a target weight, or the nearest loads when it
/// cannot be loaded exactly.
public struct PlateResult: Hashable, Sendable {
    /// The weight that was asked for.
    public let target: Double
    /// The bar weight used (0 in plates-only mode).
    public let barWeight: Double
    /// The loading that gives exactly the target, or `nil` when the target is not achievable.
    public let exact: PlateLoad?
    /// The heaviest achievable load that is **lighter** than the target, or `nil` when there is
    /// none (the target is at or below the bar weight). The bare bar counts as a load.
    public let below: PlateLoad?
    /// The lightest achievable load that is **heavier** than the target, or `nil` when the
    /// available plates cannot exceed the target.
    public let above: PlateLoad?

    /// Whether the target can be loaded exactly.
    public var isExact: Bool { exact != nil }

    /// Whether the target is lighter than the empty bar (to the hundredth), so nothing can be
    /// loaded for it.
    public var isBelowBar: Bool {
        guard let targetUnits = PlateCalculator.units(target),
              let barUnits = PlateCalculator.units(barWeight) else { return false }
        return targetUnits < barUnits
    }

    /// The load to show: the exact one, or else the nearer of ``below`` and ``above``. When both
    /// are equally far from the target the lighter one wins. `nil` only for an unsupported target
    /// (see ``PlateCalculator/maximumWeight``).
    public var closest: PlateLoad? {
        if let exact { return exact }
        guard let below else { return above }
        guard let above else { return below }
        // Compared in whole hundredths, so that a tie is a tie.
        let hundred = Double(PlateCalculator.scale)
        let up = (above.total * hundred).rounded() - (target * hundred).rounded()
        let down = (target * hundred).rounded() - (below.total * hundred).rounded()
        return up < down ? above : below
    }

    /// Creates a result.
    public init(target: Double, barWeight: Double, exact: PlateLoad?, below: PlateLoad?, above: PlateLoad?) {
        self.target = target
        self.barWeight = barWeight
        self.exact = exact
        self.below = below
        self.above = above
    }
}

// MARK: - Calculator

/// Works out which plates to put on each side of a bar for a target weight.
///
/// The calculator is unit-agnostic: target, bar and plates must all be in the same unit, kg or lb.
/// Standard sets for both are provided (``standardBarWeight(for:)``, ``standardPlates(for:)``).
///
/// Rules:
///
/// - The load is symmetric: the same plates on both sides. `total = bar + 2 × one side`.
/// - Among the loadings that give a weight, the one with the **fewest plates** is returned; between
///   loadings with equally few plates, the one with the heavier plates wins. Plates are listed
///   heaviest first.
/// - Limited plate counts are honoured by an exact search (a bounded-knapsack dynamic programme),
///   not by a greedy pass: with one pair of 20s and two pairs of 15s, 30 a side is `15 + 15`.
/// - Arithmetic is done in whole hundredths of the unit, so 0.1 + 0.2 problems cannot occur. A
///   target is "exact" when it matches an achievable load to the hundredth.
/// - **Plates-only mode** (machines such as the 45° leg press, where the logged weight is the sum
///   of the plates on both sides): pass a bar weight of 0, or call
///   ``platesOnly(target:plates:)``.
public enum PlateCalculator {

    /// The largest target, bar weight and plate weight the calculator accepts (in kg or lb).
    /// A non-finite or larger target gives a result without loads; a larger plate is ignored.
    public static let maximumWeight: Double = 10_000

    /// The standard bar weight: 20 kg, or 45 lb.
    public static func standardBarWeight(for unit: WeightUnit) -> Double {
        switch unit {
        case .kg: return 20
        case .lb: return 45
        }
    }

    /// The standard plate weights, heaviest first: 25, 20, 15, 10, 5, 2.5 and 1.25 kg, or
    /// 45, 35, 25, 10, 5 and 2.5 lb.
    public static func standardPlateWeights(for unit: WeightUnit) -> [Double] {
        switch unit {
        case .kg: return [25, 20, 15, 10, 5, 2.5, 1.25]
        case .lb: return [45, 35, 25, 10, 5, 2.5]
        }
    }

    /// The standard plates of a unit, each in unlimited supply.
    public static func standardPlates(for unit: WeightUnit) -> [PlateStock] {
        standardPlateWeights(for: unit).map { PlateStock(weight: $0, pairs: nil) }
    }

    /// Works out the plates for a target weight.
    ///
    /// Input is cleaned rather than rejected: a negative or non-finite bar weight counts as 0;
    /// plates with a weight that is not positive, not finite, above ``maximumWeight`` or below
    /// half a hundredth are ignored, as are plates with no pairs; entries of the same weight are
    /// added together (unlimited wins).
    ///
    /// - Parameters:
    ///   - target: The total weight wanted, bar included.
    ///   - barWeight: The weight of the empty bar; 0 for plates-only mode.
    ///   - plates: The plates available.
    /// - Returns: The exact loading when there is one, and the nearest achievable loads below and
    ///   above the target. For a target under the bar weight: no exact load, nothing below, and
    ///   the bare bar above.
    public static func calculate(target: Double, barWeight: Double, plates: [PlateStock]) -> PlateResult {
        let barUnits = units(barWeight).map { max(0, $0) } ?? 0
        let cleanBar = value(barUnits)
        guard let targetUnits = units(target) else {
            return PlateResult(target: target, barWeight: cleanBar, exact: nil, below: nil, above: nil)
        }
        let sizes = normalized(plates)

        // Twice the per-side weight that is asked for.
        let bothSides = targetUnits - barUnits
        guard bothSides >= 0 else {
            return PlateResult(
                target: target, barWeight: cleanBar, exact: nil, below: nil,
                above: PlateLoad(barWeight: cleanBar, perSide: [])
            )
        }

        guard let search = SideSearch(sizes: sizes, upTo: bothSides / 2) else {
            return PlateResult(target: target, barWeight: cleanBar, exact: nil, below: nil, above: nil)
        }

        func load(_ sideUnits: Int?) -> PlateLoad? {
            sideUnits.flatMap(search.plates(for:)).map { PlateLoad(barWeight: cleanBar, perSide: $0) }
        }

        let exactSide: Int? = bothSides % 2 == 0 && search.isReachable(bothSides / 2) ? bothSides / 2 : nil
        // 2 × side < bothSides  ⇔  side ≤ (bothSides − 1) / 2 (integer division, bothSides ≥ 1).
        let belowSide: Int? = bothSides >= 1 ? search.heaviestReachable(atMost: (bothSides - 1) / 2) : nil
        // 2 × side > bothSides  ⇔  side ≥ bothSides / 2 + 1 (integer division).
        let aboveSide: Int? = search.lightestReachable(atLeast: bothSides / 2 + 1)

        return PlateResult(
            target: target, barWeight: cleanBar,
            exact: load(exactSide), below: load(belowSide), above: load(aboveSide)
        )
    }

    /// Works out the plates for a target weight with the standard bar and plates of a unit.
    ///
    /// - Parameters:
    ///   - target: The total weight wanted, in `unit`.
    ///   - unit: kg or lb.
    ///   - barWeight: The bar weight in `unit`, or `nil` for the standard bar (20 kg or 45 lb).
    ///   - plates: The plates available in `unit`, or `nil` for the standard set in unlimited supply.
    public static func calculate(
        target: Double,
        unit: WeightUnit,
        barWeight: Double? = nil,
        plates: [PlateStock]? = nil
    ) -> PlateResult {
        calculate(
            target: target,
            barWeight: barWeight ?? standardBarWeight(for: unit),
            plates: plates ?? standardPlates(for: unit)
        )
    }

    /// Plates-only mode, for plate-loaded machines such as the 45° leg press: there is no bar, and
    /// the target is the sum of the plates on both sides. Same as a bar weight of 0.
    ///
    /// - Parameters:
    ///   - target: The total weight of the plates on both sides.
    ///   - plates: The plates available.
    public static func platesOnly(target: Double, plates: [PlateStock]) -> PlateResult {
        calculate(target: target, barWeight: 0, plates: plates)
    }

    /// The heaviest load the available plates allow, bar included, or `nil` when any plate size is
    /// in unlimited supply.
    public static func maximumLoad(barWeight: Double, plates: [PlateStock]) -> Double? {
        let barUnits = Int64(units(barWeight).map { max(0, $0) } ?? 0)
        var sideUnits: Int64 = 0
        for size in normalized(plates) {
            guard let pairs = size.pairs else { return nil }
            sideUnits += Int64(size.units) * Int64(pairs)
        }
        return value(barUnits + 2 * sideUnits)
    }

    // MARK: Internals

    /// Hundredths per unit: all arithmetic is done on whole hundredths.
    static let scale = 100

    /// The most plates of one size that are ever counted. Keeps sums inside 32-bit `Int` (watchOS).
    static let maximumPairs = 1_000

    /// The largest search table (plate sizes × per-side weights) the calculator will build.
    static let maximumCells = 8_000_000

    /// `weight` in whole hundredths, or `nil` when it is not finite or beyond ``maximumWeight``.
    static func units(_ weight: Double) -> Int? {
        guard weight.isFinite, abs(weight) <= maximumWeight else { return nil }
        return Int((weight * Double(scale)).rounded())
    }

    /// Whole hundredths as a weight.
    static func value(_ units: Int) -> Double {
        Double(units) / Double(scale)
    }

    /// Whole hundredths as a weight, for sums that may not fit a 32-bit `Int`.
    static func value(_ units: Int64) -> Double {
        Double(units) / Double(scale)
    }

    /// A usable plate size: weight in hundredths and the pairs available (`nil` = unlimited).
    struct Size: Equatable {
        let weight: Double
        let units: Int
        let pairs: Int?
    }

    /// Cleans the plate list: drops unusable entries, merges equal weights, sorts lightest first.
    static func normalized(_ plates: [PlateStock]) -> [Size] {
        var merged: [Int: Size] = [:]
        for plate in plates {
            guard plate.weight > 0, let plateUnits = units(plate.weight), plateUnits > 0 else { continue }
            if let pairs = plate.pairs, pairs <= 0 { continue }
            let pairs = plate.pairs.map { min($0, maximumPairs) }
            if let existing = merged[plateUnits] {
                let sum: Int? = if let a = existing.pairs, let b = pairs { min(a + b, maximumPairs) } else { nil }
                merged[plateUnits] = Size(weight: existing.weight, units: plateUnits, pairs: sum)
            } else {
                merged[plateUnits] = Size(weight: plate.weight, units: plateUnits, pairs: pairs)
            }
        }
        return merged.values.sorted { $0.units < $1.units }
    }

    /// Every per-side weight that can be built from the available plates, up to a little above a
    /// wanted weight, each with its best loading.
    ///
    /// A bounded-knapsack dynamic programme over per-side weights (in units of the greatest common
    /// divisor of the plate weights). For each plate size, lightest to heaviest, it computes the
    /// fewest plates needed for every weight using only the sizes seen so far, with a sliding-window
    /// minimum so that a limited pair count costs no extra time: O(sizes × weights) overall.
    struct SideSearch {
        private let sizes: [Size]
        /// The greatest common divisor of the plate weights, in hundredths. One table step.
        private let step: Int
        /// The last table index.
        private let last: Int
        /// `fewest[i]`: the fewest plates that weigh `i × step`, or `unreachable`.
        private let fewest: [Int32]
        /// `used[s][i]`: how many plates of size `s` the best loading of `i × step` uses, given
        /// that only the sizes `0…s` are available.
        private let used: [[Int32]]

        private static let unreachable = Int32.max

        /// Builds the table.
        ///
        /// - Parameters:
        ///   - sizes: The usable plate sizes, lightest first.
        ///   - sideUnits: The per-side weight wanted, in hundredths (rounded down).
        /// - Returns: `nil` when the table would exceed ``PlateCalculator/maximumCells``.
        init?(sizes: [Size], upTo sideUnits: Int) {
            self.sizes = sizes
            guard let heaviest = sizes.last else {
                // No plates: only the bare bar is reachable.
                step = 1
                last = 0
                fewest = [0]
                used = []
                return
            }
            let step = sizes.reduce(0) { Self.gcd($0, $1.units) }
            self.step = step

            // The lightest reachable weight above `sideUnits`, when there is one, lies within one
            // heaviest plate of it: any loading that is not everything can take one more plate.
            var limit = sideUnits + heaviest.units
            if !sizes.contains(where: { $0.pairs == nil }) {
                // Everything on the bar at once, cut off at `limit` so the sum stays small.
                var everything = 0
                for size in sizes where everything < limit {
                    everything = min(limit, everything + size.units * (size.pairs ?? 0))
                }
                limit = everything
            }
            let last = limit / step
            self.last = last
            guard sizes.count * (last + 1) <= PlateCalculator.maximumCells else { return nil }

            var best = [Int32](repeating: Self.unreachable, count: last + 1)
            best[0] = 0
            var used: [[Int32]] = []
            used.reserveCapacity(sizes.count)
            // Indices of the window's candidates, by ascending `best[index] − position`.
            var window = [Int](repeating: 0, count: last + 1)

            for size in sizes {
                let stride = size.units / step
                let maxCount = size.pairs ?? Int.max
                var next = best
                var count = [Int32](repeating: 0, count: last + 1)
                if stride <= last {
                    for remainder in 0..<stride {
                        // Along one residue class, position j stands for index remainder + j × stride.
                        // next[j] = j + min over the last (maxCount + 1) positions p of (best[p] − p).
                        var head = 0
                        var tail = 0
                        var position = 0
                        var index = remainder
                        while index <= last {
                            if best[index] != Self.unreachable {
                                let key = Int(best[index]) - position
                                // Strict comparison keeps the earliest of equal candidates in
                                // front: it uses the most plates of this (heavier) size.
                                while tail > head {
                                    let back = window[tail - 1]
                                    let backPosition = (back - remainder) / stride
                                    if Int(best[back]) - backPosition > key { tail -= 1 } else { break }
                                }
                                window[tail] = index
                                tail += 1
                            }
                            while tail > head, position - (window[head] - remainder) / stride > maxCount {
                                head += 1
                            }
                            if tail > head {
                                let from = window[head]
                                let taken = position - (from - remainder) / stride
                                next[index] = best[from] + Int32(taken)
                                count[index] = Int32(taken)
                            }
                            position += 1
                            index += stride
                        }
                    }
                }
                best = next
                used.append(count)
            }
            self.fewest = best
            self.used = used
        }

        /// Whether a per-side weight (in hundredths) can be built.
        func isReachable(_ sideUnits: Int) -> Bool {
            guard sideUnits >= 0, sideUnits % step == 0 else { return false }
            let index = sideUnits / step
            return index <= last && fewest[index] != Self.unreachable
        }

        /// The heaviest reachable per-side weight that is at most `sideUnits` (hundredths).
        func heaviestReachable(atMost sideUnits: Int) -> Int? {
            guard sideUnits >= 0 else { return nil }
            var index = min(sideUnits / step, last)
            while index >= 0 {
                if fewest[index] != Self.unreachable { return index * step }
                index -= 1
            }
            return nil
        }

        /// The lightest reachable per-side weight that is at least `sideUnits` (hundredths).
        func lightestReachable(atLeast sideUnits: Int) -> Int? {
            var index = max(0, (sideUnits + step - 1) / step)
            while index <= last {
                if fewest[index] != Self.unreachable { return index * step }
                index += 1
            }
            return nil
        }

        /// The best loading of a per-side weight (in hundredths), heaviest plates first, or `nil`
        /// when the weight cannot be built.
        func plates(for sideUnits: Int) -> [PlateCount]? {
            guard isReachable(sideUnits) else { return nil }
            var index = sideUnits / step
            var result: [PlateCount] = []
            for sizeIndex in sizes.indices.reversed() {
                let count = Int(used[sizeIndex][index])
                guard count > 0 else { continue }
                result.append(PlateCount(weight: sizes[sizeIndex].weight, count: count))
                index -= count * (sizes[sizeIndex].units / step)
            }
            return result
        }

        private static func gcd(_ a: Int, _ b: Int) -> Int {
            var (a, b) = (a, b)
            while b != 0 { (a, b) = (b, a % b) }
            return a
        }
    }
}
