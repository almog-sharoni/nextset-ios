# Decisions: infra (Xcode project, configuration, CI, app shell)

### Info.plist files are checked in, not generated
**Question:** Should XcodeGen generate the Info.plist files (`info:`) or should they be plain files?
**Choice:** Plain files: `Config/NextSet-Info.plist` and `Config/NextSetWidgets-Info.plist`, with
`GENERATE_INFOPLIST_FILE = NO`. The two test bundles have no keys of their own and let Xcode generate theirs.
**Why:** One place to read every key; nothing is rewritten when the project is generated.

### How the iCloud switch selects the entitlements
**Question:** `ICLOUD_ENABLED` must choose between two entitlements files without scripts.
**Choice:** `APP_ENTITLEMENTS = $(APP_ENTITLEMENTS_$(ICLOUD_ENABLED))` in `Config/Shared.xcconfig`, with
`APP_ENTITLEMENTS_NO` and `APP_ENTITLEMENTS_YES`; the app target sets `CODE_SIGN_ENTITLEMENTS = $(APP_ENTITLEMENTS)`.
CI checks both values of the switch with `xcodebuild -showBuildSettings` (`scripts/ci-check-config.sh`).
**Why:** A nested build-setting name is the simplest mechanism xcconfig files offer. Only `YES` and `NO` are valid.

### The remote-notification background mode is always declared
**Question:** CloudKit sync wants the `remote-notification` background mode. It is an Info.plist key, not an
entitlement, and an Info.plist array cannot be made conditional from an xcconfig without a build script or the
Info.plist preprocessor.
**Choice:** `UIBackgroundModes = [remote-notification]` is always in `Config/NextSet-Info.plist`. What depends on
`ICLOUD_ENABLED` is the entitlements file: only `NextSet-iCloud.entitlements` has the CloudKit container and
`aps-environment`.
**Why:** Simpler, and harmless: the mode needs no capability, a free team builds with it, and without the
push entitlement and without CloudKit the app never registers for remote notifications.

### Extra Info.plist key ICloudContainerIdentifier
**Question:** The data layer needs the CloudKit container name when sync is on; nothing in the contract carries it.
**Choice:** Both Info.plist files have `ICloudContainerIdentifier = iCloud.$(BUNDLE_ID_PREFIX).nextset`, next to the
agreed `AppGroupIdentifier` and `ICloudEnabled`. `ICloudEnabled` holds the text `YES` or `NO`.
**Why:** The container name follows `BUNDLE_ID_PREFIX`; reading it from the Info.plist avoids repeating the prefix in code.

### Personal overrides in Config/Local.xcconfig
**Question:** The repository is public. Where does the owner's team id go?
**Choice:** `Config/Shared.xcconfig` ends with `#include? "Local.xcconfig"`; that file is ignored by git.
**Why:** The team id and the personal bundle id prefix stay out of the public history, and pulling never conflicts.

### Unit tests take LiftCore and LiftData from the app binary
**Question:** The unit-test bundle is loaded into the app. Linking the two packages into both would put two copies of
every `@Model` class into one process.
**Choice:** The test target depends on the package products with `link: false`; the symbols come from the host app
(`BUNDLE_LOADER`). Debug builds set `DEAD_CODE_STRIPPING = NO` so that code used only by tests stays in the app.
**Why:** One copy of each class, and no change to the packages (a dynamic library product would also have worked
but would have changed `Packages/LiftCore/Package.swift`).

