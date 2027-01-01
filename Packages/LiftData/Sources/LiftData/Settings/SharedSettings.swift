import Foundation
import LiftCore
import Observation

/// The app's settings and small pieces of shared state, kept in the App Group `UserDefaults` so
/// that the app, the widgets and the intents all read the same values.
///
/// SwiftUI views that read a property are redrawn when a setting is changed through this object.
/// A change made by another process (a widget button, an intent) is picked up the next time a
/// property is read; call ``reload()`` to make the views that are on screen read again.
///
/// The keys (``Key``) are fixed English identifiers and never depend on the app language.
///
/// The class is not `Sendable`. Code that runs in the app's process (views, services, and intents
/// that the system runs inside the app, such as the buttons of the Live Activity) uses ``shared``
/// on the main actor, so that the views on screen see the change. Code in another process (the
/// widget extension) creates an instance where it is needed; creating one is cheap. An instance
/// does not notice writes made through another instance: after such a write, call ``reload()`` on
/// the instance the views observe (the app does it when it becomes active).
@Observable
public final class SharedSettings {
    /// The `UserDefaults` keys. The raw value is the key.
    public enum Key: String, CaseIterable, Sendable {
        /// ``SharedSettings/weightUnit``: `"kg"` or `"lb"`.
        case weightUnit
        /// ``SharedSettings/firstWeekday``: 1…7.
        case firstWeekday
        /// ``SharedSettings/timerSoundOn``.
        case timerSoundOn
        /// ``SharedSettings/restSound``: the raw value of a ``RestSound``.
        case restSound
        /// ``SharedSettings/hapticsOn``.
        case hapticsOn
        /// ``SharedSettings/onboardingCompleted``.
        case onboardingCompleted
        /// ``SharedSettings/easyDay``: a day, `"2026-03-15"`.
        case easyDay
        /// ``SharedSettings/restTimerState``: JSON.
        case restTimerState
        /// ``SharedSettings/barWeightKg``.
        case barWeightKg
        /// ``SharedSettings/barWeightLb``.
        case barWeightLb
        /// ``SharedSettings/platesKg``: JSON.
        case platesKg
        /// ``SharedSettings/platesLb``: JSON.
        case platesLb
        /// ``SharedSettings/languageCode``: `"en"` or `"he"`; absent: as the iPhone.
        case appLanguage
        /// ``SharedSettings/workoutHintsSeen``: the numbers of the hints.
        case workoutHintsSeen
        /// ``SharedSettings/workoutHintsOff``.
        case workoutHintsOff

        /// The keys that belong in a backup: preferences, not the state of this device.
        public static let backedUp: [Key] = [
            .weightUnit, .firstWeekday, .timerSoundOn, .restSound, .hapticsOn,
            .barWeightKg, .barWeightLb, .platesKg, .platesLb,
        ]
    }

    /// The settings of the running app or extension, stored in ``AppGroup/userDefaults``.
    @MainActor public static let shared = SharedSettings()

    /// The store behind the settings. Use it for a setting that has no property here.
    @ObservationIgnored public let defaults: UserDefaults

    /// Counts the changes made through this object. Every property reads it and every change
    /// raises it; that is what makes the computed properties observable.
    public private(set) var revision = 0

    /// Creates settings backed by the given defaults.
    /// - Parameter defaults: The store to read and write; the App Group defaults by default.
    public init(defaults: UserDefaults = AppGroup.userDefaults) {
        self.defaults = defaults
    }

    /// Tells observers that the values may have changed outside this object (another process, or
    /// a direct write to ``defaults``).
    public func reload() {
        revision += 1
    }

    // MARK: Preferences

    /// The unit weights are shown and entered in. Stored weights are always kg. Default: `.kg`.
    public var weightUnit: WeightUnit {
        get { WeightUnit(lenient: string(.weightUnit)) }
        set { write(newValue.rawValue, .weightUnit) }
    }

    /// The first day of the week, 1 = Sunday … 7 = Saturday. Default: 1 (Sunday). A value outside
    /// 1…7 is stored as the nearest valid one.
    public var firstWeekday: Int {
        get {
            guard let value = object(.firstWeekday) as? Int, (1...7).contains(value) else { return 1 }
            return value
        }
        set { write(min(max(newValue, 1), 7), .firstWeekday) }
    }

    /// Whether the rest timer plays a sound when it ends. Default: `true`.
    public var timerSoundOn: Bool {
        get { object(.timerSoundOn) as? Bool ?? true }
        set { write(newValue, .timerSoundOn) }
    }

    /// The sound at the end of a rest. Default: ``RestSound/standard``.
    ///
    /// ``RestSound/silent`` is kept as ``timerSoundOn`` `false`, the value of the earlier switch, so
    /// an install (or a backup) that had the sound off stays silent without a migration step. The key
    /// ``Key/restSound`` only holds a sound, never "none".
    public var restSound: RestSound {
        get {
            guard timerSoundOn else { return .silent }
            return storedRestSound ?? .standard
        }
        set {
            if newValue != .silent {
                write(newValue.rawValue, .restSound)
            }
            timerSoundOn = newValue != .silent
        }
    }

