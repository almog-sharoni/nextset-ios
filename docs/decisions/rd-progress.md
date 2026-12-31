# Decisions: Progress, past workouts and body weight (redesign)

### One-line cues of the exercises
**Question**: The exercise screen shows one line on how to do it. The catalog had no such text.
**Choice**: 38 short cues, one per movement, shortened from the comments of MotionKit, in English and Hebrew (`ExerciseCue`).
**Why**: The drawing needs the line. An exercise without a movement shows none.

### Changing a set of a past workout
**Question**: Drawing 18 ("Change a set") belongs to the workout screens and was not on the base branch.
**Choice**: A small `PastSetSheet` made of the shared parts (numbers, answers, set type, delete). To be merged with the workout sheet.
**Why**: Changing a past workout needs it, and a shared part must not be written twice for long.

### Cancelling the change of a past workout
**Question**: Changes are stored at once, but the drawing has a cross.
**Choice**: The workout as it was is kept in memory; the cross asks once and writes it back. "Done" removes unticked sets after one question.
**Why**: No logged set is lost by a stop of the app, and the cross still does what it says.

### Headline without a comparison
**Question**: Four or more workouts, but no exercise done twice in 8 weeks.
**Choice**: "You're holding steady" with "No exercise was done twice in 8 weeks."
**Why**: "0 of 0 exercises" says nothing.

### Progress without a workout
**Question**: The empty screen has only "Go to Today".
**Choice**: Below it two rows stay: past workouts and weight.
**Why**: Walks and weigh-ins exist without workouts and must stay reachable.

### "Heaviest yet" in the list of past workouts
**Question**: Which record is named in the second line.
**Choice**: Only a new heaviest weight (for assistance: least help) after an earlier workout with the exercise.
**Why**: Other records would mark almost every row.

### Unit symbol in Hebrew
**Question**: The Hebrew drawings write the unit in Hebrew.
**Choice**: Kept the app-wide `WeightUnit.symbol` ("kg").
**Why**: It is a shared part used by every screen; changing it for some screens would be inconsistent.

### Muscle filter on "All exercises"
**Question**: Drawing 34 has no filter; section 13 assigns chips under the search.
**Choice**: Chips under the search.
**Why**: Section 13 lists the function.
