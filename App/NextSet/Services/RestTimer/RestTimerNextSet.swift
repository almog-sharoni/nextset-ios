import LiftCore
import LiftData
import UIKit

/// What the Lock Screen says about the set that comes after a rest (docs/DESIGN.md 6.6), with the
/// picture of its exercise written into the App Group for the widget extension.
@MainActor
enum RestTimerNextSet {
    static func make(for timer: RestTimerState, services: AppServices) -> RestTimerAttributes.ContentState.NextSet? {
        guard let workoutID = timer.workoutID, let workout = try? services.workouts.workout(id: workoutID) else {
            return nil
        }
        let entries = workout.exercises.sorted { $0.order < $1.order }
        // The next set of the same exercise, else the first one that is open anywhere.
        let ordered = entries.filter { $0.id == timer.workoutExerciseID } + entries
        for entry in ordered {
            let sets = entry.sets.sorted { $0.order < $1.order }
            guard let index = sets.firstIndex(where: { $0.completedAt == nil }) else { continue }
            guard let exercise = try? services.exercises.exercise(id: entry.exerciseID) else { return nil }
            let set = sets[index]
            return RestTimerAttributes.ContentState.NextSet(
                exerciseName: exercise.name,
                number: max(sets[...index].filter { $0.type != .warmup }.count, 1),
                values: SetPresenter.summary(weightKg: set.weightKg, reps: set.reps, unit: services.settings.weightUnit),
                colorHex: workout.colorHex,
                picture: picture(of: ExerciseVisual(exercise), colorHex: workout.colorHex)
            )
        }
        return nil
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