    private var storedRestSound: RestSound? {
        string(.restSound).flatMap { RestSound(rawValue: $0) }.flatMap { $0 == .silent ? nil : $0 }
    }

    /// Whether the app plays haptics (set done, workout finished, destructive confirm). Default: `true`.
    /// The system's own haptics switch is respected by the system.
    public var hapticsOn: Bool {
        get { object(.hapticsOn) as? Bool ?? true }
        set { write(newValue, .hapticsOn) }
    }

    /// The language chosen inside the app, "en" or "he". `nil` (the default): as the iPhone. Not part of a
    /// backup: it belongs to this device.
    public var languageCode: String? {
        get { string(.appLanguage) }
        set {
            if let newValue { write(newValue, .appLanguage) } else { remove(.appLanguage) }
        }
    }

    // MARK: State

    /// Whether the first-launch choice (example plan or build my own) was made. Default: `false`.
    public var onboardingCompleted: Bool {
        get { object(.onboardingCompleted) as? Bool ?? false }
        set { write(newValue, .onboardingCompleted) }
    }

    /// The day "Take it easy today" was switched on for. It is over at midnight by itself; ``isEasyDay(at:calendar:)``
    /// asks. Default: `nil`.
    public var easyDay: DayKey? {
        get { string(.easyDay).flatMap { DayKey($0) } }
        set {
            if let newValue { write(newValue.string, .easyDay) } else { remove(.easyDay) }
        }
    }

    /// Whether "Take it easy today" is on for the day of `date`.
    public func isEasyDay(at date: Date, calendar: Calendar = .current) -> Bool {
        easyDay == DayKey(date, calendar: calendar)
    }

    /// The running (or last) rest timer; `nil` when there is none. Stored as JSON; a value that
    /// cannot be read gives `nil`.
    public var restTimerState: RestTimerState? {
        get { decoded(RestTimerState.self, .restTimerState) }
        set { writeEncoded(newValue, .restTimerState) }
    }

    /// The hints of the first workout that are over, by their number. `nil`: none was ever looked at; then the app
    /// decides by the history which ones an experienced lifter still gets. Not part of a backup.
    public var workoutHintsSeen: [Int]? {
        get { object(.workoutHintsSeen) as? [Int] }
        set {
            if let newValue { write(newValue.sorted(), .workoutHintsSeen) } else { remove(.workoutHintsSeen) }
        }
    }

    /// A cross of a hint was tapped: no hint comes any more. Default: `false`. Not part of a backup.
    public var workoutHintsOff: Bool {
        get { object(.workoutHintsOff) as? Bool ?? false }
        set { write(newValue, .workoutHintsOff) }
    }

    // MARK: Plate calculator

    /// The bar weight in kg used by the plate calculator. Default: the standard kg bar
    /// (`PlateCalculator.standardBarWeight(for: .kg)`). ``resetPlateSetup(for:)`` goes back to it.
    public var barWeightKg: Double {
        get { barWeight(.barWeightKg, unit: .kg) }
        set { write(newValue, .barWeightKg) }
    }

    /// The bar weight in lb used by the plate calculator. Default: the standard lb bar.
    public var barWeightLb: Double {
        get { barWeight(.barWeightLb, unit: .lb) }
        set { write(newValue, .barWeightLb) }
    }

    /// The plates available in kg. Default: the standard kg set, unlimited
    /// (`PlateCalculator.standardPlates(for: .kg)`).
    public var platesKg: [PlateStock] {
        get { decoded([PlateStock].self, .platesKg) ?? PlateCalculator.standardPlates(for: .kg) }
        set { writeEncoded(newValue, .platesKg) }
    }

    /// The plates available in lb. Default: the standard lb set, unlimited.
    public var platesLb: [PlateStock] {
        get { decoded([PlateStock].self, .platesLb) ?? PlateCalculator.standardPlates(for: .lb) }
        set { writeEncoded(newValue, .platesLb) }
    }

    /// The bar weight for the current ``weightUnit``, in that unit.
    public var barWeight: Double {
        get { barWeight(for: weightUnit) }
        set { setBarWeight(newValue, for: weightUnit) }
    }

    /// The plates available for the current ``weightUnit``, in that unit.
    public var plates: [PlateStock] {
        get { plates(for: weightUnit) }
        set { setPlates(newValue, for: weightUnit) }
    }

    /// The bar weight for `unit`, in that unit.
    public func barWeight(for unit: WeightUnit) -> Double {
        switch unit {
        case .kg: barWeightKg
        case .lb: barWeightLb
        }
    }

    /// Sets the bar weight for `unit`, in that unit.
    public func setBarWeight(_ weight: Double, for unit: WeightUnit) {
        switch unit {
        case .kg: barWeightKg = weight
        case .lb: barWeightLb = weight
        }
    }

