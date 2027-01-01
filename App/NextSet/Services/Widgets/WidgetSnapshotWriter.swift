import Foundation
import LiftCore
import LiftData
import MotionKit
import SwiftUI
import UIKit
import WidgetKit
import os

/// Writes what the widgets show: the snapshot in the App Group and the pictures of the persons. The extension only
/// reads them.
@MainActor
enum WidgetSnapshotWriter {
    private static let log = Logger(subsystem: "NextSet", category: "widgets")

    /// Writes the current state and asks the system to draw the widgets again when something changed.
    static func refresh(_ services: AppServices) {
        guard let file = WidgetSnapshotFile.shared else { return }
        do {
            guard try file.write(snapshot(services, pictureFolder: file.pictureFolder)) else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.today)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.week)
        } catch {
            // The widgets keep what they had; the screens of the app show a store that cannot be read.
            log.error("Widget snapshot not written: \(String(describing: error), privacy: .public)")
        }
    }

    /// The snapshot of the store as it is now, read the way the Today screen reads it.
    /// - Parameter pictureFolder: Where missing pictures are drawn; `nil` for none.
    static func snapshot(
        _ services: AppServices, calendar: Calendar = .current, pictureFolder: URL?
    ) throws -> WidgetSnapshot {
        let content = try TodayController(services: services, calendar: calendar).load()
        let today = TodayDay(content)
        // "Take it easy today" is about today: the other days are written as they usually are.
        var usual: [PlanDayPreview] = []
        if content.notFeelingWell, let plan = content.plan {
            usual = try services.workouts.previews(
                plan: plan.id, notFeelingWell: false, isDeload: content.isDeload, now: content.now
            )
        }
        func picture(_ exercise: ExerciseRecord?, _ colorHex: String) -> String? {
            guard let exercise, let pictureFolder else { return nil }
            return draw(ExerciseVisual(exercise), colorHex: colorHex, into: pictureFolder)
        }

        let planDays = content.plan?.orderedDays ?? []
        let days = planDays.enumerated().map { index, day in
            var preview = content.preview(of: day.id)
            if day.id != content.dueStatus?.id {
                preview = usual.first { $0.id == day.id } ?? preview
            }
            let items = preview?.items ?? []
            return WidgetSnapshot.Day(
                id: day.id, name: day.name, colorHex: day.colorHex, weekday: day.weekday, sortOrder: index,
                exercises: items.count, sets: items.reduce(0) { $0 + $1.entry.sets.count },
                minutes: today.size(of: day.id).minutes, picture: picture(items.first?.exercise, day.colorHex)
            )
        }

        let from = content.now.addingTimeInterval(-Double(WidgetSnapshot.historyDays) * 86_400)
        let finished = content.history.filter { $0.startedAt >= from }.map { workout in
            WidgetSnapshot.Finished(
                planDayID: workout.planDayID, name: workout.name, colorHex: workout.colorHex,
                startedAt: workout.startedAt, sets: workout.countedDoneSetCount,
                minutes: workout.duration.flatMap { $0 >= 60 ? Int(($0 / 60).rounded()) : nil }
            )
        }

        let open = content.openWorkout.map { workout in
            let sets = today.openSets
            let next = today.nextOfOpenWorkout.flatMap { today.exercisesByID[$0.entry.exerciseID] }
            return WidgetSnapshot.Open(
                planDayID: workout.planDayID, name: workout.name, colorHex: workout.colorHex,
                startedAt: workout.startedAt, setsDone: sets.done, setsAll: sets.all,
                picture: picture(next, workout.colorHex)
            )
        }

        return WidgetSnapshot(
            language: services.settings.languageCode,
            firstWeekday: services.settings.firstWeekday,
            days: days,
            finished: finished,
            open: open,
            idlePicture: pictureFolder.flatMap { folder in
                Movement.withID("goblet-squat").flatMap { draw(ExerciseVisual($0), colorHex: "", into: folder) }
            }
        )
    }

    /// The name of the picture of an exercise in the colours of a workout, drawn for light and dark when it is not
    /// there yet; `nil` for an exercise without a figure.
    static func draw(_ visual: ExerciseVisual, colorHex: String, into folder: URL) -> String? {
        guard let movement = visual.movement else { return nil }
        let name = "\(movement.id)-\(colorHex.filter(\.isHexDigit))"
        for dark in [false, true] {
            let file = folder.appendingPathComponent(WidgetSnapshotFile.pictureFile(name, dark: dark))
            if FileManager.default.fileExists(atPath: file.path) { continue }
            let key = ThumbnailKey(
                subject: .person(movement.id, room: 1.02),
                side: 188,
                colors: VisualColors(dark: dark, workout: WorkoutColors(hex: colorHex)),
                scale: 3
            )
            guard let data = ThumbnailCache.draw(key)?.pngData() else { return nil }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                return nil
            }
        }
        return name
    }
}

extension View {
    /// Keeps the widgets' snapshot up to date: after every change of the store or the settings, and when the app comes
    /// to the front or leaves it. Attached once, around the screens. Test launches write nothing.
    func widgetSnapshotRefresh(_ services: AppServices) -> some View {
        modifier(WidgetSnapshotRefresh(services: services))
    }
}

private struct WidgetSnapshotRefresh: ViewModifier {
    let services: AppServices

    @Environment(\.scenePhase) private var scenePhase

    /// What the snapshot is made of.
    private struct Token: Equatable {
        var changes: [Int]
        var settings: Int
        var phase: ScenePhase
    }

    func body(content: Content) -> some View {
        let changes = services.changes
        let token = Token(
            changes: [changes.openWorkout, changes.history, changes.plans, changes.exercises],
            settings: services.settings.revision,
            phase: scenePhase
        )
        content.task(id: token) {
            guard !LaunchEnvironment.usesEphemeralData else { return }
            // Several changes in a row are written once; on the way out there is no time to wait.
            if scenePhase == .active {
                try? await Task.sleep(for: .milliseconds(400))
                if Task.isCancelled { return }
            }
            WidgetSnapshotWriter.refresh(services)
        }
    }
}
