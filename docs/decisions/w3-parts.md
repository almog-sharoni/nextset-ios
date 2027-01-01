# Dial and print block (workout screen, version A)

### One number for 60 points of the finger, not for the 155 points the numbers stand apart
**Question:** The row follows the finger exactly; but two neighbours stand 155 pt apart, and three numbers less would be a slide over the whole width and more.
**Choice:** A notch is 60 pt (`DialScale.notch`): the row moves with the finger without delay, in a fixed proportion. The first 14 pt start softly, so that a slipping tap does not shake the row.
**Why:** 10 to 7 is one movement of the thumb, and every number has its own tick. The prototype of the workout screen uses the same 60.

### Tap or slide is decided while the finger is down, and shown
**Question:** A tap may slip up to 40 pt and still counts; a slide never saves.
**Choice:** A touch is a slide, and stays one, as soon as another number is in the middle, or the finger is 40 pt away, or it is 20 pt away, clearly sideways (1.5 times more than up or down) and faster than 180 pt/s. All else is a tap. While lifting the finger would save, the number and the block stay pressed.
**Why:** A slip is up, down or slow; a slide is sideways and quick or far. A tap can never mean a number that is not seen in the middle.

### A finger on a rolling row stops it and saves nothing
**Question:** Somebody flicks and touches again before the row stands.
**Choice:** While more than a quarter of a number is left to go, the touch only stops the row. After that it is a tap on the number that is landing.
**Why:** Before, nobody can know which number was meant.

### A flick that has not left its number goes to the next one
**Question:** Short, quick flicks would fall back.
**Choice:** From 240 pt/s the row goes one on if the finger has not passed a number yet. After that only the speed decides: slow ends stop at the nearest number, fast ones run over up to 20.
**Why:** A short flick means "one more"; a finger that is not quite still at the end of a long slide does not.

### The number changes when the finger leaves
**Question:** The binding could follow every number that passes.
**Choice:** `value` is set once, at lifting, to the number the row will stop on. `onPass` tells each number on the way, for the word below.
**Why:** In the rest the value is a stored set: one change, one write, one step for Undo.

### Large digits are outlines
**Question:** Digits were cut on a real iPhone.
**Choice:** Dial, printed number and clock draw the outlines of the rounded system font (`NumberFace`). The width is known before, the size is worked out from it. A unit test checks every number from 0 to 100 at every place of the row on seven widths.
**Why:** Nothing can shrink or cut them, moving them needs no layout, and the number inside the colour and the one on the page are the same shape.

### Every motion is a function of the time
**Question:** How do springs, catching and interrupting fit together?
**Choice:** `DialFlight` and `PrintMotion` give the picture for any moment since their start; views only ask for it (`TimelineView`), and only while something moves. A new motion begins where the running one is.
**Why:** It can be tested without a screen and is right after a pause. The rest is read from its two dates in the same way.

### 120 pictures a second
**Question:** An iPhone Pro draws 60 unless the app says otherwise.
**Choice:** `CADisableMinimumFrameDurationOnPhone` in the Info.plist.
**Why:** The dial must stay under the finger.

### The block makes no sound and no haptic when the rest is over
**Question:** The notes of version A ask for two knocks.
**Choice:** That stays with the rest timer (`RestTimerController`), which does it already and knows the settings.
**Why:** Two signals would overlap.

### The place of "Done" and the clock sleeps for a moment after each change
**Question:** The clock lies where "Done" was, and "Done" where the clock was. A second tap would hit the other one.
**Choice:** `TapGuard`: the clock sleeps 1.5 s after a saved set; "Done" sleeps 0.7 s after a rest that ran out by itself and 0.3 s after any other change. A tap that comes too early keeps it asleep for another half second.
**Why:** A tap meant for the clock must not save a set.
