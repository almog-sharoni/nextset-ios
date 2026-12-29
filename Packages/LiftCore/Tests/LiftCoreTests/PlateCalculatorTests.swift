import Foundation
import Testing
@testable import LiftCore

/// Plate lists used by the plate-calculator tests.
enum PlateFixtures {
    static let kg = PlateCalculator.standardPlates(for: .kg)
    static let lb = PlateCalculator.standardPlates(for: .lb)

    /// Plates with limited pair counts: `(weight, pairs)`.
    static func limited(_ plates: (Double, Int)...) -> [PlateStock] {
        plates.map { PlateStock(weight: $0.0, pairs: $0.1) }
    }

    /// Plates in unlimited supply.
    static func unlimited(_ weights: Double...) -> [PlateStock] {
        weights.map { PlateStock(weight: $0) }
    }
}

@Suite("PlateCalculator: kg")
struct PlateCalculatorKilogramTests {
    func kg(_ target: Double) -> PlateResult {
        PlateCalculator.calculate(target: target, barWeight: 20, plates: PlateFixtures.kg)
    }

    @Test("standard kg bar is 20 and the plates are 25, 20, 15, 10, 5, 2.5 and 1.25")
    func standardSet() {
        #expect(PlateCalculator.standardBarWeight(for: .kg) == 20)
        #expect(PlateCalculator.standardPlateWeights(for: .kg) == [25, 20, 15, 10, 5, 2.5, 1.25])
        #expect(PlateFixtures.kg.map(\.weight) == [25, 20, 15, 10, 5, 2.5, 1.25])
        #expect(PlateFixtures.kg.allSatisfy { $0.pairs == nil })
    }

    @Test("100 kg is 25 + 15 a side")
    func hundred() throws {
        let result = kg(100)
        let load = try #require(result.exact)
        #expect(result.isExact)
        #expect(load.perSide == [PlateCount(weight: 25, count: 1), PlateCount(weight: 15, count: 1)])
        #expect(load.platesPerSide == [25, 15])
        #expect(load.total == 100)
        #expect(load.perSideWeight == 40)
        #expect(load.platesWeight == 80)
        #expect(load.barWeight == 20)
        #expect(load.plateCountPerSide == 2)
        #expect(!load.isBarOnly)
        #expect(result.target == 100)
        #expect(result.barWeight == 20)
    }

    @Test("exact kg loads use the fewest plates, heaviest first", arguments: [
        (60.0, [20.0]),
        (70.0, [25.0]),
        (22.5, [1.25]),
        (25.0, [2.5]),
        (47.5, [10.0, 2.5, 1.25]),
        (102.5, [25.0, 15.0, 1.25]),
        (140.0, [25.0, 25.0, 10.0]),
        (142.5, [25.0, 25.0, 10.0, 1.25]),
        (180.0, [25.0, 25.0, 25.0, 5.0]),
        (220.0, [25.0, 25.0, 25.0, 25.0]),
        (117.5, [25.0, 20.0, 2.5, 1.25]),
    ])
    func exactLoads(_ target: Double, _ plates: [Double]) throws {
        let result = kg(target)
        let load = try #require(result.exact)
        #expect(load.platesPerSide == plates)
        #expect(load.total == target)
        #expect(result.closest == load)
    }

    @Test("the bare bar is an exact load with no plates")
    func bareBar() throws {
        let result = kg(20)
        let load = try #require(result.exact)
        #expect(load.perSide.isEmpty)
        #expect(load.isBarOnly)
        #expect(load.total == 20)
        #expect(load.perSideWeight == 0)
        #expect(load.platesWeight == 0)
        #expect(load.plateCountPerSide == 0)
        #expect(result.below == nil)
        #expect(result.above?.total == 22.5)
        #expect(!result.isBelowBar)
    }

    @Test("an exact target also reports the neighbouring loads")
    func neighboursOfAnExactTarget() {
        let result = kg(100)
        #expect(result.below?.total == 97.5)
        #expect(result.above?.total == 102.5)
        #expect(result.below?.platesPerSide == [25, 10, 2.5, 1.25])
        #expect(result.above?.platesPerSide == [25, 15, 1.25])
    }

