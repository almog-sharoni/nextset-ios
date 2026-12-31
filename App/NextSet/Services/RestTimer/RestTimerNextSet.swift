import LiftCore
import LiftData
import UIKit

/// What the Lock Screen says about the set that comes after a rest (docs/DESIGN.md 6.6), with the
/// picture of its exercise written into the App Group for the widget extension.
@MainActor
enum RestTimerNextSet {
    static func make(for timer: RestTimerState, services: AppServices) -> RestTimerAttributes.ContentState.NextSet? {
        guard let workoutID = timer.workoutID, let logged = try? services.workouts.logged(workoutID),
              let next = logged.upcomingSet(after: timer),
              let set = logged.workout.exercises.lazy.flatMap(\.sets).first(where: { $0.id == next.setID }),
              let exercise = try? services.exercises.exercise(id: next.exerciseID)
        else { return nil }
        return RestTimerAttributes.ContentState.NextSet(
            exerciseName: exercise.name,
            number: next.number ?? 1,
            values: WorkoutWords.result(of: set, exercise: exercise, unit: services.settings.weightUnit),
            colorHex: logged.workout.colorHex,
            picture: picture(of: ExerciseVisual(exercise), colorHex: logged.workout.colorHex)
        )
    }

    /// The name of the picture file of an exercise, drawn when it is not there yet; `nil` without a
    /// figure or without the App Group.
    private static func picture(of visual: ExerciseVisual, colorHex: String) -> String? {
        guard let movement = visual.movement, let folder = RestTimerAttributes.ContentState.pictureFolder else {
            return nil
        }
        let name = "\(movement.id)-\(colorHex.filter(\.isHexDigit)).png"
        let file = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: file.path) { return name }
        let key = ThumbnailKey(
            subject: .person(movement.id, room: 1.18),
            side: 64,
            colors: VisualColors(dark: true, workout: WorkoutColors(hex: colorHex)),
            scale: 3
        )
        guard let data = ThumbnailCache.draw(key)?.pngData() else { return nil }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            return nil
        }
        return name
    }
}
