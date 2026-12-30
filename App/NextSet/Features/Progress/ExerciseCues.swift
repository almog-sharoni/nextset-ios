import Foundation

/// One line on how to do a movement, in the words of a person (docs/DESIGN.md 6.3). Shortened from the cue of each
/// movement in MotionKit; a movement without one here shows no line.
enum ExerciseCue {
    static func text(for movementID: String) -> LocalizedStringResource? {
        switch movementID {
        case "assisted-pull-up": LocalizedStringResource("Pull your chest towards the bar, then lower yourself slowly.", comment: "One exercise: how to do the movement assisted-pull-up")
        case "barbell-back-squat": LocalizedStringResource("Sit down between your heels, then stand up with a straight back.", comment: "One exercise: how to do the movement barbell-back-squat")
        case "cable-crunch": LocalizedStringResource("Hips still, curl your elbows down to your knees.", comment: "One exercise: how to do the movement cable-crunch")
        case "cable-curl": LocalizedStringResource("Elbows at your ribs, curl to your shoulders and lower slowly.", comment: "One exercise: how to do the movement cable-curl")
        case "cable-lateral-raises": LocalizedStringResource("Lead with the elbow out to shoulder height.", comment: "One exercise: how to do the movement cable-lateral-raises")
        case "calf-raises-on-the-leg-press": LocalizedStringResource("Let the toes come back, then press with the balls of your feet.", comment: "One exercise: how to do the movement calf-raises-on-the-leg-press")
        case "chest-press-machine": LocalizedStringResource("Push until your arms are almost straight, then slowly back.", comment: "One exercise: how to do the movement chest-press-machine")
        case "chest-supported-db-row": LocalizedStringResource("Chest on the pad, pull your elbows back past your body.", comment: "One exercise: how to do the movement chest-supported-db-row")
        case "db-bench-press": LocalizedStringResource("Lower to the sides of your chest, then push up.", comment: "One exercise: how to do the movement db-bench-press")
        case "db-biceps-curl": LocalizedStringResource("Elbows stay at your sides, only your forearms move.", comment: "One exercise: how to do the movement db-biceps-curl")
        case "goblet-squat": LocalizedStringResource("Hold the weight at your chest and sit down between your heels.", comment: "One exercise: how to do the movement goblet-squat")
        case "hack-squat": LocalizedStringResource("Back flat on the pad, go down, then push through your feet.", comment: "One exercise: how to do the movement hack-squat")
        case "hammer-curl": LocalizedStringResource("Thumbs up the whole way, elbows at your sides.", comment: "One exercise: how to do the movement hammer-curl")
        case "incline-chest-press-machine": LocalizedStringResource("Press up and slightly together until your arms are almost straight.", comment: "One exercise: how to do the movement incline-chest-press-machine")
        case "incline-db-press": LocalizedStringResource("Lower to your upper chest, then press up.", comment: "One exercise: how to do the movement incline-db-press")
        case "45-incline-leg-press": LocalizedStringResource("Lower until your knees are bent well, then push without locking them.", comment: "One exercise: how to do the movement 45-incline-leg-press")
        case "leg-extension": LocalizedStringResource("Back on the seat, straighten your knees and lower slowly.", comment: "One exercise: how to do the movement leg-extension")
        case "leg-press": LocalizedStringResource("Lower to a right angle, hips and back stay on the seat.", comment: "One exercise: how to do the movement leg-press")
        case "lying-leg-curl": LocalizedStringResource("Hips on the pad, curl the roller towards you.", comment: "One exercise: how to do the movement lying-leg-curl")
        case "neutral-grip-lat-pulldown": LocalizedStringResource("Drive your elbows down until the handle reaches your upper chest.", comment: "One exercise: how to do the movement neutral-grip-lat-pulldown")
        case "one-arm-db-row": LocalizedStringResource("Pull your elbow back towards your hip, then lower slowly.", comment: "One exercise: how to do the movement one-arm-db-row")
        case "overhead-db-extension": LocalizedStringResource("Elbows stay up, lower behind your head and straighten.", comment: "One exercise: how to do the movement overhead-db-extension")
        case "reverse-crunch": LocalizedStringResource("Lower back down, curl your hips and bring the knees to your chest.", comment: "One exercise: how to do the movement reverse-crunch")
        case "seated-cable-row": LocalizedStringResource("Chest tall, pull to your lower ribs without rocking.", comment: "One exercise: how to do the movement seated-cable-row")
        case "seated-calf-raises": LocalizedStringResource("Drop your heels low, then rise as high as you can.", comment: "One exercise: how to do the movement seated-calf-raises")
        case "seated-curl": LocalizedStringResource("Back on the pad, turn your palms up as you curl.", comment: "One exercise: how to do the movement seated-curl")
        case "seated-db-shoulder-press": LocalizedStringResource("Sit tall and press up until your arms are almost straight.", comment: "One exercise: how to do the movement seated-db-shoulder-press")
        case "seated-lateral-raises": LocalizedStringResource("Raise your elbows to shoulder height without swinging.", comment: "One exercise: how to do the movement seated-lateral-raises")
        case "seated-leg-curl": LocalizedStringResource("Back on the seat, curl the roller down and under.", comment: "One exercise: how to do the movement seated-leg-curl")
        case "shoulder-press-machine": LocalizedStringResource("Press up until your arms are almost straight, without arching.", comment: "One exercise: how to do the movement shoulder-press-machine")
        case "single-leg-extension": LocalizedStringResource("Hips square, straighten one knee and lower slowly.", comment: "One exercise: how to do the movement single-leg-extension")
        case "standing-calf-raises": LocalizedStringResource("Let your heels sink, then rise as high as you can.", comment: "One exercise: how to do the movement standing-calf-raises")
        case "standing-lateral-raises": LocalizedStringResource("Soft elbows, lift out to shoulder height.", comment: "One exercise: how to do the movement standing-lateral-raises")
        case "total-abdominal": LocalizedStringResource("Stay on the seat and curl your ribs towards your hips.", comment: "One exercise: how to do the movement total-abdominal")
        case "triceps-pushdown-bar": LocalizedStringResource("Elbows beside your ribs, push down until your arms are straight.", comment: "One exercise: how to do the movement triceps-pushdown-bar")
        case "triceps-rope-pushdown": LocalizedStringResource("Elbows beside your ribs, push down and spread the rope.", comment: "One exercise: how to do the movement triceps-rope-pushdown")
        case "wide-grip-lat-pulldown": LocalizedStringResource("Pull the bar to your upper chest, elbows down.", comment: "One exercise: how to do the movement wide-grip-lat-pulldown")
        default: nil
        }
    }
}