    @Test("101 kg is not achievable: 100 below, 102.5 above, 100 is closest")
    func notAchievable() {
        let result = kg(101)
        #expect(!result.isExact)
        #expect(result.exact == nil)
        #expect(result.below?.total == 100)
        #expect(result.below?.platesPerSide == [25, 15])
        #expect(result.above?.total == 102.5)
        #expect(result.above?.platesPerSide == [25, 15, 1.25])
        #expect(result.closest?.total == 100)
    }

    @Test("closest picks the heavier neighbour when it is nearer")
    func closestAbove() {
        let result = kg(102)
        #expect(!result.isExact)
        #expect(result.below?.total == 100)
        #expect(result.above?.total == 102.5)
        #expect(result.closest?.total == 102.5)
    }

    @Test("closest picks the lighter neighbour on a tie")
    func closestTie() {
        let result = kg(101.25)
        #expect(!result.isExact)
        #expect(result.below?.total == 100)
        #expect(result.above?.total == 102.5)
        #expect(result.closest?.total == 100)
    }

    @Test("just above the bar: the bar below, the smallest pair above")
    func justAboveBar() {
        let result = kg(21)
        #expect(!result.isExact)
        #expect(result.below?.isBarOnly == true)
        #expect(result.below?.total == 20)
        #expect(result.above?.platesPerSide == [1.25])
        #expect(result.closest?.total == 20)
    }

    @Test("a target below the bar has no load below and the bare bar above", arguments: [15.0, 19.99, 0.0, -5.0])
    func belowBar(_ target: Double) {
        let result = kg(target)
        #expect(!result.isExact)
        #expect(result.exact == nil)
        #expect(result.below == nil)
        #expect(result.above?.isBarOnly == true)
        #expect(result.above?.total == 20)
        #expect(result.closest?.total == 20)
        #expect(result.isBelowBar)
    }

    @Test("a heavier or lighter bar shifts the plates")
    func otherBars() {
        let women = PlateCalculator.calculate(target: 55, barWeight: 15, plates: PlateFixtures.kg)
        #expect(women.exact?.platesPerSide == [20])
        let ez = PlateCalculator.calculate(target: 27.5, barWeight: 7.5, plates: PlateFixtures.kg)
        #expect(ez.exact?.platesPerSide == [10])
        #expect(ez.exact?.total == 27.5)
        let odd = PlateCalculator.calculate(target: 60.5, barWeight: 20.5, plates: PlateFixtures.kg)
        #expect(odd.exact?.platesPerSide == [20])
        #expect(odd.exact?.barWeight == 20.5)
        #expect(odd.exact?.total == 60.5)
    }

    @Test("the unit overload uses the standard kg bar and plates")
    func unitOverload() {
        #expect(PlateCalculator.calculate(target: 100, unit: .kg) == kg(100))
        #expect(PlateCalculator.calculate(target: 101, unit: .kg) == kg(101))
        let custom = PlateCalculator.calculate(
            target: 55, unit: .kg, barWeight: 15, plates: PlateFixtures.unlimited(20, 10)
        )
        #expect(custom.exact?.platesPerSide == [20])
        #expect(custom.barWeight == 15)
    }

    @Test("every 2.5 kg step from 20 to 400 is exact and adds up; everything between is not")
    func sweep() {
        // Quarter-kilogram steps, counted in whole numbers to keep the loop exact.
        for quarter in 0...(400 * 4) {
            let target = Double(quarter) / 4
            let result = kg(target)
            let onGrid = quarter >= 80 && (quarter - 80) % 10 == 0
            #expect(result.isExact == onGrid, "\(target)")
            if let exact = result.exact {
                #expect(exact.total == target, "\(target)")
                #expect(20 + 2 * exact.platesPerSide.reduce(0, +) == target, "\(target)")
            }
            if quarter > 80 {
                let stepsBelow = (quarter - 80 - 1) / 10
                #expect(result.below?.total == 20 + 2.5 * Double(stepsBelow), "\(target)")
            } else {
                #expect(result.below == nil, "\(target)")
            }
            let stepsAbove = quarter < 80 ? 0 : (quarter - 80) / 10 + 1
            #expect(result.above?.total == 20 + 2.5 * Double(stepsAbove), "\(target)")
        }
    }

