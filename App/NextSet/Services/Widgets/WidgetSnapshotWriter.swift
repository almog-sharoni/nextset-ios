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
    private nonisolated static let log = Logger(subsystem: "NextSet", category: "widgets")

    /// A picture that is named in a snapshot and not yet on disk.
    struct PictureJob: Sendable {
        let file: URL
        let key: ThumbnailKey
    }

    /// Part of every picture's name: an app that was installed or updated may draw other figures, so the
    /// pictures of the one before are not used again.
    nonisolated static let drawingStamp: String = {
        let date = Bundle.main.executableURL
            .flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        return "v\(Int(date?.timeIntervalSince1970 ?? 0))"
    }()

    /// Writes the current state and asks the system to draw the widgets again when something changed. The
    /// pictures are drawn away from the main thread.
    /// - Parameter openOnly: Only the open workout changed since the last write: the rest of the file is kept
    ///   as it is, so that logging a set does not read the whole history.
    /// - Returns: `false` when nothing could be written or the task was cancelled.
    @discardableResult
    static func refresh(
        _ services: AppServices, openOnly: Bool = false, file: WidgetSnapshotFile? = .shared
    ) async -> Bool {
        guard let file else { return false }
        do {
            var previous: WidgetSnapshot?
            if case let .snapshot(value) = file.read() { previous = value }
            var jobs: [PictureJob] = []
            let next: WidgetSnapshot
            if openOnly, let previous,
               let updated = try updatingOpen(previous, services, pictureFolder: file.pictureFolder, jobs: &jobs) {
                next = updated
            } else {
                next = try snapshot(services, pictureFolder: file.pictureFolder, jobs: &jobs)
            }
            if !jobs.isEmpty {
                let missing = jobs
                await Task.detached(priority: .utility) { render(missing) }.value
                // A newer change is on its way; it writes.
                if Task.isCancelled { return false }
            }
            removeOldPictures(in: file.pictureFolder)
            guard try file.write(next) else { return true }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.today)
            if previous.map(next.changesWeek(comparedWith:)) ?? true {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.week)
            }
            return true
        } catch {
            // The widgets keep what they had; the screens of the app show a store that cannot be read.
            log.error("Widget snapshot not written: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// `previous` with the open workout as it is now; `nil` when it is not the one `previous` holds, and
    /// everything has to be read.
    static func updatingOpen(
        _ previous: WidgetSnapshot, _ services: AppServices, pictureFolder: URL?, jobs: inout [PictureJob]
    ) throws -> WidgetSnapshot? {
        guard let held = previous.open, let workout = try services.workouts.openWorkout(),
              workout.planDayID == held.planDayID, workout.startedAt == held.startedAt
        else { return nil }
        let entries = workout.exercises.sorted { $0.order < $1.order }
        let going = entries.first { $0.sets.contains { $0.completedAt == nil } } ?? entries.last
        let exercise = try going.flatMap { entry in
            try services.exercises.exercises(archived: .all).first { $0.id == entry.exerciseID }
        }
        let sets = workout.exercises.flatMap(\.sets).filter { $0.type != .warmup }
        var next = previous
        next.open = WidgetSnapshot.Open(
            planDayID: workout.planDayID, name: workout.name, colorHex: workout.colorHex,
            startedAt: workout.startedAt, setsDone: sets.count { $0.completedAt != nil }, setsAll: sets.count,
            picture: exercise.flatMap { exercise in
                pictureFolder.flatMap { plan(ExerciseVisual(exercise), colorHex: workout.colorHex, into: $0, jobs: &jobs) }
            }
        )
        return next
    }

    /// The snapshot of the store as it is now, read the way the Today screen reads it.
    /// - Parameter pictureFolder: Where missing pictures are drawn; `nil` for none.
    static func snapshot(
        _ services: AppServices, calendar: Calendar = .current, pictureFolder: URL?, jobs: inout [PictureJob]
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
            return plan(ExerciseVisual(exercise), colorHex: colorHex, into: pictureFolder, jobs: &jobs)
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

        let idle = pictureFolder.flatMap { folder in
            Movement.withID("goblet-squat").flatMap { plan(ExerciseVisual($0), colorHex: "", into: folder, jobs: &jobs) }
        }

        return WidgetSnapshot(
            language: services.settings.languageCode,
            firstWeekday: services.settings.firstWeekday,
            days: days,
            finished: finished,
            open: open,
            idlePicture: idle,
            neverTrained: content.history.isEmpty,
            firstWorkoutAt: content.history.map(\.startedAt).min()
        )
    }

    /// The name of the picture of an exercise in the colours of a workout, and a job for each of the light and
    /// dark files that is not there yet; `nil` for an exercise without a figure.
    static func plan(
        _ visual: ExerciseVisual, colorHex: String, into folder: URL, jobs: inout [PictureJob]
    ) -> String? {
        guard let movement = visual.movement else { return nil }
        let name = "\(drawingStamp)-\(movement.id)-\(colorHex.filter(\.isHexDigit))"
        for dark in [false, true] {
            let file = folder.appendingPathComponent(WidgetSnapshotFile.pictureFile(name, dark: dark))
            if FileManager.default.fileExists(atPath: file.path) || jobs.contains(where: { $0.file == file }) {
                continue
            }
            jobs.append(PictureJob(file: file, key: ThumbnailKey(
                subject: .person(movement.id, room: 1.02),
                side: 188,
                colors: VisualColors(dark: dark, workout: WorkoutColors(hex: colorHex)),
                scale: 3
            )))
        }
        return name
    }

    /// Draws and saves pictures, on any thread. A picture that cannot be made is left out: the widget then
    /// shows its plate without the person, and the next refresh tries again.
    nonisolated static func render(_ jobs: [PictureJob]) {
        for job in jobs {
            guard let data = ThumbnailCache.draw(job.key)?.pngData() else { continue }
            do {
                try FileManager.default.createDirectory(
                    at: job.file.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try data.write(to: job.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                log.error("Widget picture not written: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Removes the pictures an earlier installation of the app drew.
    static func removeOldPictures(in folder: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where !file.lastPathComponent.hasPrefix(drawingStamp + "-") {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

extension View {
    /// Keeps the widgets' snapshot up to date: after every change of the store or the settings, and when the app comes
    /// to the front or leaves it. Attached once, around the screens. Test launches write nothing.
    func widgetSnapshotRefresh(_ services: AppServices) -> some View {
        modifier(WidgetSnapshotRefresh(services: services))
    }
}

/// What makes the whole snapshot be read again. Anything else is the open workout alone.
struct WidgetFullToken: Equatable {
    var history: Int
    var plans: Int
    var exercises: Int
    var language: String?
    var firstWeekday: Int
    var easyDay: DayKey?

    @MainActor
    init(_ services: AppServices) {
        history = services.changes.history
        plans = services.changes.plans
        exercises = services.changes.exercises
        language = services.settings.languageCode
        firstWeekday = services.settings.firstWeekday
        easyDay = services.settings.easyDay
    }
}

private struct WidgetSnapshotRefresh: ViewModifier {
    let services: AppServices

    @Environment(\.scenePhase) private var scenePhase

    /// What the whole snapshot was last written for; `nil` before the first write of this launch.
    @State private var written: WidgetFullToken?

    private struct Token: Equatable {
        var openWorkout: Int
        var full: WidgetFullToken
        var phase: ScenePhase
    }

    func body(content: Content) -> some View {
        // Settings that a rest writes with every set are not part of this: only what the file holds.
        let full = WidgetFullToken(services)
        let token = Token(openWorkout: services.changes.openWorkout, full: full, phase: scenePhase)
        content.task(id: token) {
            guard !LaunchEnvironment.usesEphemeralData else { return }
            // Several changes in a row are written once; on the way out there is no time to wait.
            if scenePhase == .active {
                try? await Task.sleep(for: .milliseconds(400))
                if Task.isCancelled { return }
            }
            if await WidgetSnapshotWriter.refresh(services, openOnly: written == full) {
                written = full
            }
        }
    }
}
