# Decisions: last round of the redesign

### Rest time in 48
**Question**: The design first had 36/40 for the rest time, the drawings of the resting screen look larger.
**Choice**: 48/50, regular (decided by the lead); from 10:00 it shrinks to fit its place.
**Why**: It is the number that is read from the floor, at arm's length.

### Digits keep their own widths, except in running times
**Question**: The contract asked for digits of one width everywhere.
**Choice**: Only what counts while it is looked at (rest, the clock of the workout, the Live Activity), a keypad field and the days of the calendar use `.monospacedDigit()`. All other numbers are set like text.
**Why**: "11 kg" in digits of one width has holes, and that is not how the drawings look.

### Tab symbols are drawn and never mirrored
**Question**: The nearest SF Symbols looked different from the drawings, and in Hebrew the rising line of Progress was turned around, so that it seemed to fall.
**Choice**: Three template images drawn in code from the drawings (`TabSymbol`), the same in both languages.
**Why**: Time runs from left to right in all charts of the app, also in Hebrew.

### No notice about a heavier weight on Today
**Question**: Today had a card about the recommended increase besides the sentence.
**Choice**: The sentence under the headline says it; the card is gone.
**Why**: One sentence on Today, as drawn. The workout itself explains the new weight where it is lifted.

### Offers follow the open sets
**Question**: "Back to 37.5 kg" and "Go up to 45 kg" could be shown after the numbers had been changed by hand.
**Choice**: An offer is made only while the sets that are still open hold the value that it starts from. "Back to" changes the weight only, not the reps.
**Why**: A button must do what it says, and typed reps are not overwritten.

### Taking it easy is for one day
**Question**: "Take it easy today" stayed on until the workout was finished or somebody switched it off.
**Choice**: The date is stored; at midnight it is over.
**Why**: It says "today".

### A forgotten workout ends with its last set
**Question**: Somebody finishes yesterday's workout this morning. How long was it?
**Choice**: When the last set (or walk) is more than two hours old, the workout ends at its time.
**Why**: A workout of 14 hours would spoil the usual duration and the totals.

### One rule for "about 50 minutes"
**Question**: Today, Plan and the drawings counted minutes in different ways.
**Choice**: `UsualDuration.of` everywhere: the median of the last sessions of the day, from three sessions on; else an estimate from sets and rests, to 5 minutes.
**Why**: The same workout must have the same length on every screen.

### Eight everyday names for the muscles in lists and filters
**Question**: The library filtered by 14 muscle groups, the drawing by "Chest, Back, Legs, Shoulders, Arms".
**Choice**: `BodyPart`: chest, back, shoulders, arms, front thighs, back thighs (with the buttocks), calves, belly. Only parts with an exercise get a chip. The search also finds the exact names. The form of an own exercise keeps the 14 groups.
**Why**: Few words that everybody knows, and the same ones as in "Sets last week".

### Sets for the buttocks are counted from what an exercise is for
**Question**: "Buttocks" in "Sets last week" counted only exercises whose main muscle they are.
**Choice**: They count when they are a main or a helping muscle, and are left out of the picture when there is no such set.
**Why**: Leg presses and squats train them, and "0" would be wrong.

### "Heaviest yet" once in the list
**Question**: The words stood under many of the past workouts.
**Choice**: Only at the newest workout with a new heaviest weight, under its date. The page of a workout still marks each set that was a record.
**Why**: In a list it is news only once.

### The times of a past workout
**Question**: Which times can be chosen, and what does an end after midnight mean?
**Choice**: Moving the start moves the end with it. An end before the start is on the next day when that makes at most 12 hours. Nothing is in the future. The times of the sets move along.
**Why**: Two time fields are enough, and no impossible workout can be stored.

### A past workout without a set
**Question**: What happens when every set of a past workout is taken out?
**Choice**: "Done" asks: delete the workout, or keep editing. Deleting can be undone and then brings back everything as it was before the change. An exercise without a set is removed.
**Why**: An empty workout counts as a training day and is not one.

### Warm-ups are not counted
**Question**: "17 sets": with or without warm-ups?
**Choice**: Without, on every screen.
**Why**: The plan speaks of working sets only.

### Walks and runs can be opened everywhere
**Question**: In the past workouts a walk was a row without a way on (D-388).
**Choice**: A tap opens the sheet of the walk, in the list, in the calendar and in a workout.
**Why**: A typing mistake must be easy to correct.

### Messages of a restore in plain words
**Question**: A damaged file showed a text for engineers.
**Choice**: One sentence that says what is wrong with the file; the rest stands behind "Technical details". A copy from a newer version has no details at all.
**Why**: Nobody can act on the name of a field.

### What stays different from the drawings
- Settings are a list of the system: its cards have no fine edge and shadow.
- The buttons at the top of Today and Progress stand 4 to 6 points lower, below the safe area.
- Menus, alerts, wheels and the keypad are those of iOS.
- The failed save [71] is an alert of the system.