    /// The plates available for `unit`, in that unit.
    public func plates(for unit: WeightUnit) -> [PlateStock] {
        switch unit {
        case .kg: platesKg
        case .lb: platesLb
        }
    }

    /// Sets the plates available for `unit`, in that unit.
    public func setPlates(_ plates: [PlateStock], for unit: WeightUnit) {
        switch unit {
        case .kg: platesKg = plates
        case .lb: platesLb = plates
        }
    }

    /// Goes back to the standard bar and the standard plates for `unit`.
    public func resetPlateSetup(for unit: WeightUnit) {
        switch unit {
        case .kg:
            remove(.barWeightKg)
            remove(.platesKg)
        case .lb:
            remove(.barWeightLb)
            remove(.platesLb)
        }
    }

    // MARK: Backup

    /// The preferences as text, for the `settings` of a backup. Only ``Key/backedUp`` keys appear,
    /// and a bar weight or plate list appears only when it was changed from the standard one.
    /// The state of this device (onboarding, "not feeling well", the rest timer) is not included.
    public func snapshot() -> [String: String] {
        var result: [String: String] = [
            Key.weightUnit.rawValue: weightUnit.rawValue,
            Key.firstWeekday.rawValue: String(firstWeekday),
            Key.timerSoundOn.rawValue: timerSoundOn ? "true" : "false",
            Key.hapticsOn.rawValue: hapticsOn ? "true" : "false",
        ]
        if let sound = storedRestSound {
            result[Key.restSound.rawValue] = sound.rawValue
        }
        if let value = object(.barWeightKg) as? Double {
            result[Key.barWeightKg.rawValue] = String(value)
        }
        if let value = object(.barWeightLb) as? Double {
            result[Key.barWeightLb.rawValue] = String(value)
        }
        if let data = object(.platesKg) as? Data, let text = String(data: data, encoding: .utf8) {
            result[Key.platesKg.rawValue] = text
        }
        if let data = object(.platesLb) as? Data, let text = String(data: data, encoding: .utf8) {
            result[Key.platesLb.rawValue] = text
        }
        return result
    }

    /// Sets the preferences found in a snapshot. Keys that are not ``Key/backedUp`` keys and values
    /// that cannot be read are ignored; preferences the snapshot does not name are left alone.
    /// - Parameter snapshot: The `settings` of a backup, or the part of them to apply.
    public func apply(snapshot: [String: String]) {
        if let raw = snapshot[Key.weightUnit.rawValue], let unit = WeightUnit(rawValue: raw) {
            weightUnit = unit
        }
        if let raw = snapshot[Key.firstWeekday.rawValue], let day = Int(raw), (1...7).contains(day) {
            firstWeekday = day
        }
        if let raw = snapshot[Key.timerSoundOn.rawValue], let isOn = Bool(raw) {
            timerSoundOn = isOn
        }
        if let raw = snapshot[Key.restSound.rawValue], let sound = RestSound(rawValue: raw), sound != .silent {
            write(sound.rawValue, .restSound)
        }
        if let raw = snapshot[Key.hapticsOn.rawValue], let isOn = Bool(raw) {
            hapticsOn = isOn
        }
        if let raw = snapshot[Key.barWeightKg.rawValue], let weight = Double(raw), weight.isFinite {
            barWeightKg = weight
        }
        if let raw = snapshot[Key.barWeightLb.rawValue], let weight = Double(raw), weight.isFinite {
            barWeightLb = weight
        }
        if let raw = snapshot[Key.platesKg.rawValue],
           let plates = try? JSONDecoder().decode([PlateStock].self, from: Data(raw.utf8)) {
            platesKg = plates
        }
        if let raw = snapshot[Key.platesLb.rawValue],
           let plates = try? JSONDecoder().decode([PlateStock].self, from: Data(raw.utf8)) {
            platesLb = plates
        }
    }

    /// Removes every value of ``Key`` from the defaults, so that all properties read their default.
    public func removeAll() {
        for key in Key.allCases {
            defaults.removeObject(forKey: key.rawValue)
        }
        revision += 1
    }

    // MARK: Storage

    private func object(_ key: Key) -> Any? {
        _ = revision
        return defaults.object(forKey: key.rawValue)
    }

    private func string(_ key: Key) -> String? {
        object(key) as? String
    }

    private func write(_ value: Any, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
        revision += 1
    }

    private func remove(_ key: Key) {
        defaults.removeObject(forKey: key.rawValue)
        revision += 1
    }

    private func barWeight(_ key: Key, unit: WeightUnit) -> Double {
        guard let value = object(key) as? Double, value.isFinite else {
            return PlateCalculator.standardBarWeight(for: unit)
        }
        return value
    }

    private func decoded<Value: Decodable>(_ type: Value.Type, _ key: Key) -> Value? {
        guard let data = object(key) as? Data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func writeEncoded<Value: Encodable>(_ value: Value?, _ key: Key) {
        guard let value else {
            remove(key)
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        write(data, key)
    }
}
