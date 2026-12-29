# Decision log

Every open question met while building, what was chosen, and why. Newest entries are appended at the bottom of
each section. Agents: **append** here whenever the spec is silent or ambiguous and you pick a behaviour.

Format: `### D-nnn Title` then **Question**, **Choice**, **Why**.

## Answers from the owner (first question round)

### D-001 How to compile and test without a Mac
**Question:** The build session runs on Linux and cannot attach a Mac. How is the iOS app compiled and tested?
**Choice (owner):** GitHub Actions macOS runners. The pure-logic package is also tested on Linux.
**Why:** Only way to get real compile + simulator test results from this session.

### D-002 Where the code lives
**Question:** Which repository?
**Choice (owner):** A new public repo (`almog-sharoni/nextset-ios`). No personal history is committed.
**Note:** The session was not allowed to create a repository; the owner has to create the empty repo. Until
then work proceeds locally and CI cannot run.

### D-003 Web-log import
**Question:** The web log's data was not reachable from the build session. How to handle the import?
**Choice (owner):** "Not really need export/import of data, this we can do later."
**What was built anyway:** JSON backup + full restore and CSV export of sets (cheap, protects data, needed for
the reinstall acceptance test). The restore path is UUID-keyed and idempotent, and shows a summary before saving,
so the later web-log import only needs a converter from the web log's four collections into the backup format
(documented in docs/IMPORT_FORMAT.md). No history is invented or seeded.

### D-004 Scope
**Question:** How far to go?
**Choice (owner):** Everything, including Release 3 (Watch app, several plans/blocks/deloads, private photos, form notes/video links).
**Order kept:** Release 1 is finished and tested before Release 2, then Release 3.

### D-005 Apple Developer account
**Question:** Paid account?
**Choice (owner):** Free Apple ID for now.
**Consequence:** iCloud/CloudKit sync code exists but is switched off by one build setting (`ICLOUD_ENABLED`),
because CloudKit is not available to free personal teams. App Groups and HealthKit work with a free team.

### D-006 First launch
**Question:** The seeded plan is the owner's personal plan. What does a fresh install show?
**Choice (owner):** Onboarding offers the example 4-day Upper/Lower plan (fully editable) or building a plan from scratch.

### D-007 App name
**Question:** Home Screen name?
**Choice (owner delegated):** **NextSet** (Hebrew: **הסט הבא**).
**Why:** The app's promise is "says what to lift next"; short, works in both languages.

## Decisions made while building

### D-008 Bundle identifier
**Question:** No team/bundle id was given.
**Choice:** Placeholder prefix `com.example` set in `Config/Shared.xcconfig` (`BUNDLE_ID_PREFIX`); app id
`$(BUNDLE_ID_PREFIX).nextset`, App Group `group.$(BUNDLE_ID_PREFIX).nextset`.
**Why:** One line to change before installing on a phone.

### D-009 Xcode project generation
**Question:** Hand-maintained `.xcodeproj` or generated?
**Choice:** XcodeGen (`project.yml`) is the source of truth; CI generates the project. XcodeGen is a build-time
tool only, not an app dependency.
**Why:** A generated project never conflicts when many files are added in parallel, and is reviewable.
