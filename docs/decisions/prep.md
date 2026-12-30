# Decisions: prep (presentation layer, seams, CI for UI tests)

### Presenters return a String and take the language as a parameter
**Question:** Should the presentation layer return `LocalizedStringResource`, `Text` or `String`?
**Choice:** Every presenter is a pure function that returns a `String`; functions that produce words take `language: DisplayLanguage = .app` (`.app`, `.english`, `.hebrew`) and look the words up in that language's bundle.
**Why:** A `String` can be composed, put into an accessibility label and compared in a unit test; with the language as a parameter one test run checks English and Hebrew without relaunching the app.

### The muscle group "Back" has the catalog key "Back muscles"
**Question:** The English word "Back" is also the navigation button, and one English text can have only one Hebrew text.
**Choice:** The muscle group is shown as "Back" in English and "גב" in Hebrew through the catalog key "Back muscles".
**Why:** The catalog rule (one key, one translation) stays intact and nobody has to know about the exception outside `DisplayNames.swift`.

### The RIR of a last result is the lowest RIR that was recorded
**Question:** A last result has several sets with different RIR values; which one does the one-line text show?
**Choice:** The lowest recorded value ("RIR 2"; a half value such as 2.5 reads "RIR 2–3", as everywhere); sets without RIR are ignored, and a result without any RIR shows none.
**Why:** The hardest set is what the progression rule looks at, so it is the number the user needs next to the suggestion.

### A suggestion without a weight shows the rep target
**Question:** What is the headline of a suggestion for an exercise that has never been done (no weight)?
**Choice:** The rep range alone ("8–12 reps"); with neither weight nor reps the headline is "–".
**Why:** A weight is never invented; the rep target is the one thing the plan knows.

### "RIR 2+" is written with a plus, and numbers with units are left-to-right fragments
**Question:** How are thresholds and number fragments written inside Hebrew sentences?
**Choice:** "RIR 2+" / "RIR 4+" with a trailing plus; every fragment with digits and a unit is wrapped in left-to-right isolates (`LTR.isolate`) before it is put into a sentence.
**Why:** Without isolation the bidi algorithm reorders "42.5 kg × 10" inside Hebrew text.

### "1 set" and "%lld sets" are two catalog keys
**Question:** Plural variations of the String Catalog, or separate keys?
**Choice:** Separate keys for one and many, chosen in code; Hebrew has its own singular text.
**Why:** `scripts/l10n-add.py` and the audit handle plain keys only, and the two forms cover every count the app shows.

### The design-system gallery and the seam gallery stay test-only
**Question:** Should the gallery row in More exist in DEBUG builds?
**Choice:** Both rows (`more.gallery`, `more.seams`) exist only in a UI-test launch that passes `-uiTestingGallery` (and `-uiTesting`). A DEBUG build without these arguments and every Release build show neither. Verified in the source (`LaunchOptions.showsGallery`), by `MoreUITests` (no row without the argument) and by `ShellLaunchTests`.
**Why:** A launch argument cannot leak into a build that a tester or a user runs; a DEBUG condition would show the row on every developer install and in ad-hoc builds made from the Debug configuration.

### Placeholder screens say "Nothing here yet"
**Question:** What does a screen show if its feature is not merged in time?
**Choice:** The placeholder shows the screen's own title and the neutral line "Nothing here yet"; the wording "This screen is not built yet." is removed from the app and the catalog.
**Why:** An empty state reads as finished software; a sentence about the build does not.

### The clock is one value on AppServices, and -uiTestingNow freezes it
**Question:** How do features get an injectable "now", and does the test clock run?
**Choice:** `AppServices.clock` is an `AppClock` (a sendable closure); features call `services.now()`. `-uiTestingNow <ISO date>` (only with `-uiTesting`) replaces it with a fixed instant: time does not pass. A date without a time means 12:00 in the device's time zone; a value that cannot be parsed is ignored and the real clock is used. The fixtures of a UI-test launch are built around the same instant.
**Why:** A frozen clock makes screenshots and assertions exact ("1:30" stays "1:30"); a test that needs time to pass simply does not pass the argument. Noon keeps a date-only value on the same calendar day in every time zone.

