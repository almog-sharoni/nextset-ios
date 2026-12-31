### The first logged set moves an exercise ahead of the skipped ones
**Question:** Someone goes to a later exercise and logs there. Where does it stand from then on?
**Choice:** Directly after the last started exercise that stands before it, so in front of the unstarted ones in between. Started means: it has a done set, a warm-up too; a superset has started with the first set of any of its exercises. Nothing else moves: going there, typing a weight, "Not done" and deleting a set leave the order. A started exercise never moves by itself, and none ever moves down. Only the workout screen does this (`WorkoutEditor.logSet`); ticking a set of a past workout (`markSetDone`) never does.
**Why:** The owner should not have to drag. The rule needs no extra state, and by itself it keeps the started exercises at the top in the order in which they were done.

### A superset moves as a whole
**Question:** One exercise of a superset is logged early.
**Choice:** All exercises of the superset move together and keep their order among themselves, also when the second one was logged first. Another exercise that is logged between two turns goes behind the whole superset.
**Why:** The turns and the shared rest depend on that order.

### Undo of the set puts the order back, unless it was changed by hand
**Question:** What does Undo do about the order, also after a restart or when something was dragged in between?
**Choice:** The step keeps the order before and after the move (`WorkoutUndoStep.move`, saved with the log). Undo restores the order before when the exercises still stand as the move left them; one that was taken out, or added at the end, does not matter. If somebody dragged or swapped since, only the set goes back and the order stays. Logs without the field decode; their steps leave the order.
**Why:** An order made by hand is a decision. Nothing gets stuck by it: the next logged set puts its exercise in its place anyway.

### The notice about a third increase does not move to an exercise somebody else skipped
**Question:** D-145 applies "at most two increases" again after every change of the order, by position. A third exercise that is logged first at last time's weight would take one of the two places, and the notice would go to an exercise whose sets already hold the increase.
**Choice:** Exercises that have started are counted first and keep the notice they have. One counts when its increase was a recommended one, was taken, or is in one of its normal sets; it does not count when it stayed at last time's weight. The others follow in order as before. When an exercise is added or swapped, only an increase that this change makes the third one goes back to last time's values; one that was the third already keeps its sets.
**Why:** The move must change no number and no reason under somebody's hands, now or when something is added ten minutes later. Changes D-145 and D-198 for started exercises only.

### Next is the first exercise that is not finished
**Question:** "Next" looked down the list first and started from the top only at its end.
**Choice:** The first other exercise with a set to do, from the top; inside a superset first its other exercises. An exercise that was left half done therefore comes back before the ones that were never started.
**Why:** The same meaning everywhere: the round button, the slide, Today, the bar above the tabs and the Lock Screen. Nothing is forgotten at the end.
