/// The sound at the end of a rest ("Sound" in Settings). The six sounds are made by
/// `scripts/make-rest-sounds.py`; their files are resources of the app.
///
/// The raw values are stored (``SharedSettings/restSound``) and go into backups: they do not change.
public enum RestSound: String, CaseIterable, Sendable {
    /// No sound. The raw value is `"none"`.
    case silent = "none"
    case iron, bell, beeps, chime, deep, click

    /// The sound of a new install, and of an install that had "Timer sound" on.
    public static let standard: RestSound = .chime

    /// The file in the app bundle for the open app and the notification; `nil` for no sound.
    public var fileName: String? {
        stem.map { "\($0).wav" }
    }

    /// The file for the alarm of "Ring like an alarm": the same sound again and again for 28
    /// seconds, because the system may play a custom alarm sound only once. `nil` for no sound.
    public var alarmFileName: String? {
        stem.map { "\($0)Alarm.caf" }
    }

    private var stem: String? {
        self == .silent ? nil : "RestSound" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}
