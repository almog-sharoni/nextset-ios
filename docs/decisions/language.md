### The language is chosen inside the app and changes at once
**Question:** D-259 sent the user to the iPhone's settings, where the language of the app often does not show. How does the app switch its own language on iOS 26?
**Choice:** Settings ▸ Language: Automatic (as the iPhone), English, עברית. Stored as `appLanguage` in the App Group settings (not part of a backup). Shown at once: every `String(localized:)` passes `bundle: .appLanguage` (the `.lproj` of the choice), formats use `AppLanguage.locale`, the root view sets locale and layout direction, the window scene gets the same direction as a trait override, and the screens are built anew. Also written to `AppleLanguages`, so that what the system draws follows from the next start; Automatic removes both. A language in the launch arguments wins at the start (the tests). This replaces D-259.
**Why:** Tried on the simulator (iOS 26.5): changing `AppleLanguages` while the app runs changes no lookup; replacing `Bundle.main.localizedString` catches `NSLocalizedString` only, not `String(localized:)`; `locale:` of `String(localized:)` does not choose the language. An explicit bundle and the `locale` of a `LocalizedStringResource` do. So the call sites name the bundle, and `scripts/l10n-audit.py` fails on one that does not.

### The system's own screens follow at the next start
**Question:** What the system draws itself (file picker, share sheet, colour picker) reads the language of the process.
**Choice:** While the app is shown in another language than it started in, one line under the choice says "Some iPhone screens change at the next start."
**Why:** Nothing public changes a running process; the app is never restarted by itself.

### The Live Activity carries the language with it
**Question:** The widget extension is another process.
**Choice:** The content of the activity names the chosen language (`ContentState.language`); the extension looks its words up there. The pending notification, the alarm and the activity are written again when the choice changes.
**Why:** A change of the content is what makes the system draw the activity again.

### A choice in the app wins over the per-app language of the iPhone
**Question:** iOS keeps its own per-app language under the same key, `AppleLanguages`.
**Choice:** A choice made in the app is written there at every start, so it wins; choosing Automatic removes the key, also one that the iPhone's settings had put there. Without a choice in the app the key is never touched.
**Why:** "Automatic" must leave no override behind.
