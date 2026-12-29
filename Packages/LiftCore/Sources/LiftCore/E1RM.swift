import Foundation

/// Estimated one-rep max (e1RM): the weight the lifter could probably lift once, estimated from a
/// set of several reps.
///
/// The estimate is the Epley formula `weight × (1 + reps / 30)`, with one rep giving the weight
/// itself. It is **not defined** (returns `nil`) when:
/// - the exercise's load type is ``LoadType/assistance`` (the logged weight helps the lifter, so a
///   heavier "max" would be worse, not better);
/// - the reps are below 1 or above ``maximumReps`` (15): the formula is not reliable for long sets;
/// - the weight is not a positive finite number (a body-weight set logged as 0 kg has no e1RM).
///
/// The estimate is in the same terms as the logged weight: for ``LoadType/perHand`` it is the
/// estimated max per hand, for ``LoadType/platesOnly`` the plates only.
public enum E1RM {
    /// The highest rep count for which an estimate is given.
    public static let maximumReps = 15

    /// The estimated one-rep max for a weight lifted for a number of reps.
    /// - Parameters:
    ///   - weightKg: The weight of the set in kg.
    ///   - reps: The reps done.
    ///   - loadType: The exercise's load type; ``LoadType/total`` by default.
    /// - Returns: The estimate in kg, or `nil` when it is not defined (see ``E1RM``).
    public static func estimate(weightKg: Double, reps: Int, loadType: LoadType = .total) -> Double? {
        guard loadType != .assistance else { return nil }
        guard weightKg.isFinite, weightKg > 0 else { return nil }
        guard reps >= 1, reps <= maximumReps else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }

    /// The estimated one-rep max of a logged set, whatever its type and done state.
    /// - Parameters:
    ///   - set: The set. Its weight and reps must both be recorded.
    ///   - loadType: The exercise's load type.
    /// - Returns: The estimate in kg, or `nil` when weight or reps are missing or the estimate is
    ///   not defined (see ``E1RM``).
    public static func estimate(for set: SetRecord, loadType: LoadType) -> Double? {
        guard let weightKg = set.weightKg, let reps = set.reps else { return nil }
        return estimate(weightKg: weightKg, reps: reps, loadType: loadType)
    }
}
