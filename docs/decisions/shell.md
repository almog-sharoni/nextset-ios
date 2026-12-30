### Haptics on/off is stored by the app, next to the shared settings

**Question:** The Settings screen needs a haptics switch, but `SharedSettings` in LiftData has no such setting and LiftData is not the shell's to edit.
**Choice:** `SharedSettings.hapticsOn` is an extension in the app (`DesignSystem/Haptics.swift`). It uses the same `UserDefaults` as the other settings, key `hapticsOn`, default on, and is observable like them. It is not part of `SharedSettings.snapshot()` yet, so a backup does not carry it.
**Why:** It keeps the shell independent of the stores work. Moving the key into `SharedSettings.Key` later needs no migration because the key name stays.

### Settings reach views through the environment only

**Question:** Should views read `SharedSettings.shared`?
**Choice:** No. The app puts one `SharedSettings` into the environment (`@Environment(SharedSettings.self)`); views and components read that. Only `AppBootstrap` touches `.shared`, and only on a normal launch.
**Why:** Tests and previews then run on settings of their own, and a UI test can never change the settings of a real install.

### UI tests run on a temporary store on disk and on their own settings

**Question:** `-uiTesting` asks for a fresh temporary store. In memory, or on disk?
**Choice:** On disk, in the temporary directory (`NextSetUITests/NextSet.store`), with a `UserDefaults` suite of its own (`NextSet.uiTests`). Both are wiped at every launch unless `-uiTestingKeepData` is passed. iCloud sync is off for this store.
**Why:** "A settings change persists across relaunch" cannot be tested with an in-memory store. The App Group store and the real settings are never opened under UI testing.

### Launch arguments of the UI-test harness

