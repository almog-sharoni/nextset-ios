# Decisions: workout (the logging screen)

### A second tap on a done set marks it not done
**Question:** The done button logs a set with one tap. What does a tap on a set that is already done do?
**Choice:** It marks the set not done again (the values stay). A second tap on the same set within 0.7 seconds of the tap that logged it is ignored. Un-doing the set that started the rest timer also clears that timer.
**Why:** A wrong tap has to be as cheap to take back as it was to make, without a confirmation between sets. The short guard keeps an accidental double tap from logging and un-logging in one go.

### A set with a blank weight or blank reps is never logged by a tap
**Question:** What does the done button do when weight or reps are not filled in?
**Choice:** It opens the set editor instead of logging. A typed 0 counts as filled in (a bodyweight exercise has the weight 0). **Done** in the editor marks the set done whatever is filled in; what is blank stays "–".
**Why:** Unknown values are never written as 0, and a set logged with nothing in it is almost always a mistake. The editor is where the missing number is typed, so the tap is not lost.

### The set row is one line for VoiceOver, with the done button as its action
**Question:** A set row holds a type badge, the values, the RIR and the done button. How does VoiceOver read it?
**Choice:** As one element: "Set 2, 45 kilograms, 10 reps, 2 reps in reserve", value "done" or "not done". The double tap does what the done button does; "Edit set" and "Delete set" are custom actions. The set type is changed in the set editor when VoiceOver is on.
**Why:** docs/DESIGN.md section 6 asks for one sentence per set row. Four separate controls per row would be forty swipes for ten sets.

### The step of − and + in lb is the matching pound plate pair
**Question:** An exercise has its step in kg (2.5 kg). What do − and + change when the unit is lb?
**Choice:** Twice the kg number, rounded to half a pound and at least 0.5 lb: 2.5 kg → 5 lb, 1.25 kg → 2.5 lb, 5 kg → 10 lb, 1 kg → 2 lb. The step is applied to the number as shown and the result is stored in kg without rounding, so the number on screen moves by exactly one step.
**Why:** 2.5 kg is 5.51 lb; stepping by that gives numbers no pound plate can make. A gym with pound plates has 5 lb where a kg gym has 2.5 kg.

### The quick RIR question is asked for one set at a time and not for warm-ups
**Question:** When is "Reps in reserve?" shown above the bottom bar?
**Choice:** After a set without RIR was marked done, unless it is a warm-up set. It shows the whole values 0 to 4+ and a "½" chip that switches to the half steps (shown as ranges). It goes away with an answer, with "Not now", when another set is marked done (the question is then about that set), or when the set is un-done or deleted. It is never asked again for a set by itself; the RIR can always be set in the editor.
**Why:** One row of chips can be answered with one tap between sets; nine chips cannot. A warm-up has no meaningful RIR, and the progression rule ignores it.

### The bottom bar shows the rest timer first, then the next set
**Question:** What does the bar at the bottom of the workout show?
**Choice:** While a rest timer runs: the timer. When it is over (or skipped, or none was started): the next set that is not done, with a done button. When every set is done: "Finish workout". The next set is the first not-done set after the set that was completed last, in the same exercise first, then in the exercises after it, then from the top; in a superset it alternates between the members round by round.
**Why:** During the rest the one useful thing is the time left; after it, the one useful thing is the next set. Following the last completed set respects a lifter who does the exercises out of order.

### Finish with no done set offers Discard, not an empty workout
**Question:** What does "Finish" do when no set is marked done and there is no cardio and no note?
**Choice:** The finish sheet says that there is nothing to save and offers "Discard workout" (with the usual confirmation and Undo) and "Keep logging". There is no way to save an empty workout.
**Why:** An empty finished workout would count as a session in the history, the schedule and the progression rule.

### The finish summary is shown before and after finishing, in the same sheet
**Question:** Where is the success state of a finished workout shown?
**Choice:** In the finish sheet: duration, sets, volume and new records with "Finish workout" / "Keep logging", then, after finishing, the same numbers under "Workout saved" with one "Done" button. Closing the sheet in any way closes the workout screen.
**Why:** One place, no extra screen, and the numbers the user just confirmed are the numbers they see saved.

### Volume in the finish summary is converted as a whole
**Question:** How is the volume shown in lb?
**Choice:** The stored kg volume is converted to lb once and shown without decimals ("12,345" is written "12345 lb").
**Why:** Converting every set and summing rounded numbers would give a total that differs from the stored one by rounding noise.

### A finished workout is edited on the same screen, and Done drops sets that are not done
**Question:** How does the edit mode of a finished workout differ from logging?
**Choice:** The screen is the same; the title shows the date instead of the running clock, there is no rest timer, no next-set bar, no RIR question, no minimise and no discard. "Done" closes the screen. Sets can be added and un-done while editing; if any set is not marked done when "Done" is tapped, a confirmation names their number, and on confirmation they are dropped (the workout is finished again through the store). The mode is decided once, when the screen first reads the workout.
**Why:** A finished workout holds only done sets (SPEC). Deciding the mode once keeps a workout that was just finished on the logging screen from flipping into edit mode under the finish sheet.

### Swapping, removing and reordering exercises are available in both modes
**Question:** Which exercise actions does the edit mode of a finished workout offer?
**Choice:** All of them: swap, notes, machine or seat, history, move up and down, remove (with Undo), add exercise, add cardio.
**Why:** The spec asks for the same UI; a wrong exercise in an old workout is exactly what editing is for.

### The swap sheet hides floor exercises with a notice when the user is not feeling well
**Question:** "Not feeling well" hides floor exercises from the swap candidates. Does the user see that?
**Choice:** The sheet shows a line under the list saying that floor exercises are hidden today. In the workout itself a floor exercise that is already there keeps its place and gets a line offering to swap it.
**Why:** A filter the user cannot see looks like missing data.

### Cardio is saved with the Save button of its sheet
**Question:** Every change saves at once; does the cardio sheet save while typing?
**Choice:** No. A new cardio entry exists only after "Save"; "Cancel" leaves nothing behind. Editing an existing entry also saves on "Save". Empty fields are stored as not recorded.
**Why:** Saving a new entry while its first digit is typed would create half entries that have to be deleted again. Nothing typed is lost by this: the sheet is in front until Save or Cancel.

### Notes and the machine setting save while typing
**Question:** When are the workout note, an exercise note and the machine or seat setting saved?
**Choice:** On every change of the text, through the store; "Done" only closes the sheet.
**Why:** The rule "never hold unsaved state in memory": a force-quit in the middle of a sentence loses nothing.

### The mini bar counts all sets of the workout
**Question:** What does "sets done" on the mini bar count?
**Choice:** Done sets of all types out of all sets of the workout ("5/17"), next to the elapsed time, or the rest countdown while a rest runs.
**Why:** It is the same count as the progress of the exercise cards added up, so the two never disagree.

### The set editor opens at three quarters of the screen
**Question:** docs/DESIGN.md 4.2 asks for a medium sheet with everything reachable by thumb. At half height the second row of RIR values is cut and the set type is hidden behind **Done**. What gives?
**Choice:** The sheet opens at 75 % of the height (and can be pulled to full height); at the accessibility text sizes it opens at full height. Its background is opaque.
**Why:** Seeing weight, reps, RIR, set type and Done at once matters more than the exact detent. On the glass of a half-height sheet the filled buttons were also drawn grey.