### One rest timer; a finished rest stays until dismissed; a skipped one is hidden
**Question:** What happens to the timer's state when the rest ends, is skipped, or the app is relaunched?
**Choice:** There is one timer for the app. When it reaches zero the bar shows "Rest over" until the user taps Done, extends it or a new rest starts. Skip keeps the state with `wasSkipped` (LiftCore) and the bar disappears. At launch a rest that is still running continues; one that ended or was skipped while the app was closed is removed. `extend` on a finished rest starts a new rest of that length (LiftCore's rule). `.noRest` and `.continueSuperset` start nothing and leave a running timer alone.
**Why:** "Rest over" must be seen by someone who looked away, but a message about a rest that ended yesterday is noise.

### The extend button is labelled "+0:30"
**Question:** How is the +30 seconds button labelled in two languages?
**Choice:** The visible label is the language-free "+0:30" (same format as the countdown); VoiceOver reads "Add 30 seconds" / "הוספת 30 שניות".
**Why:** No abbreviation of "seconds" to translate, and it matches the clock next to it.

### WorkoutRootView chooses its mode from the workout's status
**Question:** Does `WorkoutRootView` get a parameter for edit mode?
**Choice:** No. `WorkoutRootView(workoutID:)` reads the workout: open means logging (minimise, rest timer, Finish), done means edit mode (no timer, no minimise, "Done" dismisses). History presents it in its own full-screen cover.
**Why:** The signature the shell already uses stays fixed, and the mode can never disagree with the data.

### The exercise picker leaves archived exercises out and matches every word
**Question:** What does the stand-in picker list?
**Choice:** Active exercises only, minus `excluding`; the search matches names that contain every typed word in any order (the store's rule). A pick calls `onPick` and closes the sheet.
**Why:** An archived exercise is one the user removed from choices; restoring it is the library's job.

### Typed numbers accept a decimal comma and other digit scripts
**Question:** The decimal pad types "," in many regions (Hebrew locale included in some settings); what is accepted?
**Choice:** `NumberInput.decimal` reads "82.4", "82,4" and Arabic-Indic digits; anything else (two separators, letters, exponent) is not a number. `LogWeightSheet` saves only a value above zero and shows "Enter a weight above zero." otherwise.
**Why:** A weight the user typed must not be rejected because of the keyboard's separator, and never guessed.

### The log-weight stand-in has a weight and a date only
**Question:** How much of the Body feature's entry form belongs in the seam?
**Choice:** One weight in the display unit and the date and time (not in the future). "Approximate", notes and waist are left to the Body feature.
**Why:** The seam fixes the name and the callback; the form is the owner's design.

### The merge driver keeps "ours" and valid JSON when it reports a conflict
**Question:** What does `scripts/l10n-merge.py` leave in the file when both sides changed the same key differently?
**Choice:** The merged catalog with our side's value for the conflicting keys, as valid sorted JSON, exit status 1, and the keys named on stderr. No conflict markers are written.
**Why:** Conflict markers make the catalog invalid JSON, which breaks the build and every script; a named key is fixed with one `l10n-add.py --force`.

### UI tests are chosen by the branch name, not by a file
**Question:** `.ci/ui-only-testing` file or branch name for running only some UI-test classes?
**Choice:** The branch name: `ui/<Class>`, `ui/<label>+<Class>+<Class.testMethod>`. A part that is not a test class is a label; a part that looks like one ("…UITests") but does not exist fails the run at once. A manual run takes the same list in the input `ui_tests`. A `ui/` branch without a class name runs the whole suite.
**Why:** A file would be committed on eight branches and then meet itself on main: merge conflicts, or one engineer's filter running on another's branch. A branch name needs no commit, cannot be merged and cannot be forgotten.

### The whole UI-test suite runs in four shards, split test by test
**Question:** How is the suite split, and how many macOS jobs may it take?
**Choice:** Four jobs (`UI_SHARDS` in `ci.yml`), each building for itself; tests are distributed one by one, heaviest first, using `.ci/ui-test-seconds.txt` (45 s for an unknown test). Shards 1 to 3 name their tests, the last one skips the tests of the others, so a test the script cannot parse still runs. The screenshots of all jobs are merged into one artifact `screenshots`; `scripts/ci-screenshots.sh` reads the log of every UI-test job.
**Why:** The screenshot tour is five long tests in one class, so splitting by class would leave one slow shard. Four shards plus the `ios` job use exactly the five macOS jobs GitHub runs at once; building in every shard (75 s) is simpler and safer than passing build products between jobs.

### No simulator pre-boot (D-177 confirmed)
**Question:** Four to seven minutes of every macOS job are the cold boot of the simulator, after the build. Start the boot as the first step of the job, so that it overlaps with the build?
**Choice:** No. Tried again (runs 52677065895 and 52678315695, a script that called `simctl boot` as the first step) and removed.
**Why:** The same result as D-177: with the boot in the background `xcodebuild -version` took 3.5 to 4.5 minutes instead of seconds and the build 3.7 to 4.6 minutes instead of 75 to 80 seconds. The first UI test started 9 min 48 s after the job began (before: about 8 min), and the `ios` job reached the end of its unit tests after 12 min (before: the whole job took 7 min 39 s). One run each.

### A failed UI test runs once more
**Question:** In three of four CI runs on a fresh simulator the app stopped answering the test runner for 30 to 90 s once, two to four minutes after the first launch (also in the old single-job run, in `MoreUITests`, where the test survived it). A test that is in the middle of its taps then fails. With four shards there are four fresh simulators per run.
**Choice:** `xcodebuild test-without-building -retry-tests-on-failure -test-iterations 2`: a failed test is run a second time; the job fails only when it fails twice. Both attempts are in the log, and a screenshot name used in both attempts is exported as `name` and `name-2`.
**Why:** The stall is a property of the runner, not of a feature, and cannot be fixed in a test. One retry keeps a real failure a failure (it fails twice) and costs time only when something failed.

### The rest timer bar builds its timeline only while a timer is shown
**Question:** The bar is placed unconditionally. Should it keep a `TimelineView` ticking twice a second when there is no timer?
**Choice:** No. `RestTimerBar.body` reads `services.restTimer.state` itself and builds the `TimelineView` (constant schedule) only for a timer that is shown.
**Why:** No wake-ups on the logging screen between rests, and the view tree is empty when the bar is hidden.

### Wait for the simulator list before the build
**Question:** On `main` (run 52686161809) one of four UI-test shards failed after 98 seconds: `xcodebuild build-for-testing` found no device for `name=iPhone 17` and listed only the placeholders, on the same machine image on which the other three shards found it. Retry the build, create the device, or wait?
**Choice:** A step before the build of both macOS jobs, `scripts/ci-wait-simulator.sh`: it asks `xcrun simctl list devices available` every 5 seconds until the device of `$DESTINATION` is listed, for at most 4 minutes. It never fails the job and boots nothing.
**Why:** The device exists on the image; the simulator service was not ready yet. Waiting for the thing the build needs is the smallest step that addresses that. Booting the simulator early stays rejected (see above), and a blind retry of the whole build would hide other errors.