### Standard Swift 6 isolation rules, no "approachable concurrency" switches
**Question:** Xcode 26 templates switch on `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and
`SWIFT_APPROACHABLE_CONCURRENCY`. Use them?
**Choice:** No. The project sets `SWIFT_VERSION = 6.0` and `SWIFT_STRICT_CONCURRENCY = complete` and nothing else.
**Why:** The packages are compiled by SwiftPM with the standard rules; one set of rules everywhere is simpler for
engineers who cannot compile locally.

### Where the App Group identifier is looked up
**Question:** ARCHITECTURE names `AppGroup.identifier`, read from the Info.plist key `AppGroupIdentifier`, but
`App/Shared` is not visible to the LiftData package.
**Choice:** `App/Shared/SharedConstants.swift` defines `AppGroup` (identifier, container URL), `AppConfiguration`
(iCloud switch, CloudKit container) and `InfoPlistValue` for the app and the widget extension. LiftData's
`ModelContainerFactory` reads the same two Info.plist keys from the bundle it is given (default `.main`).
**Why:** A package cannot import app sources, and the lookup is three lines. A value that is missing, empty or
still an unexpanded `$(…)` counts as missing (`nil`), never as a made-up identifier.

### LiftData placeholder
**Question:** What is the smallest thing that proves SwiftData compiles and runs in CI?
**Choice:** One model, `SchemaProbe` (uuid, updatedAt, note), and `ModelContainerFactory.make(inMemory:cloudSync:bundle:)`
with the agreed store location (App Group container, else Application Support). `Tests/NextSetTests/LiftDataProbeTests.swift`
uses the placeholder and is replaced together with it.
**Why:** The real models belong to the next task; the factory signature already matches ARCHITECTURE section 4.

### The app shell does not open the store
**Question:** Should the placeholder app create a `ModelContainer` at launch?
**Choice:** No. It shows five placeholder tabs and nothing else. `LaunchEnvironment` (UI tests: `-uiTesting`;
unit-test host: `XCTestConfigurationFilePath`) is ready for the code that will.
**Why:** Simpler, and the store's life cycle belongs to the feature that owns it.

### UI tests find tabs by position, screens by identifier
**Question:** Tab titles differ per language. How do UI tests find a tab?
**Choice:** By position in the tab bar: `app.tabButton(.today)` / `app.openTab(.today)`
(`Tests/NextSetUITests/Support/UITestTab.swift`). The order is the order of `AppTab.allCases` in every language.
Each root screen carries the identifier `screen.<name>` (`AppTab.screenAccessibilityIdentifier`) on one element.
The tab bar items have no accessibility identifier.
**Why:** `Tab(...).accessibilityIdentifier("tab.today")` was tried first. With identical code the identifier was on
the tab bar buttons in two CI runs and missing in a third (all three launches of that run), so tests that used it
failed at random. Identifiers on ordinary views were present in every run.

### UI tests run only where they are wanted
**Question:** UI tests are slow. Which pushes run them?
**Choice:** `main`, manual runs (`workflow_dispatch`), and branches named `ui/<anything>` or `infra`.
**Why:** As specified for this task. An engineer who wants screenshots pushes to `ui/<name>`.

### The Xcode project needs XcodeGen 2.40 or newer
**Question:** Which XcodeGen?
**Choice:** Whatever Homebrew installs (2.49.1 when this was written); `project.yml` asks for at least 2.40.0,
the first versions with String Catalog support.
**Why:** No version pinning to maintain; the lower bound gives a clear message on an old install.

### The job log carries everything, artifacts are a bonus
**Question:** `gh run download` fails in the agent sandboxes (the artifact storage host is not reachable), so
screenshots and full logs in artifacts cannot be read there. How do engineers see them?
**Choice:** CI prints into the job log: the whole output of test runs, the last 120 lines of a failed build step,
the error summary, and every UI-test attachment between marker lines (images as base64; over 400 kB as a reduced
JPEG; 8 MB per run). `scripts/ci-screenshots.sh` rebuilds the files from `gh run view --log`. Artifacts are still
uploaded for people with normal access.
**Why:** The log is served by a host every machine in this project can reach. Screenshots of this app are small
PNG files (about 60 kB each).

### No simulator pre-boot in CI
**Question:** A cold simulator boot on the runner takes minutes and xcodebuild starts it only when testing begins.
Boot it in the background while the project builds?
**Choice:** No. xcodebuild boots the simulator itself.
**Why:** Tried once: with the boot running in the background, installing XcodeGen took about 3 minutes instead
of 5 seconds and the build 3 minutes instead of 40 seconds (3 CPU cores), and the job took 10.5 minutes instead of
under 8. One run each, so the numbers are indicative only; the simpler workflow won.
