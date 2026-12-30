import BodyMapKit
import Foundation
import LiftCore
import MotionKit
import Testing

@Test("The figure and the body map badge light the same muscles", arguments: Movement.all)
func figureAndBadgeAgree(_ m: Movement) throws {
    let badge: MuscleFocus
    if let id = m.exerciseID {
        let exercise = try #require(SeedData.exercise(id: id))
        badge = .of(exerciseID: id, group: exercise.muscleGroup)
    } else {
        badge = MuscleFocus(m.muscles)
    }
    let scene = m.scene(atProgress: 0)
    #expect(Set(scene.primary.map(BodyMuscle.init)) == Set(badge.main), "\(m.id)")
    #expect(Set(scene.secondary.map(BodyMuscle.init)).subtracting(badge.main) == Set(badge.helping), "\(m.id)")
}

@Test("Every seeded exercise is in the table, and its main muscles count for its group")
func tableIsComplete() {
    for name in SeedData.exerciseNames {
        guard let id = SeedData.exerciseID(named: name), let exercise = SeedData.exercise(id: id) else {
            Issue.record("\(name) is not seeded")
            continue
        }
        guard let use = MuscleUse.seed[id] else {
            Issue.record("\(name) has no muscles")
            continue
        }
        #expect(use.main.contains { $0.group == exercise.muscleGroup }, "\(name)")
        #expect(Set(use.main).isDisjoint(with: use.helping), "\(name)")
    }
    #expect(MuscleUse.seed.count == SeedData.exerciseNames.count)
}

@Test("A custom exercise follows its group")
func customExercises() {
    for group in MuscleGroup.allCases {
        let use = MuscleUse.of(exerciseID: UUID(), group: group)
        #expect(use == .byGroup(group))
        #expect(use.main.allSatisfy { $0.group == group })
        #expect(use.main.isEmpty == (group == .other))
    }
    #expect(MuscleFocus.of(exerciseID: nil, group: .back).main == [.lats, .upperBack])
}

@Test("Settled muscles of the leg press and the pushdown")
func settled() {
    typealias ID = SeedData.ExerciseID
    let press = MuscleFocus.of(exerciseID: ID.legPress, group: .quads)
    #expect(press.main == [.quads, .glutes] && press.helping == [.hamstrings])
    let pushdown = MuscleFocus.of(exerciseID: ID.tricepsRopePushdown, group: .triceps)
    #expect(pushdown.main == [.triceps] && pushdown.helping.isEmpty)
}

@Test("Movements are found by seed exercise and by their stable id")
func lookup() {
    for m in Movement.all {
        #expect(Movement.withID(m.id)?.name == m.name)
        if let id = m.exerciseID { #expect(Movement.for(exerciseID: id)?.id == m.id) }
        // The id is the catalogue name in kebab case, so it stays as stable as the name.
        let slug = m.name.lowercased().split { !($0.isLetter || $0.isNumber) }.joined(separator: "-")
        #expect(m.id == slug)
    }
    #expect(Set(Movement.all.map(\.id)).count == Movement.all.count)
    #expect(Movement.all.filter { $0.exerciseID == nil }.map(\.id) == ["barbell-back-squat"])
    #expect(Movement.for(exerciseID: UUID()) == nil)
    #expect(Movement.withID("no-such-movement") == nil)
}

@Test("Every seeded exercise has a movement")
func everySeedExerciseMoves() {
    #expect(SeedData.exerciseIDs.count == 36)
    let missing = SeedData.exerciseIDs.filter { Movement.for(exerciseID: $0) == nil }.compactMap { SeedData.exerciseName(id: $0) }
    #expect(missing.isEmpty, "No movement for: \(missing.joined(separator: ", "))")
}
