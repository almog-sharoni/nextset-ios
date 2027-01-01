# Base of the new workout screen (feat/w3)

What the three packets of the screen stand on: interfaces, words, identifiers. Numbers D-630 to D-639.

### D-630 The old and the new screen share one model until the join
**Question:** `pressMain`, the slide, the locks and `sheet`/`openSheet` go, but the current screen needs them and two other packets need their replacements at once.
**Choice:** The new functions stand beside the old ones in `WorkoutModel` (section "The print block"), and both write through the same store calls. `logCurrentSet(reps:)` is shared: with a number the place moves on at once, without one it slides as before. What only the old screen uses goes when `WorkoutScreen` is replaced.
**Why:** The app works at every commit, and nobody waits.

### D-631 The colours of the block are the roles of the palette
**Question:** `PrintColors` made its own deep colours and a darker yellow.
**Choice:** It only names roles: `lift`/`onLift` while lifting, `bright`/`onBright` and `deep`/`onDeep` in the rest, `printed`, `mark`, `plateEdge`, `word`. Should lifting and resting ever differ, the colour passes over with the dial.
**Why:** One place for colours. A workout without a colour is almost black on black in the rest in light mode (1.1 : 1): that is the palette, the test says so, and only the palette can change it. A very dark colour of the user's own (#123456) comes to 1.46 : 1; the ten colours of the app all reach 1.5.

### D-632 The yellow band is part of the printed number
**Question:** Where does the band behind a yellow number belong?
**Choice:** `PrintScene` draws it under the number (`PrintGeometry.highlighter`): from 0.05 of the size below the middle, 0.36 high but never into the question, as wide as the digits and 0.14 more, corner 12. It comes and goes with the printed number, is hidden from touches and VoiceOver, and is there for every colour whose palette has a `mark`.
**Why:** The number flies in ink; the marker stroke under it belongs to the print on the page.

### D-633 One Swift file for the words of table "Workout"
**Question:** Three packets need words from one catalog and must not edit the same file.
**Choice:** `WorkoutText` has a function for each string of `Workout.xcstrings`, with the names of exercises isolated inside. The catalog isolates every number in the Hebrew text. `l10n-audit.py` knows tables (`table: "Workout"` belongs to its own catalog), `l10n-add.py` has `--workout`.
**Why:** The catalog is complete from the start, no key can be missing or unused without the audit saying so, and "Done" can be "סיימתי" here and "סיימנו" elsewhere.

### D-634 `hold()` keeps an offer, `release()` starts its time anew
**Question:** What does a delete do that comes while the list is open?
**Choice:** It replaces the one before and is held as well. After the release the usual time runs with the same registration, so the message does not come in a second time. `dismiss()` and `performUndo()` work while it is held.
**Why:** The list keeps its Undo until it closes or the next change.

### D-635 The end of a rest is an event of the model
**Question:** `printPhase` is computed, but nothing that is observed changes when a rest runs out.
**Choice:** The model waits for the end of the rest that is shown and then counts (`endedRests`), which `printPhase` reads. `isTouched` keeps the rest at 0:00 while a finger is down; the screen sets it.
**Why:** No view has to ask the clock, and the motion starts once.

### D-636 Hints hear of events from the model
**Question:** Hints end when a set is saved, the dial was moved or the list was opened: who tells them?
**Choice:** `WorkoutModel` calls `WorkoutHints.note(_:for:)` at these three places. `WorkoutHints` is empty: `current(for:)` is `nil`.
**Why:** The packet of the hints fills one file and touches no other.

### D-637 What several files share stands in files of its own
**Question:** `WorkoutParts` is deleted by one packet while another one uses the kinds of sets, the seat and the offer from it; `ChangeSetView` held the head and the glass buttons that the keypad and the past workouts use.
**Choice:** `SetKind.swift` and `WorkoutShared.swift` hold them. `WorkoutPages.swift` has the pages of the list, `WorkoutListSheet.swift` a list that shows the old sheets as pages, so that the screen can open it from the first day.
**Why:** Deleting and rewriting files stays inside one packet.
