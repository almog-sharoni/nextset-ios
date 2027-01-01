import MotionKit

/// The place on the path (0 = start, 1 = turning point) at which a still picture of the 3D body tells the most: for
/// lists, widgets and in place of the movement with Reduce Motion. The flat figure keeps its own `Movement.still`.
///
/// The turning point, unless the small pictures showed the muscle or the exercise better elsewhere (D-771).
public enum TellingMoment {
    public static let progress: [String: Double] = [
        "chest-press-machine": 0.3,
        "incline-chest-press-machine": 0.5,
        "wide-grip-lat-pulldown": 1,
        "neutral-grip-lat-pulldown": 1,
        "seated-cable-row": 1,
        "one-arm-db-row": 1,
        "chest-supported-db-row": 1,
        "db-bench-press": 1,
        "incline-db-press": 1,
        "shoulder-press-machine": 0.3,
        "seated-db-shoulder-press": 0.3,
        "assisted-pull-up": 0.5,
        "triceps-pushdown-bar": 0.5,
        "overhead-db-extension": 0.7,
        "triceps-rope-pushdown": 0.5,
        "db-biceps-curl": 0.5,
        "hammer-curl": 0.5,
        "cable-curl": 0.5,
        "seated-curl": 0.5,
        "standing-lateral-raises": 1,
        "seated-lateral-raises": 1,
        "cable-lateral-raises": 1,
        "total-abdominal": 0.5,
        "cable-crunch": 0.5,
        "reverse-crunch": 1,
        "barbell-back-squat": 1,
        "45-incline-leg-press": 1,
        "leg-press": 1,
        "goblet-squat": 1,
        "hack-squat": 1,
        "leg-extension": 1,
        "single-leg-extension": 1,
        "seated-leg-curl": 0.5,
        "lying-leg-curl": 0.5,
        "standing-calf-raises": 1,
        "seated-calf-raises": 1,
        "calf-raises-on-the-leg-press": 1,
    ]

    /// The turning point for a movement that is not in the table.
    public static func progress(of movement: Movement) -> Double { progress[movement.id] ?? 1 }
}
