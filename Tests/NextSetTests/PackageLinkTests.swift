import Foundation
import LiftCore
import Testing

/// Proves that the LiftCore package is reachable from the app-hosted test bundle
/// (module found at compile time, symbols found in the app binary at load time).
@Suite("LiftCore is reachable from the app test bundle")
struct PackageLinkTests {
    @Test("LiftCore enums answer")
    func enums() {
        #expect(LoadType.assistance.lessWeightIsProgress)
        #expect(!LoadType.total.lessWeightIsProgress)
        #expect(SetType.working.countsTowardsProgression)
        #expect(!SetType.warmup.countsTowardsProgression)
    }

    @Test("LiftCore lenient decoding answers")
    func lenientEnums() {
        #expect(SetType(lenient: "a type from the future") == .working)
        #expect(MuscleGroup(lenient: nil) == .other)
        #expect(WeightUnit(lenient: "lb") == .lb)
    }
}