    @Test("with the standard kg set the result is the familiar largest-plate-first loading")
    func equalsLargestFirstForStandardKilograms() {
        // Hundredths of a kilogram per side, in steps of 1.25 kg, up to 250 kg a side.
        for step in 0...200 {
            var rest = step * 125
            var greedy: [Double] = []
            for plate in [2500, 2000, 1500, 1000, 500, 250, 125] {
                while rest >= plate {
                    greedy.append(Double(plate) / 100)
                    rest -= plate
                }
            }
            let target = 20 + 2 * Double(step) * 1.25
            #expect(kg(target).exact?.platesPerSide == greedy, "\(target)")
        }
    }

    @Test("plates are always listed heaviest first with positive counts")
    func ordering() {
        for target in stride(from: 20.0, through: 300.0, by: 2.5) {
            let load = kg(target).exact
            let weights = load?.perSide.map(\.weight) ?? []
            #expect(weights == weights.sorted(by: >), "\(target)")
            #expect(Set(weights).count == weights.count, "\(target)")
            #expect(load?.perSide.allSatisfy { $0.count > 0 } == true, "\(target)")
        }
    }

    @Test("the order of the plate list does not matter")
    func inputOrderIrrelevant() {
        let shuffled = PlateFixtures.unlimited(2.5, 25, 1.25, 10, 20, 5, 15)
        for target in [20.0, 47.5, 100, 101, 142.5, 300] {
            #expect(PlateCalculator.calculate(target: target, barWeight: 20, plates: shuffled) == kg(target))
        }
    }
}

@Suite("PlateCalculator: lb")
struct PlateCalculatorPoundTests {
    func lb(_ target: Double) -> PlateResult {
        PlateCalculator.calculate(target: target, unit: .lb)
    }

    @Test("standard lb bar is 45 and the plates are 45, 35, 25, 10, 5 and 2.5")
    func standardSet() {
        #expect(PlateCalculator.standardBarWeight(for: .lb) == 45)
        #expect(PlateCalculator.standardPlateWeights(for: .lb) == [45, 35, 25, 10, 5, 2.5])
        #expect(PlateFixtures.lb.map(\.weight) == [45, 35, 25, 10, 5, 2.5])
        #expect(PlateFixtures.lb.allSatisfy { $0.pairs == nil })
    }

    @Test("exact lb loads", arguments: [
        (45.0, [Double]()),
        (50.0, [2.5]),
        (95.0, [25.0]),
        (135.0, [45.0]),
        (185.0, [45.0, 25.0]),
        (225.0, [45.0, 45.0]),
        (315.0, [45.0, 45.0, 45.0]),
        (405.0, [45.0, 45.0, 45.0, 45.0]),
        (100.0, [25.0, 2.5]),
    ])
    func exactLoads(_ target: Double, _ plates: [Double]) throws {
        let load = try #require(lb(target).exact)
        #expect(load.platesPerSide == plates)
        #expect(load.total == target)
        #expect(load.barWeight == 45)
    }

    @Test("165 lb is 35 + 25 a side (two plates), not the greedy 45 + 10 + 5 (three)")
    func fewestPlatesBeatsGreedy() {
        #expect(lb(165).exact?.platesPerSide == [35, 25])
        #expect(lb(255).exact?.platesPerSide == [45, 35, 25])
    }

    @Test("137 lb is not achievable: 135 below, 140 above")
    func notAchievable() {
        let result = lb(137)
        #expect(!result.isExact)
        #expect(result.below?.total == 135)
        #expect(result.below?.platesPerSide == [45])
        #expect(result.above?.total == 140)
        #expect(result.above?.platesPerSide == [45, 2.5])
        #expect(result.closest?.total == 135)
    }

    @Test("a target below the 45 lb bar")
    func belowBar() {
        let result = lb(40)
        #expect(result.exact == nil)
        #expect(result.below == nil)
        #expect(result.above?.total == 45)
        #expect(result.isBelowBar)
    }

    @Test("a weight converted from kg is rarely exact in lb")
    func convertedWeight() {
        // 100 kg is 220.46 lb.
        let result = lb(220.46)
        #expect(!result.isExact)
        #expect(result.below?.total == 220)
        #expect(result.above?.total == 225)
        #expect(result.closest?.total == 220)
    }

