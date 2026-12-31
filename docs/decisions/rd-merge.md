### Units in Hebrew

**Question**: rd-plan and rd-progress kept "kg" in Hebrew (and D-257 kept "km/h"), rd-workout and the contract write "ק״ג".
**Choice**: "ק״ג", "ליב׳", "ס״מ", "קמ״ש" everywhere. A number with its unit is one right-to-left piece with the number in
a left-to-right piece of its own (`LTR.measure`), so the unit stands left of the number and a minus sign or the dash of a
range never jumps. Replaces "kg in Hebrew" of rd-plan, the unit entry of rd-progress and the part of D-257 about symbols.
**Why**: one rule for all screens, and it is what the drawings show.

### One "change a set", one "walk or run"

**Question**: History and Today had their own sheets for the same things.
**Choice**: a set of a past workout is changed in a sheet that looks and works like the one of the workout (Save writes, the
cross writes nothing); Today and Progress use `WalkRunSheet` of the workout without a workout.
**Why**: the same job looks the same everywhere; two screens less to learn.

### Train without a plan opens the exercises

**Question**: an empty workout first showed "What are we training?" with a button.
**Choice**: started from Today without a plan, the workout opens the list of exercises at once.
**Why**: there is nothing else to do there; one tap less.

### Done goes back to Today

**Question**: the workout can be opened from any tab; where does "Done" on the last page lead?
**Choice**: always to the root of Today.
**Why**: the way starts and ends at the same place, and Today says what comes next.

### The red dot on the gear

**Question**: who sees it, and what does VoiceOver say?
**Choice**: only when the last copy is more than 30 days old, or there is none and the first workout is more than 30 days
ago. VoiceOver reads "Settings, Time for a new copy".
**Why**: a new user is not nagged; a dot alone says nothing to somebody who cannot see it.

### Start from the plan is the same start

**Question**: "Start" on a plan day did not pass on "take it easy today" and the lighter week.
**Choice**: it uses the start of Today.
**Why**: the same workout must get the same weights wherever it is started.

### A jump puts away what stands over a tab

**Question**: a link to past workouts while an exercise is open on Progress left the exercise on top.
**Choice**: `AppRouter.jumps` counts the jumps; Progress closes its own pages and sheets when it changes.
**Why**: a link must show what it names.

### "Done" is a button or a state

**Question**: the Hebrew catalog had one word, "בוצע", for the button that closes a page and for a workout that is done.
**Choice**: the button reads "סיימנו", the state "בוצע"; the state has its own key, `Workout or set is done`. In the same way
`Weight of a set` ("משקל") is apart from the body weight ("משקל גוף").
**Why**: the drawings use two words, because a button says what I do and a state says what is.

### The date at the largest text sizes

**Question**: Today showed the date above the headline at the accessibility sizes; drawing 90 has no date.
**Choice**: VoiceOver still reads it, the screen does not show it.
**Why**: headline, sentence, picture and Start fit on the first view.

### More workouts than planned

**Question**: "17 of 16 workouts" on Progress.
**Choice**: with more workouts than planned the row reads "Workouts: 17".
**Why**: a count above its whole reads like a mistake.
