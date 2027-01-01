# 3D bodies: check of hands and drawing together

What a fresh look at `feat/body-metal` with `feat/hands` changed. The drawing code is also the base of the Anatomy look; the repairs of
`BodyEngine`, `BodyFigure` and `BodySurface` have the same words there (`docs/decisions/anatomy.md`) where both needed them.

### D-795 A body that nobody can see does not draw, and looks for itself
**Question:** SwiftUI reports that a view scrolls in or out, but not that it starts off screen, and nobody reports a sheet over it.
**Choice:** Before each moving picture `BodySurface` checks its place in the window, in every view that clips it, and behind
presented screens. Hidden: no picture, 4 looks a second. The first picture is always drawn.
**Why:** The workout screen has sheets, and a moving body behind one costs as much as one that is seen. Four looks a second are far less than 30 pictures.

### D-796 The chip says when something is ready
**Question:** The rest pose and the smaller copies of a picture counted as made when the work was handed over.
**Choice:** They count when the chip has reported them without an error. A load that iOS refused because the app was leaving the screen starts again when the app is active.
**Why:** Opening the app and leaving at once could leave a body that stayed invisible until it was loaded again.

### D-797 The angle has one owner per body
**Question:** `Body3DView` kept the angle the user chose when another exercise came; the new body began at its own angle, and VoiceOver said and turned the old one.
**Choice:** A new body, or a new start angle, clears the choice. A view that SwiftUI makes again for the same body begins at the choice. Coming back from another tab does not load again.
**Why:** What is said and what is shown must be the same.

### D-798 Overhead extension begins with straighter arms
**Question:** The cue says "straighten the arms overhead", but the elbows were bent 33 degrees at the top.
**Choice:** The dumbbell starts 1.6 cm higher: 19 degrees. The target is now 5 to 20 instead of 5 to 35. The other moments are the same within a degree.
**Why:** A coach would call the old top an unfinished repetition.

### D-799 The straight bar of the pushdown is 3 cm thick
**Question:** It was drawn 4.8 cm thick, much thicker than the barbell.
**Choice:** Radius 0.015 m.
**Why:** Cable attachments are about as thick as a barbell, and the fingers close around it.

### Checked
CI run 53175448244: 664 unit tests passed; the sheet of stills failed (a cancelled task shown as an error) and was repaired.
CI run 53179398915, with the final code: all six tests of `Body3DUITests` passed, `testWorkout` on its second try (the first ended with "timed out while requesting
a screenshot" on a Mac that had needed 58 s to start the automation). The unit tests did not run again after two small
later changes (a lock closure, how one test waits). The Release build was compiled only in `feat/body-anatomy`, with the same change.