    @Test("every 5 lb step from 45 to 600 is exact; whole pounds between are not")
    func sweep() {
        for target in 0...600 {
            let result = lb(Double(target))
            let onGrid = target >= 45 && (target - 45) % 5 == 0
            #expect(result.isExact == onGrid, "\(target)")
            if let exact = result.exact {
                #expect(exact.total == Double(target), "\(target)")
            }
        }
    }
}

@Suite("PlateCalculator: plates only")
struct PlateCalculatorPlatesOnlyTests {
    @Test("the target is the sum of the plates on both sides")
    func target() throws {
        let load = try #require(PlateCalculator.platesOnly(target: 200, plates: PlateFixtures.kg).exact)
        #expect(load.platesPerSide == [25, 25, 25, 25])
        #expect(load.total == 200)
        #expect(load.platesWeight == 200)
        #expect(load.barWeight == 0)
        #expect(load.perSideWeight == 100)
    }

    @Test("platesOnly is the same as a bar weight of 0")
    func sameAsZeroBar() {
        for target in [0.0, 5, 41.25, 45, 100, 200, 333] {
            #expect(
                PlateCalculator.platesOnly(target: target, plates: PlateFixtures.kg)
                    == PlateCalculator.calculate(target: target, barWeight: 0, plates: PlateFixtures.kg)
            )
        }
    }

    @Test("an odd total splits into two equal sides when the plates allow")
    func halves() {
        #expect(PlateCalculator.platesOnly(target: 45, plates: PlateFixtures.kg).exact?.platesPerSide == [20, 2.5])
        #expect(PlateCalculator.platesOnly(target: 2.5, plates: PlateFixtures.kg).exact?.platesPerSide == [1.25])
    }

    @Test("a total that cannot be split evenly gives the loads around it")
    func unevenTotal() {
        let result = PlateCalculator.platesOnly(target: 41.25, plates: PlateFixtures.kg)
        #expect(!result.isExact)
        #expect(result.below?.total == 40)
        #expect(result.below?.platesPerSide == [20])
        #expect(result.above?.total == 42.5)
        #expect(result.above?.platesPerSide == [20, 1.25])
    }

    @Test("a leg press with only 20 kg plates moves in 40 kg steps")
    func onlyTwenties() {
        let twenties = PlateFixtures.unlimited(20)
        let result = PlateCalculator.platesOnly(target: 100, plates: twenties)
        #expect(!result.isExact)
        #expect(result.below?.total == 80)
        #expect(result.below?.platesPerSide == [20, 20])
        #expect(result.above?.total == 120)
        #expect(result.above?.platesPerSide == [20, 20, 20])
        #expect(PlateCalculator.platesOnly(target: 160, plates: twenties).exact?.platesPerSide == [20, 20, 20, 20])
    }

    @Test("with four pairs of 20s, 200 kg is out of reach")
    func limitedLegPress() {
        let plates = PlateFixtures.limited((20, 4))
        let result = PlateCalculator.platesOnly(target: 200, plates: plates)
        #expect(!result.isExact)
        #expect(result.below?.total == 160)
        #expect(result.above == nil)
        #expect(result.closest?.total == 160)
        #expect(PlateCalculator.maximumLoad(barWeight: 0, plates: plates) == 160)
    }

    @Test("zero is an exact, empty load; nothing is below it")
    func zero() throws {
        let result = PlateCalculator.platesOnly(target: 0, plates: PlateFixtures.kg)
        let load = try #require(result.exact)
        #expect(load.perSide.isEmpty)
        #expect(load.total == 0)
        #expect(result.below == nil)
        #expect(result.above?.total == 2.5)
        #expect(!result.isBelowBar)
    }

    @Test("a negative target in plates-only mode offers the empty machine")
    func negative() {
        let result = PlateCalculator.platesOnly(target: -10, plates: PlateFixtures.kg)
        #expect(result.exact == nil)
        #expect(result.below == nil)
        #expect(result.above?.total == 0)
        #expect(result.isBelowBar)
    }

    @Test("lb plates on a plate-loaded machine")
    func pounds() {
        #expect(PlateCalculator.platesOnly(target: 360, plates: PlateFixtures.lb).exact?.platesPerSide == [45, 45, 45, 45])
        #expect(PlateCalculator.platesOnly(target: 90, plates: PlateFixtures.lb).exact?.platesPerSide == [45])
    }
}

