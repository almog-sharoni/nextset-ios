import Foundation
import LiftCore
import LiftData
import Observation

/// The reminders of the app (docs/DECISIONS.md D-547 to D-558): what the person chose, and keeping the pending
/// notifications in step with it. ``ReminderSchedule`` (LiftCore) says which day gets which reminder.
///
/// The choices are kept in the defaults of the settings, on this iPhone only: they are not part of a backup.
@MainActor
@Observable
final class ReminderController {
    /// The `UserDefaults` keys.
    enum Key {
        static let trainingOn = "reminders.trainingOn"
        /// Absent until the training reminder was turned on for the first time.
        static let trainingMinutes = "reminders.trainingMinutes"
        static let weighInOn = "reminders.weighInOn"
        static let weighInMinutes = "reminders.weighInMinutes"
        static let weighInWeekdays = "reminders.weighInWeekdays"
    }

    private(set) var choices: ReminderChoices
    /// Whether the system lets the app notify; read at every refresh.
    private(set) var permission: RestTimerNotificationPermission = .notDetermined
    /// The reminders of the last refresh, soonest first, whether or not the system allows them.
    private(set) var planned: [PlannedReminder] = []
    /// Whether the active plan has workouts on fixed weekdays.
    private(set) var hasFixedDays = false
    /// The last refresh could not read the store; the pending reminders were left as they were.
    private(set) var failure: StoreError?

    @ObservationIgnored let center: any ReminderCenter
    @ObservationIgnored private let settings: SharedSettings
    @ObservationIgnored private var work: Task<Void, Never>?

    init(settings: SharedSettings, center: any ReminderCenter) {
        self.settings = settings
        self.center = center
        choices = Self.read(settings.defaults)
    }

    var isAnyOn: Bool { choices.trainingOn || choices.weighInOn }

    // MARK: The person's choices

    /// The first time, the time is one hour before the usual start.
    func setTrainingOn(_ isOn: Bool, services: AppServices) {
        choices.trainingOn = isOn
        settings.defaults.set(isOn, forKey: Key.trainingOn)
        if isOn, settings.defaults.object(forKey: Key.trainingMinutes) == nil {
            let history = (try? services.workouts.history()) ?? []
            setTrainingMinutes(
                ReminderSchedule.suggestedTrainingMinutes(history: history, calendar: .current),
                services: services
            )
        }
        changed(askPermission: isOn, services: services)
    }

    func setTrainingMinutes(_ minutes: Int, services: AppServices) {
        choices.trainingMinutes = minutes
        settings.defaults.set(minutes, forKey: Key.trainingMinutes)
        refresh(services)
    }

    func setWeighInOn(_ isOn: Bool, services: AppServices) {
        choices.weighInOn = isOn
        settings.defaults.set(isOn, forKey: Key.weighInOn)
        changed(askPermission: isOn, services: services)
    }

    func setWeighInMinutes(_ minutes: Int, services: AppServices) {
        choices.weighInMinutes = minutes
        settings.defaults.set(minutes, forKey: Key.weighInMinutes)
        refresh(services)
    }

    /// Chooses or leaves out a weekday; the last one stays.
    func toggleWeighInWeekday(_ weekday: Int, services: AppServices) {
        choices.weighInWeekdays = ReminderChoices.toggling(weekday, in: choices.weighInWeekdays)
        settings.defaults.set(choices.weighInWeekdays.sorted(), forKey: Key.weighInWeekdays)
        refresh(services)
    }

    // MARK: Keeping the system in step

    /// Plans again from the store and hands the result to the system. Cheap to call often; the calls of the
    /// system run one refresh after the other, so the last one wins.
    func refresh(_ services: AppServices) {
        let now = services.now()
        let calendar = Calendar.current
        var requests: [ReminderRequest] = []
        /// Reminders of today that need nothing any more: their notification leaves Notification Centre.
        var settled: Set<String> = []
        do {
            let plan = try services.plans.activePlan()
            var workouts = try services.workouts.history()
            if let open = try services.workouts.openWorkout() {
                workouts.append(open)
            }
            let weighIns = try services.body.measurements(kind: .weight)
            hasFixedDays = ReminderSchedule.hasFixedDays(plan)
            planned = ReminderSchedule.reminders(
                choices: choices, plan: plan, workouts: workouts, weighIns: weighIns,
                now: now, calendar: calendar, firstWeekday: settings.firstWeekday
            )
            requests = planned.map { ReminderText.request(for: $0, history: workouts.filter(\.isDone), now: now) }

            let today = DayKey(now, calendar: calendar)
            if workouts.contains(where: { DayKey($0.startedAt, calendar: calendar) == today }) {
                settled.insert(PlannedReminder.identifierPrefix + "\(ReminderKind.training.rawValue).\(today.string)")
            }
            if weighIns.contains(where: { DayKey($0.date, calendar: calendar) == today }) {
                settled.insert(PlannedReminder.identifierPrefix + "\(ReminderKind.weighIn.rawValue).\(today.string)")
            }
            failure = nil
        } catch {
            // Without the data nothing can be said: what is pending stays.
            failure = error as? StoreError
            return
        }
        let today = DayKey(now, calendar: calendar)
        let previous = work
        work = Task { [weak self] in
            await previous?.value
            await self?.apply(requests, today: today, settled: settled)
        }
    }

    /// Waits until everything asked for so far has reached the system.
    func settle() async {
        while let task = work {
            await task.value
            if task == work { return }
        }
    }

    private func changed(askPermission: Bool, services: AppServices) {
        refresh(services)
        guard askPermission else { return }
        Task {
            if await center.permission() == .notDetermined {
                permission = await center.requestPermission()
                refresh(services)
            }
        }
    }

    private func apply(_ requests: [ReminderRequest], today: DayKey, settled: Set<String>) async {
        permission = await center.permission()
        let ours = await center.pendingIdentifiers().filter { PlannedReminder.kind(ofIdentifier: $0) != nil }
        let wanted = permission == .allowed ? requests : []
        // Added first, so that there is no moment without reminders.
        for request in wanted {
            await center.add(request)
        }
        let kept = Set(wanted.map(\.identifier))
        let stale = ours.filter { !kept.contains($0) }
        if !stale.isEmpty {
            center.removePending(stale)
        }
        let old = await center.deliveredIdentifiers().filter { identifier in
            guard let day = PlannedReminder.day(ofIdentifier: identifier) else { return false }
            return day < today || settled.contains(identifier)
        }
        if !old.isEmpty {
            center.removeDelivered(old)
        }
    }

    private static func read(_ defaults: UserDefaults) -> ReminderChoices {
        var choices = ReminderChoices()
        choices.trainingOn = defaults.bool(forKey: Key.trainingOn)
        choices.weighInOn = defaults.bool(forKey: Key.weighInOn)
        if let minutes = defaults.object(forKey: Key.trainingMinutes) as? Int {
            choices.trainingMinutes = minutes
        }
        if let minutes = defaults.object(forKey: Key.weighInMinutes) as? Int {
            choices.weighInMinutes = minutes
        }
        if let days = defaults.object(forKey: Key.weighInWeekdays) as? [Int] {
            let valid = Set(days.filter { (1...7).contains($0) })
            if !valid.isEmpty {
                choices.weighInWeekdays = valid
            }
        }
        return choices
    }
}
