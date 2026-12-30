import Foundation
import LiftData

extension SharedSettings {
    /// The key of ``loudRestAlarmOn`` in the App Group defaults.
    static let loudRestAlarmKey = "restTimerLoudAlarmOn"

    /// "Loud alert (alarm)": the end of a rest rings as an alarm of the system (AlarmKit), which is
    /// heard in silent mode and through a Focus, instead of the notification. Default: `false`.
    ///
    /// The value is kept next to the other settings in the App Group defaults but is not part of a
    /// backup: it needs a permission that belongs to one device.
    var loudRestAlarmOn: Bool {
        get {
            // Reading the revision makes the property observable, like the settings of the class.
            _ = revision
            return defaults.bool(forKey: Self.loudRestAlarmKey)
        }
        set {
            defaults.set(newValue, forKey: Self.loudRestAlarmKey)
            reload()
        }
    }
}
