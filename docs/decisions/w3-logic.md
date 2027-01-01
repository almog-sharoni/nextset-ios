# Decisions: logic of the new workout screen

### D-640 What stands on the screen follows from the workout, its rests and the time
**Question:** The rest ends by itself, behind a sheet, under a finger, or by hand. Who remembers which of these it was?
**Choice:** `WorkoutModel.printPhase` works it out each time from the stored workout and the clock. The model keeps only what the store cannot know: which rest was seen last on this screen, whether a finger was down before it ended, and which set was saved here. A timer does nothing but say "look again".
**Why:** The same answer after a pause, a call or a closed app, and every row of the tables can be tested by moving a clock.

### D-641 A finger holds the end of a rest only if it was there before the end
**Question:** When does the next set wait for a finger?
**Choice:** When the finger came down while the rest was still running. Then the clock stands at 0:00 as long as the finger stays, also after the rest timer has forgotten that rest (8 s). A finger that comes later holds nothing. A list, a page or a keypad that is open goes before the finger: behind it the next set stands at once.
**Why:** Nothing may change under a finger, and nothing may come back that was gone already.

### D-642 "Start now" is a step for Undo
**Question:** Undo is to bring the rest back where it would be now. Nothing was stored that it could take back.
**Choice:** A step of its own, `restEnded`, stored before the rest ends. Undo takes only the ending back, so the rest keeps its old end and its chosen length. Once that end has passed, the step is left out and Undo takes the one before it, mostly the set.
**Why:** An Undo that changes nothing that can be seen looks broken. "Skip" on the Lock Screen gets no step: it has no Undo beside it.

### D-643 "Did it earlier?" is a step for Undo too
**Question:** So far only Undo of the whole set took a corrected time back.
**Choice:** A step `timed` with the time and the rest before. Other steps of this set keep the corrected time; only this one holds the old. "Just now", when it was just now, is no step.
**Why:** The contract asks for it, and a wrong tap must not cost the set.

### D-644 Undo moves to another exercise only for a set that is open again
**Question:** After the last set of an exercise the next one is on the screen already, with the old number still printed. Undo of a correction used to go back to the old exercise, and the page changed with it.
**Choice:** Only Undo of a saved set moves the place. Undo of "Start now" does so if the rest could not be seen otherwise. Answers, corrections, "Not done" and "Delete" leave it.
**Why:** One step takes back one thing.

### D-645 0 by mistake is asked about after the correction
**Question:** 0 reps ask nothing. And when the 0 is corrected to 8?
**Choice:** The question comes if this is the newest set and it never had one. A question that was answered or closed does not come back by itself. Which sets are asked about stands in one place, `SetRecord.isAskedAbout`; the finished screen uses it too.
**Why:** Without an answer the weight stays the next time, because of a slip.

### D-646 In turns: the number that was saved, the clock of the one that comes
**Question:** A, B, A: after the second set of A the rest that counts is the one of B. Which number is printed?
**Choice:** The set that was just saved. Its question stands below it. The clock is the rest of B, and `restSetID` says so: a changed length belongs to that set. If B has no rest left, the number is printed for a moment and the next set comes, like every set without a rest; that set can be answered in "Change a set" and at the end. Whoever opens an exercise by hand sees its own set.
**Why:** The number somebody has just tapped must not turn into another one.

### D-647 A set without a rest is printed for 0.9 s, a record until it stands
**Question:** What is shown when a set starts no rest, or one that is shorter than the motion?
**Choice:** The print ends first: 0.9 s, for a record 1.1 s. Then the next set.
**Why:** A motion that is cut off looks like a fault, and the number could not be read.

### D-648 The line under the clock is given to the block three times
**Question:** The edge of the two colours runs through the line, and a button in it must be touched.
**Choice:** `PrintBlock` takes the line as a part that is told its colour. It is drawn once in each colour, cut at the edge, and once on top without colour: the only one for a finger and for VoiceOver.
**Why:** As with the clock itself; one element, not three.

### D-649 One wording for the end of a rest in Hebrew
**Question:** "סוף המנוחה" and "המנוחה נגמרה" stood side by side.
**Choice:** "המנוחה נגמרה" in the app, the widgets, the notification and the shortcuts. Inside a sentence "בסוף המנוחה" stays. A test compares the built app with the built widgets.
**Why:** The same moment has one name.
