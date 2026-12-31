### The rest of an exercise follows from its last logged set
**Question:** Every exercise keeps its own rest. Where are those rests kept?
**Choice:** Nowhere: a rest starts at `SetRecord.completedAt` of the newest logged set of its exercise and lasts the rest time of the exercise (in a superset the longest of the group, from the last set of the round). `WorkoutLog.rests` (saved with the open workout, not in a backup) holds only what does not follow from the sets: the order of logging, a length, "+30 s" or "Skip" chosen by hand, taking turns, and the offer about a late log. Every part of it is optional when read.
**Why:** Logging B cannot touch the rest of A, a corrected time moves the rest with it, two sets in a few seconds are one rest from the last one, Undo is right by itself, and a restart, a reboot or a workout of an older version give the same rest. A mistake in it cannot lose a set: the set is saved first.

### One rest sounds: that of the exercise that is next
**Question:** There is one notification, one alarm and one Live Activity. Whose rest do they show?
**Choice:** (1) The running rest of the exercise that is on screen, or that comes next after a set. (2) If that one was not in play yet and the exercise that was logged is finished: the rest after its last set. (3) Otherwise what was shown before goes on, unless it belongs to the same exercise, superset or pair. After A, then B by hand, the person stands at B: the rest of B. Going back to A shows and sounds what is left of A. Looking at an exercise nobody has started changes nothing. A rest that was ended by hand makes no sound, and no other one takes its place until the exercise changes.
**Why:** What the screen shows is what will sound. The Lock Screen names the set that follows this rest, in a superset the next one of the round.

### A clock that is changed never makes a rest longer
**Question:** The rest is counted from a stored time. What if the clock is set back or ahead?
**Choice:** Ahead: more has passed, the rest is over sooner. Back, so that the last set lies more than 5 seconds in the future: that exercise has no rest. Which set is the newest is decided by the order of logging, not by the time.
**Why:** How much has really passed is not known then. No rest is better than one of an hour.

### A set that was probably done earlier: when it is said
**Question:** Somebody forgets to log, goes on, logs later, and the rest starts again. When does the app offer the earlier time?
**Choice:** Never before logging, never blocking: the new rest runs, and `lateLog` stands beside it for 10 seconds. Only for a normal set (no warm-up, no drop set) that starts a rest and has a logged set before it in the same exercise that was no warm-up. Two cases:
- **The rest was simply going on** (guess: keep that rest). The set before was the newest one of the whole workout, more than 10 s ago, at least 10 s of its rest are left, and either the new set came sooner than *time of a set + a quarter of the rest*, or the rest was ended by hand at most 15 s ago. Time of a set: 10 s + 3 s for each repetition, between 20 and 60 s. With 10 repetitions and 2:00 of rest: more than 10 s and less than 70 s after the set before.
- **The rest was over long ago** (guess: the nearest of 1, 2, 3 minutes to *time since the rest ended − time of a set*). All rests of the workout have been over, and nothing was logged, for more than 2 and at most 20 minutes.

A case that was shown and not used is not shown again in this workout. Choices never lie before the set before of the same exercise, the start of the workout, or in the future. Taking one corrects the time of the set and so its rest; Undo takes the whole set back.
**Why:** After a rest cut short on purpose a set takes its own time: with a quarter of the rest used it is no longer unlikely. Who always rests less sees it once. Up to 10 s is typing in two sets one after the other. Beyond 20 minutes it was a break, and a guess of 3 minutes would be wrong. Who logged another exercise in between did not forget.

### A, B, A takes turns
**Question:** Two exercises are done in turns without a superset in the plan. When does the app follow?
**Choice:** When the last three logged sets, warm-ups left out, are A, B, A, neither is in a superset and B has a set left. From then on the next exercise after A is B and after B is A, each with its own rest. It ends when a third exercise is logged, when the same one is logged twice in a row, when one is finished, or by "stop"; a stopped pair does not start again in this workout. Undo of the set that caused it takes it back. Looking at another exercise does not end it. The plan, the superset numbers and History know nothing of it.
**Why:** One change (A, B) is somebody whose machine was taken; the way back shows intent. A warm-up in between says nothing about order.

### A set waits after one minute
**Question:** When does a forgotten set count as waiting?
**Choice:** 60 seconds after the end of the rest that was waited for, or after the last set when there was no rest. `LoggedWorkout.waitingSet(now:)` names exercise, set and since when. Nothing waits before the first set or after the last.
**Why:** One minute is the way back to the machine and the set itself.

### "Always" writes the exercise, today and the plans in one step
**Question:** What does "Always for …" change?
**Choice:** `ExerciseRecord.restSeconds`, `WorkoutExerciseRecord.restSeconds` of today, and every `PlanItemRecord.restSecondsOverride` of the exercise is removed, in one save with one Undo message. Undo puts exactly these values back; sets logged since stay. In a superset the exercises that would rest longer than the new time get it too. "Only now" is one rest: the running one, or the one the next set starts. Limits 0:15 to 10:00. A time that has already passed ends the rest without a sound.
**Why:** The superset rests as long as its longest exercise: without this the choice would change nothing. If the save fails, all of it is rolled back.