@Suite("PlateCalculator: limited plates")
struct PlateCalculatorLimitedTests {
    @Test("one pair of 20s and two pairs of 15s: 30 a side is 15 + 15, where greedy gets stuck on the 20")
    func greedyFailsTwentyFifteens() throws {
        let plates = PlateFixtures.limited((20, 1), (15, 2))
        let result = PlateCalculator.calculate(target: 80, barWeight: 20, plates: plates)
        let load = try #require(result.exact)
        #expect(load.perSide == [PlateCount(weight: 15, count: 2)])
        #expect(load.total == 80)
    }

    @Test("one pair of 25s and two pairs of 20s: 40 a side is 20 + 20, where greedy gets stuck on the 25")
    func greedyFailsTwentyFiveTwenties() {
        let plates = PlateFixtures.limited((25, 1), (20, 2))
        let result = PlateCalculator.calculate(target: 100, barWeight: 20, plates: plates)
        #expect(result.exact?.platesPerSide == [20, 20])
    }

    @Test("unlimited plates of awkward sizes: 40 a side from 25s and 20s is 20 + 20")
    func greedyFailsUnlimited() {
        let plates = PlateFixtures.unlimited(25, 20)
        #expect(PlateCalculator.calculate(target: 100, barWeight: 20, plates: plates).exact?.platesPerSide == [20, 20])
        #expect(PlateCalculator.calculate(target: 150, barWeight: 20, plates: plates).exact?.platesPerSide == [25, 20, 20])
        #expect(PlateCalculator.calculate(target: 140, barWeight: 20, plates: plates).exact?.platesPerSide == [20, 20, 20])

        let unreachable = PlateCalculator.calculate(target: 30, barWeight: 20, plates: plates)
        #expect(!unreachable.isExact)
        #expect(unreachable.below?.total == 20)
        #expect(unreachable.above?.total == 60)
        #expect(unreachable.above?.platesPerSide == [20])
    }

    @Test("two plates beat thirteen: 20 + 20 instead of 25 and twelve 1.25s")
    func fewestPlates() {
        let plates = [
            PlateStock(weight: 25, pairs: 1), PlateStock(weight: 20, pairs: 2), PlateStock(weight: 1.25),
        ]
        let result = PlateCalculator.calculate(target: 100, barWeight: 20, plates: plates)
        #expect(result.exact?.platesPerSide == [20, 20])
        #expect(result.exact?.plateCountPerSide == 2)
    }

    @Test("pair counts are never exceeded")
    func countsRespected() {
        let plates = PlateFixtures.limited((20, 1), (10, 1), (5, 2))
        func side(_ weight: Double) -> [Double]? {
            PlateCalculator.calculate(target: 20 + 2 * weight, barWeight: 20, plates: plates).exact?.platesPerSide
        }
        #expect(side(5) == [5])
        #expect(side(10) == [10])
        #expect(side(15) == [10, 5])
        #expect(side(20) == [20])
        #expect(side(25) == [20, 5])
        #expect(side(30) == [20, 10])
        #expect(side(35) == [20, 10, 5])
        #expect(side(40) == [20, 10, 5, 5])
        #expect(side(45) == nil)
        #expect(side(2.5) == nil)
    }

    @Test("when the best pair is used up, the next best loading is found")
    func secondBestWhenShort() {
        let plates = PlateFixtures.limited((25, 1), (10, 3), (5, 1))
        let result = PlateCalculator.calculate(target: 120, barWeight: 20, plates: plates)
        #expect(result.exact?.platesPerSide == [25, 10, 10, 5])
    }

    @Test("beyond everything the gym has: no exact load, nothing above, the full bar below")
    func beyondInventory() {
        let plates = PlateFixtures.limited((25, 2), (10, 1))
        #expect(PlateCalculator.calculate(target: 140, barWeight: 20, plates: plates).exact?.platesPerSide == [25, 25, 10])

        let result = PlateCalculator.calculate(target: 160, barWeight: 20, plates: plates)
        #expect(!result.isExact)
        #expect(result.above == nil)
        #expect(result.below?.total == 140)
        #expect(result.below?.platesPerSide == [25, 25, 10])
        #expect(result.closest?.total == 140)
        #expect(!result.isBelowBar)
    }

