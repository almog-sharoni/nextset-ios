# rd-plan: plan and library

### One exercise [32] belongs to Progress
**Question**: the task list names "exercise details", the folder table gives `Features/Progress` to the Progress engineer.
**Choice**: the library opens `ExerciseDetailView` (Progress). `LibraryExerciseView(exerciseID:)` is the settings screen [54] that its "…" opens. The settings are also in the menu of a picture in the library (hold it).
**Why**: one screen, one owner.

### Name, picture, muscle and equipment of an existing exercise
**Question**: [54] shows no fields for them.
**Choice**: "…" opens a short form (the own-exercise sheet without the numbers) with Save.
**Why**: a rename with a taken name must be able to refuse; a form can say why under the name.

### Tap a number to type it
**Question**: a step or rep count can be far away.
**Choice**: a system alert with one field. A value that cannot be stored says why and changes nothing.
**Why**: no inline fields, one thing at a time.

### Days off in the week sentence
**Question**: workouts without a weekday.
**Choice**: the sentence then names only the plan and the number of workouts.
**Why**: nothing invented.

### A day tapped again while building a plan
**Choice**: the workout of that day is removed; with exercises it offers Undo.

### Picker sheet
**Choice**: the same screen as All exercises with "Recently done" on top; it is closed with a cross ("Close"), not "Cancel".
**Why**: the contract avoids "ביטול" for closing.

### Muscle chips of the library
**Question**: [53] draws "Arms"; the stored muscle groups are finer.
**Choice**: one chip per muscle group of the exercises that exist.
**Why**: a combined chip would need a second grouping that nothing else uses.

### The person on the plate takes no taps
**Choice**: the plate with the moving person on the plan screens does not take part in hit testing.
**Why**: the person draws beyond its frame and swallowed the taps of the days of a new plan (seen in CI).

### "kg" in Hebrew
**Question**: the contract writes "ק״ג", the shared `WeightUnit.symbol` writes "kg" in every language.
**Choice**: left as is on the plan and library screens.
**Why**: one shared part for all screens; it is changed for the whole app at once or not at all.
