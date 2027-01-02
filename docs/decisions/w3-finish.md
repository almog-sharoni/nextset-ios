The finish of the workout screen. Numbers reserved: D-680 to D-689; free on every branch when this was written.

### D-680 A save that failed leaves nothing in memory
**Question:** After "was not saved" the change stood in the store's memory. "Try again" found no difference and wrote nothing, and the next save of anything wrote it behind the person's back. Where is it taken out?
**Choice:** In one place, for every store: when a save fails, a new context takes the place of the old one (`StoreChanges.current`). It knows nothing but what the file holds.
**Why:** Every store saves each change at once, so what is unsaved is that one change. `rollback()` alone was tried and failed the tests (run 53253379558): it drops the change, but the models keep the new values.

### D-681 A set that is done again has no answer yet
**Question:** "Not done" keeps the answer (for Undo). Whose is it when the set is done again?
**Choice:** Nobody's: saving the set clears it, and the question is asked. Undo brings the old answer back with the old set.
**Why:** An answer that was given for other repetitions would decide about the weight of next time.

### D-682 The number of the dial survives "Hide workout"
**Question:** Where does the number of the dial live when the workout is put aside? The screen and its model go then.
**Choice:** In `AppServices`, for the open workout, in memory only. It ends with the app or the next workout.
**Why:** What was set with the finger must not change on the way to the plan and back. It is no result yet, so it is not stored.

### D-683 "Which weight?" of a saved set when the app goes away
**Question:** The typed weight of an open set was kept in the background, that of a saved set was lost with the app. Write it without "Done"?
**Choice:** Yes, as one step for Undo; the cross takes it back. In "Change a set" it waits for that page's "Done" as before.
**Why:** The keypad stands alone there. A person who types 60 and locks the phone means 60.

### D-684 A weight that is still not known asks where it stands
**Question:** A dash stood for the weight of the next set, also after a set was saved without one. It was overlooked.
**Choice:** While lifting, once the exercise has a saved set, "Which weight?" stands in the place of the weight. Before the first set the dash is `ink`. One tap opens the keypad in both cases: minus and plus have nothing to begin at.
**Why:** In the rest the question stands under the printed number; the same words in the same meaning go on where that page ends.

**Also:** The keypad is asked for again until it is there. It was asked for once, and in run 53281014915 the field stood there
for more than ten seconds without one, after the first keypad of a fresh simulator had needed 14 seconds to load.

### D-685 The clock of the phone is set back
**Question:** Taps that are refused for a moment, and the motion of a print, compared times of the phone. Set back by an hour, they refused for an hour.
**Choice:** What sleeps a moment counts by the time since the phone was started (`Uptime`). The print has a beginning and an end. A rest whose set lies in the future is over on the screen too, as LiftCore already said.
**Why:** Travel and a manual clock are ordinary.

### D-686 The numbers on the end screen
**Question:** Two sets could read as one number, and the numbers were small targets.
**Choice:** At least 0.62 of the size between two numbers, cells of at least 44 as high as the row with its name; many sets share the width evenly. With large text the names grow by 15 % at most and the numbers stay at least 28; then the list scrolls and opens at the exercise that is asked about.
**Why:** The list is for finding a wrong number and tapping it.

### D-687 The colour rises by one pixel
**Question:** How often is the colour of the rest drawn?
**Choice:** As often as it moves by one pixel: in a rest of two minutes ten times a second, in one of 15 seconds up to 60 times.
**Why:** Ten steps a second are seen in a short rest, and more than needed cost battery in a long one.

### D-688 Two "Undo" buttons after the length of a rest was changed
**Question:** The message "Rest changed" has an Undo, and the page has one at the top. Take one away?
**Choice:** No. The message takes back the length, which is a setting of the exercise; the one at the top takes back steps of the workout.
**Why:** The contract (4.6) asks for the message. Open for the owner.

### D-689 The time of the phone on the end screen of a dark phone
**Question:** On a dark phone the words on red and green are dark, but the time stayed white in two of three runs (53261439230), although the screen had the light appearance by then.
**Choice:** The appearance is set a second time when the colour has arrived behind the time. Then it was dark in 12 of 12 (53262949257). On a light phone the system itself chooses white on red; that stays.
**Why:** White on green can hardly be read (about 2 : 1); white on red can (3.7 : 1). `-uiTestingDarkPhone` makes the window dark for the test, because setting the simulator dark from a UI test had no effect (53260148033).