    @Test("the heaviest possible load has nothing above it")
    func atTheMaximum() {
        let plates = PlateFixtures.limited((25, 2), (10, 1))
        let result = PlateCalculator.calculate(target: 140, barWeight: 20, plates: plates)
        #expect(result.isExact)
        #expect(result.above == nil)
        #expect(result.below?.total == 120)
    }

    @Test("gaps in a limited set: neighbours can be far away")
    func gaps() {
        let plates = PlateFixtures.limited((25, 1), (20, 1))
        // Reachable per side: 0, 20, 25, 45.
        let result = PlateCalculator.calculate(target: 80, barWeight: 20, plates: plates)
        #expect(!result.isExact)
        #expect(result.below?.total == 70)
        #expect(result.below?.platesPerSide == [25])
        #expect(result.above?.total == 110)
        #expect(result.above?.platesPerSide == [25, 20])
    }

    @Test("maximumLoad adds up limited plates and is nil for an unlimited supply")
    func maximumLoad() {
        #expect(PlateCalculator.maximumLoad(barWeight: 20, plates: PlateFixtures.limited((25, 2), (10, 1))) == 140)
        #expect(PlateCalculator.maximumLoad(barWeight: 20, plates: []) == 20)
        #expect(PlateCalculator.maximumLoad(barWeight: 0, plates: PlateFixtures.limited((1.25, 3))) == 7.5)
        #expect(PlateCalculator.maximumLoad(barWeight: 20, plates: PlateFixtures.kg) == nil)
        #expect(PlateCalculator.maximumLoad(
            barWeight: 20, plates: [PlateStock(weight: 25, pairs: 2), PlateStock(weight: 5)]
        ) == nil)
    }

    @Test("a mixed set: limited big plates, unlimited change plates")
    func mixedSupply() {
        let plates = [
            PlateStock(weight: 20, pairs: 2), PlateStock(weight: 10, pairs: 1),
            PlateStock(weight: 2.5), PlateStock(weight: 1.25),
        ]
        // 55 a side: 20 + 20 + 10 + 2.5 + 2.5.
        let result = PlateCalculator.calculate(target: 130, barWeight: 20, plates: plates)
        #expect(result.exact?.platesPerSide == [20, 20, 10, 2.5, 2.5])
        #expect(result.above?.total == 132.5)
    }

    @Test("plateCount counts single plates: an odd one cannot be paired")
    func plateCountInitializer() {
        #expect(PlateStock(weight: 20, plateCount: 4).pairs == 2)
        #expect(PlateStock(weight: 20, plateCount: 5).pairs == 2)
        #expect(PlateStock(weight: 20, plateCount: 1).pairs == 0)
        #expect(PlateStock(weight: 20, plateCount: 0).pairs == 0)
        #expect(PlateStock(weight: 20, plateCount: -3).pairs == 0)
        #expect(PlateStock(weight: 20).pairs == nil)
    }
}

@Suite("PlateCalculator: numbers and input cleaning")
struct PlateCalculatorInputTests {
    @Test("0.1 + 0.2 is a clean 0.3")
    func pointOnePlusPointTwo() throws {
        let target = 0.1 + 0.2
        #expect(target != 0.3)
        let result = PlateCalculator.platesOnly(target: target, plates: PlateFixtures.unlimited(0.15))
        let load = try #require(result.exact)
        #expect(load.perSide == [PlateCount(weight: 0.15, count: 1)])
        #expect(load.total == 0.3)
    }

    @Test("a target reached by adding 0.1 twenty-five times is still exact")
    func accumulatedTarget() {
        var target = 20.0
        for _ in 0..<25 { target += 0.1 }
        #expect(target != 22.5)
        let result = PlateCalculator.calculate(target: target, barWeight: 20, plates: PlateFixtures.kg)
        #expect(result.exact?.platesPerSide == [1.25])
        #expect(result.exact?.total == 22.5)
    }

    @Test("totals carry no floating-point drift")
    func noDrift() throws {
        let result = PlateCalculator.platesOnly(target: 15.4, plates: PlateFixtures.unlimited(1.1))
        let load = try #require(result.exact)
        #expect(load.perSide == [PlateCount(weight: 1.1, count: 7)])
        #expect(load.total == 15.4)
        #expect(load.perSideWeight == 7.7)
        // The naive sum drifts, which is why the calculator counts in hundredths.
        #expect((0..<14).reduce(0.0) { sum, _ in sum + 1.1 } != 15.4)
    }

