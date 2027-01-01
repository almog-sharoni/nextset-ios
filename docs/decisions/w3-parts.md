# Dial and print block (workout screen, version A)

### One number for 60 points of the finger, not for the 155 points the numbers stand apart
**Question:** The row follows the finger exactly; but two neighbours stand 155 pt apart, and three numbers less would be a slide over the whole width and more.
**Choice:** A notch is 60 pt (`DialScale.notch`): the row moves with the finger without delay, in a fixed proportion. The first 14 pt start softly, so that a slipping tap does not shake the row.
**Why:** 10 to 7 is one movement of the thumb, and every number has its own tick. The prototype of the workout screen uses the same 60.

### Tap or slide is decided while the finger is down, and shown
**Question:** A tap may slip up to 40 pt and still counts; a slide never saves.
**Choice:** A touch is a slide, and stays one, as soon as another number is in the middle, or the finger is 40 pt away, or it is 20 pt away and went 1.5 times more sideways than up or down. All else is a tap. While lifting the finger would save, the number and the block stay pressed.
**Why:** A slip goes up or down, or is short. Speed does not matter (first it did): a slow slide of 30 pt must not save either. A tap can never mean a number that is not seen in the middle.

### A finger on a rolling row stops it and saves nothing
**Question:** Somebody flicks and touches again before the row stands.
**Choice:** While more than a quarter of a number is left to go, the touch only stops the row. After that it is a tap on the number that is landing.
**Why:** Before, nobody can know which number was meant.

### A flick that has not left its number goes to the next one
**Question:** Short, quick flicks would fall back.
**Choice:** From 240 pt/s the row goes one on if the finger has not passed a number yet. After that only the speed decides: slow ends stop at the nearest number, 600 pt/s run on by 1.5 numbers, 1,200 by 4, the fastest by 20.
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

### In the rest only the colour and the clock are drawn again
**Question:** UI tests of other screens timed out while the clock changed ten times a second.
**Choice:** The ten pictures a second of a rest are inside one view that is hidden from accessibility. The element of the clock lies outside, and its value changes once a second. Every picture of the whole block is asked for only while something moves.
**Why:** Less work in the minutes the phone just lies there, and nothing for VoiceOver to follow.

### The deep colour of a very dark own colour
**Question:** 42 % darker than `#123456` can hardly be told from it.
**Choice:** Darker until both differ by 1.5 : 1; beside a nearly black plate, where that is impossible, a little lighter instead.
**Why:** Otherwise nobody sees the rest go by.

### Numbers of the contract
**Question:** The contract of the workout screen came while this was built.
**Choice:** Its changes P1 to P7 are in: places of the rest with room for the question, tap and slide, the length of a flick, the small clock, a caption that can be absent, the clock for VoiceOver, the names for UI tests (`workout.main`, `workout.rest`, `workout.number`).
**Why:** The screen can be built on these parts as they are.

### The screen gives the block its places
**Question:** In a `ZStack` with a page the block was offered the height of the glass and counted the safe areas twice: it stood 96 pt too low.
**Choice:** `PrintBlock` has no reader of its own. The screen makes one `PrintGeometry(proxy)` and uses it for the page and for the block.
**Why:** Two measurements of one screen can differ, one cannot.

### One set is one tap, also when the phone is slow
**Question:** In the first UI test run two quick taps gave two sets: both waited in line before the screen could draw the rest.
**Choice:** "Done" sleeps from the moment it was tapped. The next phase decides when it wakes up.
**Why:** What the screen shows is no lock.
