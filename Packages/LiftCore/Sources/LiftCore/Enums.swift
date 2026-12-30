import Foundation

// MARK: - Lenient decoding

/// A `String`-backed enum whose decoding never throws.
///
/// Backups written by a newer version of the app may contain raw values this version does not know.
/// Restoring such a backup must not fail (ARCHITECTURE 3.1), so every LiftCore enum conforms to this
/// protocol: an unknown raw value, or a value that is not a string at all, decodes to
/// ``unknownFallback``.
///
/// Encoding is the standard single-value string encoding of the raw value.
public protocol LenientStringEnum: RawRepresentable, CaseIterable, Codable, Hashable, Sendable
where RawValue == String {
    /// The case used when a decoded raw value is unknown to this version of the app.
    static var unknownFallback: Self { get }
}

extension LenientStringEnum {
    /// Creates a value from an optional raw value, falling back to ``unknownFallback`` when the raw
    /// value is `nil` or unknown.
    ///
    /// Use this wherever a raw string comes from storage (SwiftData stores enums as raw strings).
    public init(lenient rawValue: String?) {
        self = rawValue.flatMap(Self.init(rawValue:)) ?? Self.unknownFallback
    }

    /// Decodes the raw value leniently: anything that is not a known raw value becomes
    /// ``unknownFallback``. This initializer never throws for a malformed value.
    public init(from decoder: any Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self.init(lenient: raw)
    }
}

// MARK: - Exercise classification

/// The main muscle group an exercise trains. Used for swap suggestions and the weekly review.
public enum MuscleGroup: String, LenientStringEnum {
    case chest
    case back
    case shoulders
    case sideDelts
    case rearDelts
    case biceps
    case triceps
    case forearms
    case quads
    case hamstrings
    case glutes
    case calves
    case abs
    case other

    /// Unknown muscle groups decode to ``other``.
    public static let unknownFallback: MuscleGroup = .other
}

/// The kind of equipment an exercise is done on.
public enum Equipment: String, LenientStringEnum {
    case machine
    case cable
    case dumbbell
    case barbell
    case kettlebell
    case bodyweight
    case smithMachine
    case band
    case other

    /// Unknown equipment decodes to ``other``.
    public static let unknownFallback: Equipment = .other
}

/// How the logged weight of an exercise is to be read.
public enum LoadType: String, LenientStringEnum {
    /// The logged weight is the whole load (machine stack, one dumbbell held with both hands, …).
    case total
    /// The logged weight is held in each hand.
    case perHand
    /// The logged weight is moved by each leg.
    case perLeg
    /// Only the plates are logged; the sled or bar is not counted.
    case platesOnly
    /// The logged weight helps the lifter (assisted pull-up machine). Less weight is progress.
    case assistance

    /// Unknown load types decode to ``total``.
    public static let unknownFallback: LoadType = .total

    /// `true` when a lower logged weight means progress (SPEC: "For assistance, less weight is progress").
    public var lessWeightIsProgress: Bool { self == .assistance }
}

// MARK: - Workout

/// The type of a logged set. Only working sets count towards progression.
public enum SetType: String, LenientStringEnum {
    case warmup
    case working
    case drop
    case failure

    /// Unknown set types decode to ``working``.
    public static let unknownFallback: SetType = .working

    /// `true` only for ``working`` (SPEC: "Only working sets count towards progression").
    public var countsTowardsProgression: Bool { self == .working }
}

/// Whether a workout is still being logged or has been finished.
public enum WorkoutStatus: String, LenientStringEnum {
    /// The workout is in progress. At most one workout is open at a time.
    case open
    /// The workout was finished.
    case done

    /// Unknown statuses decode to ``open``. ``WorkoutRecord`` is more careful when it is decoded: a
    /// workout with an unknown or missing status that has an end time is read as ``done``.
    public static let unknownFallback: WorkoutStatus = .open
}

/// The built-in cardio types. ``CardioRecord/type`` stores one of these raw values or a custom name.
public enum CardioType: String, LenientStringEnum {
    case walk
    /// New in the redesigned app. An older app keeps and exports the value as it is and shows it as a typed name.
    case run
    case treadmill
    case bike
    case elliptical
    case stairs
    case rower
    case swim
    case other

    /// Unknown cardio types decode to ``other``.
    public static let unknownFallback: CardioType = .other
}

// MARK: - Body and units

/// What a body measurement measures.
public enum MeasurementKind: String, LenientStringEnum {
    /// Body weight in kg.
    case weight
    /// Waist circumference in cm.
    case waist
    /// A measurement this version of the app does not know (a kind written by a newer version, by a
    /// converter, or a typo). Its value has no known unit. It is kept and exported as it is, and
    /// **never** read as a body weight or a waist: the trends and the weekly review ignore it.
    case other

    /// Unknown kinds decode to ``other``, so that a number of an unknown kind never turns into a
    /// body weight.
    public static let unknownFallback: MeasurementKind = .other
}

/// The unit weights are displayed in. Weights are always stored in kg and converted only for display.
public enum WeightUnit: String, LenientStringEnum {
    case kg
    case lb

    /// Unknown units decode to ``kg``.
    public static let unknownFallback: WeightUnit = .kg
}