    @Test("a target matches to the hundredth")
    func tolerance() {
        let near = PlateCalculator.calculate(target: 100.004, barWeight: 20, plates: PlateFixtures.kg)
        #expect(near.isExact)
        #expect(near.exact?.total == 100)
        #expect(near.target == 100.004)

        let off = PlateCalculator.calculate(target: 100.006, barWeight: 20, plates: PlateFixtures.kg)
        #expect(!off.isExact)
        #expect(off.below?.total == 100)
        #expect(off.above?.total == 102.5)
    }

    @Test("fractional plates of 0.25 and 0.5 kg")
    func fractionalPlates() {
        let plates = PlateFixtures.unlimited(25, 20, 15, 10, 5, 2.5, 1.25, 0.5, 0.25)
        #expect(PlateCalculator.calculate(target: 100.5, barWeight: 20, plates: plates).exact?.platesPerSide == [25, 15, 0.25])
        #expect(PlateCalculator.calculate(target: 101, barWeight: 20, plates: plates).exact?.platesPerSide == [25, 15, 0.5])
        #expect(PlateCalculator.calculate(target: 101.5, barWeight: 20, plates: plates).exact?.platesPerSide == [25, 15, 0.5, 0.25])
    }

    @Test("no plates: only the bare bar can be loaded")
    func noPlates() {
        let atBar = PlateCalculator.calculate(target: 20, barWeight: 20, plates: [])
        #expect(atBar.exact?.isBarOnly == true)
        #expect(atBar.below == nil)
        #expect(atBar.above == nil)

        let over = PlateCalculator.calculate(target: 60, barWeight: 20, plates: [])
        #expect(!over.isExact)
        #expect(over.below?.total == 20)
        #expect(over.above == nil)
        #expect(over.closest?.total == 20)

        let under = PlateCalculator.calculate(target: 10, barWeight: 20, plates: [])
        #expect(under.below == nil)
        #expect(under.above?.total == 20)
    }

    @Test("unusable plates are ignored: zero, negative, NaN, infinite, too heavy, no pairs")
    func unusablePlates() {
        let plates = [
            PlateStock(weight: 0), PlateStock(weight: -5), PlateStock(weight: .nan),
            PlateStock(weight: .infinity), PlateStock(weight: 20_000), PlateStock(weight: 0.001),
            PlateStock(weight: 25, pairs: 0), PlateStock(weight: 15, pairs: -2),
            PlateStock(weight: 20),
        ]
        let result = PlateCalculator.calculate(target: 100, barWeight: 20, plates: plates)
        #expect(result.exact?.platesPerSide == [20, 20])
        #expect(result.below?.total == 60)
        #expect(result.above?.total == 140)
        #expect(PlateCalculator.normalized(plates) == [PlateCalculator.Size(weight: 20, units: 2000, pairs: nil)])
    }

    @Test("entries of the same weight are added together")
    func duplicatesMerge() {
        let one = PlateFixtures.limited((20, 1))
        let two = PlateFixtures.limited((20, 1), (20, 1))
        #expect(PlateCalculator.calculate(target: 100, barWeight: 20, plates: one).exact == nil)
        #expect(PlateCalculator.calculate(target: 100, barWeight: 20, plates: one).below?.total == 60)
        #expect(PlateCalculator.calculate(target: 100, barWeight: 20, plates: two).exact?.platesPerSide == [20, 20])

        let withUnlimited = [PlateStock(weight: 20, pairs: 1), PlateStock(weight: 20)]
        #expect(PlateCalculator.calculate(target: 180, barWeight: 20, plates: withUnlimited).exact?.plateCountPerSide == 4)
        #expect(PlateCalculator.maximumLoad(barWeight: 20, plates: withUnlimited) == nil)
    }

    @Test("a negative or non-finite bar weight counts as no bar")
    func badBarWeight() {
        for bar in [-20.0, .nan, .infinity, -.infinity] {
            let result = PlateCalculator.calculate(target: 50, barWeight: bar, plates: PlateFixtures.kg)
            #expect(result.barWeight == 0)
            #expect(result.exact?.platesPerSide == [25])
            #expect(result.exact?.barWeight == 0)
        }
    }