**Question:** Which launch arguments does the app understand, beyond `-uiTesting`?
**Choice:** All of them are honoured only together with `-uiTesting`:
`-uiTestingOnboarding` (empty store, onboarding shown), `-uiTestingKeepData` (keep store and settings of the previous launch), `-uiTestingSeedHistory` (reserved for the stores' fixtures; parsed, seeds nothing yet), `-uiTestingOpenWorkout` (starts a workout of the first plan day, so the cover and the mini bar can be tested), `-uiTestingStoreFailure` (the store "cannot be opened": the error screen), `-uiTestingGallery` (a design-system gallery row in More), `-uiTestingAppearance light|dark`. Language and text size use the system's own arguments: `-AppleLanguages (he) -AppleLocale he_IL` and `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`.
**Why:** A test flag in a normal launch must do nothing. The system arguments for language and text size need no code in the app.

### The UI tests read the store through a probe element

**Question:** How does a UI test know what the onboarding created or what a setting is, without reading the layout of screens that will change?
**Choice:** Under `-uiTesting` the root view carries an invisible accessibility element `uitest.probe` whose label lists counts and settings (`plans=1 activePlans=1 planDays=4 exercises=… workouts=0 openWorkouts=0 unit=kg firstWeekday=1 timerSound=1 haptics=1`).
**Why:** The assertions stay valid when feature engineers replace the placeholder screens.

### No "continue without data" when the store cannot be opened

**Question:** What does the error screen offer when the store cannot be opened?
**Choice:** The reason, **Try again**, and a share button for the raw store files that exist ("save a copy of the data files"). It does not offer to continue with an empty or in-memory store.
**Why:** Sets logged into a store that is thrown away at the next launch would be lost without the user noticing. The raw files are what can be exported when the store cannot be read; a JSON export needs a store that opens.

### Neutral accent colour and own button styles

**Question:** DESIGN section 2 says the accent is the system tint or a plate colour, and that colour never carries meaning alone. What is the app's tint?
**Choice:** `AccentColor` is the ink colour (near black in light mode, near white in dark mode). `PrimaryButton` is drawn by the design system (ink, or a plate colour with a text colour chosen by contrast), not by `.borderedProminent`.
**Why:** The four plate colours stay the only strong colours on screen, and every plate/text pair is checked for a contrast of at least 4.5:1 (unit-tested for the whole palette).

### Semantic colours are asset colours with a light and a dark value

**Question:** Which exact colours are "positive", "warning" and "negative"?
**Choice:** `ThemePositive` #1E7B34 / #30D158, `ThemeWarning` #A84800 / #FF9F0A, `ThemeNegative` #C8202F / #FF6961 (light / dark). They are always paired with a symbol or a word.
**Why:** The system green and orange do not reach 4.5:1 as text on the light grouped background; these values do (4.8 to 5.3 in light mode, 7.4 and more in dark mode).

### Unit symbols are not translated; spoken forms are

**Question:** How is "42.5 kg" written in Hebrew?
**Choice:** Number and unit symbol stay Latin and left-to-right ("42.5 kg"), wrapped in a left-to-right isolate inside Hebrew text. VoiceOver gets a localized sentence ("42.5 קילוגרם"); a missing weight is spoken as "Weight not recorded", never as a dash.
**Why:** The plates in the gym are marked kg/lb, and SPEC asks for numbers that keep their direction in a right-to-left layout.

### Onboarding defaults

**Question:** Which unit is preselected, what is the first weekday, and what does "build my own" create?
**Choice:** The unit preselected is the one of the device's region (pounds where the measurement system is US, kilograms elsewhere). The first weekday is taken from the device calendar when the user has not set one. "Build my own" creates one empty active plan named "My plan" ("התוכנית שלי"), only when no plan exists. The exercise library is installed with either choice. The setup can run twice without adding anything twice.
**Why:** Three screens, no extra questions (DESIGN 4.7); the user can change all of it later.

### The language row opens the system settings of the app

**Question:** Does the app have its own language switch?
**Choice:** No. The row shows the current language and opens the app's page in the system settings, where iOS offers the per-app language. The appearance row only states that the app follows the system.
**Why:** An in-app switch would need a restart and would fight the system setting.

### Undo toast timing and look

**Question:** How long does the Undo toast stay, and how does it look?
**Choice:** 6 seconds, 20 seconds while VoiceOver runs; a newer toast replaces the older one. It is drawn in inverted ink above the tab bar and is announced to VoiceOver. `UndoToastCenter` only shows the toast; putting the data back is the closure the caller passes.
**Why:** ARCHITECTURE asks for at least 5 seconds; a VoiceOver user needs time to hear the message and reach the button. The center stays independent of `UndoService`, which is written in parallel.

### The open workout: cover, mini bar and the 26.0 fallback

**Question:** How is the open workout shown before the workout feature exists, and what about iOS 26.0, where `tabViewBottomAccessory(isEnabled:content:)` does not exist?
**Choice:** `ActiveWorkoutCoordinator` owns "which workout is open" and "is it in front". The shell shows `WorkoutRootView(workoutID:)` in a full-screen cover and `WorkoutMiniBar` in the tab view's bottom accessory. On iOS 26.1 and newer the accessory is switched with `isEnabled:`; on 26.0 the modifier is applied only while a workout is minimised. At launch the shell asks an `OpenWorkoutFinding` for the open workout and brings it in front; a read error leaves the state alone.
**Why:** The workout feature replaces two views and keeps the coordinator. Restoring at launch is what SPEC asks for after a crash or a restart.

### Deep links

**Question:** Which URLs does the app understand?
**Choice:** Scheme `nextset`: `nextset://today|history|progress|body|more`, `nextset://more/plan|library|settings|backup|about`, `nextset://workout`, `nextset://today/start`, `nextset://body/log-weight`. The router selects the tab; a link that needs a feature (start today's workout, log body weight) stays in `AppRouter.pendingLink` until the feature's view consumes it. The scheme is not registered in the Info.plist.
**Why:** Widgets and the Live Activity reach the app with `widgetURL`/`Link`, which need no registration. Registering the scheme would let other apps open NextSet, which nothing in the spec asks for.

### App icon

**Question:** What is on the icon?
**Choice:** A flat barbell seen from the side on a near-black background (#111114): a light bar and two plates on each side in the four spec plate colours (blue and red on the left, yellow and green on the right). No text. `scripts/make-app-icon.py` draws it with PIL, so it can be regenerated.
**Why:** It is recognisable at 29 pt, uses the app's own colour language and works on light and dark Home Screens.

### What the Linux localization audit treats as localizable

**Question:** Without Xcode, which string literals does `scripts/l10n-audit.py` take for user-visible text?
**Choice:** The first argument of `Text`, `Label`, `Button`, `Toggle`, `Picker`, `Section`, `NavigationLink`, `LocalizedStringResource`, `String(localized:)` and similar SwiftUI initializers, labelled arguments such as `navigationTitle`, `accessibilityLabel`, `accessibilityHint`, and the arguments of the project's own initializers and functions whose parameter type is `LocalizedStringResource` or `LocalizedStringKey` (found by reading the declarations). `verbatim:` arguments and lines marked `l10n:ignore` are skipped. A key missing from the catalog or without Hebrew is an error (exit 1); a catalog key that no source uses is a warning.
**Why:** It is an approximation that runs in seconds on Linux. The exact check is the export step below.

### Xcode's localization export runs in CI

**Question:** Is a macOS step that fails on strings absent from the catalog feasible?
**Choice:** Yes: the `ios` job runs `scripts/ci-l10n-export.sh`, which calls `xcodebuild -exportLocalizations -exportLanguage he` and then `scripts/l10n-xliff-check.py`, failing on every string that has no Hebrew `<target>` in the exported XLIFF.
**Why:** The export contains what the compiler found, so it also catches what the Linux audit cannot see (interpolations, strings built through other APIs).

### System prominent buttons under the neutral accent

**Question:** A stock `.borderedProminent` button draws a white label on the accent. With the ink accent that is white on near white in dark mode (seen in the screenshot tour). Change the accent, or the buttons?
**Choice:** The accent stays ink, as DESIGN section 2 asks. Features use `PrimaryButton` or `PrimaryButtonStyle`, which choose the label colour by contrast. Where a system prominent style cannot be avoided, the label gets `.foregroundStyle(Theme.onInk)`; the design gallery shows that case in light and dark.
**Why:** No single dark-mode accent is readable both as text on the dark background and under a white label (the first needs a relative luminance of at least 0.23, the second at most 0.18 for 4.5:1).

### Rows become columns at the accessibility text sizes

**Question:** Three stat tiles or badges side by side break words in the middle at the largest text sizes. What do rows of text items do?
**Choice:** `AdaptiveStack` lays its items out in a row at the standard sizes and in a column from the first accessibility size on. Icons of stacked lines (`ReasonLine`, the onboarding list) get a column of fixed, scaled width so the texts start at the same place.
**Why:** DESIGN section 6 asks for Dynamic Type up to AX5 with nothing truncated.
