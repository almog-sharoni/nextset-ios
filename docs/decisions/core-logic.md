### A finished workout never rewrites the seat
**Question:** What happens to the machine setting when a past workout is edited.
**Choice:** Only finishing an open workout remembers settings. A setting typed into a finished workout is remembered only when no later workout has that exercise.
**Why:** An old correction must not change what is set today.

### A re-ticked set of a finished workout keeps a time of that day
**Question:** Which completion time a set gets when ticked in a past workout.
**Choice:** The time it had before it was un-ticked (while the screen is open), else that of the neighbouring done set, else the end of the workout.
**Why:** It was not lifted now.

### A step defined in kg is a plate pair in lb
**Question:** How large a suggested step is in pounds.
**Choice:** `WeightSteps`: a multiple of 0.5 lb stays; otherwise twice the kg number (2.5 kg = 5 lb). Used by suggestions, buttons and labels (replaces the display part of D-337). The plan editor steps 0.5, 1, 2.5, 5, 10, 20 lb from that value.
**Why:** 105.5 lb cannot be loaded.

### Later sets follow a changed set
**Question:** Which sets follow.
**Choice:** Later open sets of the same entry and type that held the same value, field by field. Warm-ups never. Undo puts the followers back, not the edited set.
**Why:** The changed set is what was just lifted; the rest is the plan.

### "More than last time" is weight first, then reps
**Question:** What counts as more.
**Choice:** Better top weight (less assistance), else at the same weight more reps in total. Previous session on the same plan day first; lighter weeks are neither compared nor compared with.
**Why:** It matches double progression and claims nothing about sets without values.

### Thresholds of "How am I doing"
**Question:** When a verdict is honest.
**Choice:** 8 weeks. Strength: 3 exercises with 4 sessions over 21 days, best of first two against best of last two. Attendance: 2 counted weeks, on plan from 85 %, most from 60 %; a partial first week does not count. Body: two 7-day averages at least 21 days apart, under 0.5 kg is steady.
**Why:** Never claim progress from thin data.

### Usual duration needs three sessions
**Question:** When history replaces the estimate.
**Choice:** Median of the last 5 sessions of the plan day from 3 on (5 min to 4 h); else 45 s per set plus rests, rounded to 5 minutes, marked as an estimate.
**Why:** One or two sessions are not "usual".

### A muted rest alert plays a silent file
**Question:** "Timer sound" off also removed vibration on a locked phone.
**Choice:** The notification gets `RestSilence.wav`.
**Why:** iOS does not vibrate for a notification without sound. Needs the device check (row 5).