    @Test("a non-finite or oversized target gives a result without loads", arguments: [
        Double.nan, .infinity, -.infinity, 10_000.01, 1e300, -1e300,
    ])
    func unsupportedTarget(_ target: Double) {
        let result = PlateCalculator.calculate(target: target, barWeight: 20, plates: PlateFixtures.kg)
        #expect(result.exact == nil)
        #expect(result.below == nil)
        #expect(result.above == nil)
        #expect(result.closest == nil)
        #expect(!result.isExact)
        #expect(!result.isBelowBar)
        #expect(result.barWeight == 20)
    }

    @Test("the largest supported target is 10 000 and is answered quickly")
    func largestTarget() throws {
        #expect(PlateCalculator.maximumWeight == 10_000)
        let result = PlateCalculator.calculate(target: 10_000, barWeight: 20, plates: PlateFixtures.kg)
        let load = try #require(result.exact)
        #expect(load.total == 10_000)
        #expect(load.perSide == [PlateCount(weight: 25, count: 199), PlateCount(weight: 15, count: 1)])
        #expect(result.above?.total == 10_002.5)
    }

    @Test("an absurd plate list that would need a huge search gives a result without loads")
    func searchLimit() {
        // 17 plate sizes with a common divisor of one hundredth, in unlimited supply.
        let plates = (1...17).map { PlateStock(weight: Double($0) / 100) }
        let result = PlateCalculator.platesOnly(target: 10_000, plates: plates)
        #expect(result.exact == nil)
        #expect(result.below == nil)
        #expect(result.above == nil)
        // The same plates are fine for a sane target.
        #expect(PlateCalculator.platesOnly(target: 1, plates: plates).exact?.platesPerSide == [0.17, 0.17, 0.16])
    }

    @Test("PlateLoad sorts its plates, drops empty entries and adds up in hundredths")
    func plateLoadInitializer() {
        let load = PlateLoad(barWeight: 20, perSide: [
            PlateCount(weight: 1.1, count: 3), PlateCount(weight: 25, count: 0),
            PlateCount(weight: 10, count: 1), PlateCount(weight: 5, count: -1),
        ])
        #expect(load.perSide == [PlateCount(weight: 10, count: 1), PlateCount(weight: 1.1, count: 3)])
        #expect(load.platesPerSide == [10, 1.1, 1.1, 1.1])
        #expect(load.perSideWeight == 13.3)
        #expect(load.total == 46.6)
        #expect(load.plateCountPerSide == 4)
        #expect(PlateLoad(barWeight: -5, perSide: []).total == 0)
        #expect(PlateLoad(barWeight: 20, perSide: []).isBarOnly)
    }

    @Test("PlateStock, PlateCount and PlateLoad are Codable; unlimited pairs are left out of the JSON")
    func codable() throws {
        let limited = PlateStock(weight: 2.5, pairs: 3)
        let unlimited = PlateStock(weight: 20)
        #expect(try TestJSON.roundTrip(limited) == limited)
        #expect(try TestJSON.roundTrip(unlimited) == unlimited)
        #expect(try TestJSON.string(limited) == #"{"pairs":3,"weight":2.5}"#)
        #expect(try TestJSON.string(unlimited) == #"{"weight":20}"#)
        #expect(try TestJSON.roundTrip(PlateFixtures.kg) == PlateFixtures.kg)

        let load = try #require(PlateCalculator.calculate(target: 102.5, unit: .kg).exact)
        #expect(try TestJSON.roundTrip(load) == load)
        #expect(try TestJSON.string(PlateCount(weight: 25, count: 2)) == #"{"count":2,"weight":25}"#)
    }

    @Test("the public types are Sendable and Hashable")
    func conformances() {
        requireSendable(PlateStock.self)
        requireSendable(PlateCount.self)
        requireSendable(PlateLoad.self)
        requireSendable(PlateResult.self)
        let results: Set<PlateResult> = [
            PlateCalculator.calculate(target: 100, unit: .kg),
            PlateCalculator.calculate(target: 100, unit: .kg),
            PlateCalculator.calculate(target: 100, unit: .lb),
        ]
        #expect(results.count == 2)
    }
}
