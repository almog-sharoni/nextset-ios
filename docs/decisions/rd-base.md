# Decisions: base of the new design

### Colours are numbers in code, not in the asset catalog
**Question:** Where do the tokens of docs/DESIGN.md 2.1–2.3 live?
**Choice:** `App/Shared/Design` (`ColorPair`, `Neutrals`, `WorkoutColors`), used by the app and the widget. Only the accent (petrol) stays in the asset catalog.
**Why:** Figures and thumbnails are drawn away from the main thread, a colour the user picks is derived by calculation, and unit tests can check every contrast.

### Sheets in dark mode
**Question:** The contract has other values for a sheet than for a page in dark appearance. How does a part know where it is?
**Choice:** `page`, `soft` and `line` read `userInterfaceLevel`: the system says "elevated" inside a sheet.
**Why:** The same part works in both places without a parameter.

### Increase Contrast
**Question:** The contract asks for stronger values and gives none.
**Choice:** `text`, `edge` and `muscle` go 35 % toward black (light) or white (dark); `rim` becomes `edge`; `ink`, `sub`, `faint`, `soft2`, `line`, `destructive` have their own values.
**Why:** The same rule for ten colours and for one the user picks; a unit test checks the limits.

### Tempo of the person
**Question:** The contract says 3.6 s for a repetition, MotionKit has a tempo per movement (3.7 s for most).
**Choice:** MotionKit's.
**Why:** It was tuned per movement and the difference cannot be seen.

### Where the still picture stops
**Question:** The drawings show most exercises at step 6 of 0–11 and some at another one.
**Choice:** The table in `PersonStill.progress(of:)`.
**Why:** Measured in the sources of the drawings; a bench press is not recognisable at step 6.

### Someone who lies is wide
**Question:** At the height of a standing person a bench press would be wider than the plate.
**Choice:** `PlateStage.Size.maxWidth` limits it; the picture gets smaller and stands a little above the lower edge.
**Why:** As in the drawings of the bench press.

### Three tabs, old links
**Question:** What happens to `nextset://history`, `more/…`?
**Choice:** They open the same screens at their new places; `nextset://plan` is new.
**Why:** Widgets on the Home Screen keep their links after an update.

### Entries that are provisional
**Question:** Progress and Plan have no rows for the screens below them before they are rebuilt.
**Choice:** Buttons in their navigation bars (past workouts, body weight, all exercises). Whoever rebuilds the screen replaces them by the rows and keeps the identifier `open.<name>`.
**Why:** The app works all the time and the UI tests (`app.openScreen`) do not change.

### The bar of the open workout
**Question:** Is it on Today too?
**Choice:** No: only on Plan and Progress.
**Why:** Today's main button says "Continue" (docs/DESIGN.md 3).

### The undo steps are not part of the workout record
**Question:** Where are the open question and the ten steps saved?
**Choice:** As JSON in an optional property of the stored workout (`Workout.logData`), written together with the workout. Not in `WorkoutRecord`, so not in a backup; removed when the workout is finished. Not kept when a workout is discarded and brought back.
**Why:** They are the state of a screen. A backup keeps its format, and an optional property needs no migration.

### What a step puts back
**Question:** A step remembers a set. What if other sets changed since?
**Choice:** Only this set goes back; the others stay. A step whose exercise was taken out is passed over; a deleted set comes back even then, with its exercise.
**Why:** Undo must never lose a set or a number typed later.

### An older app and "run"
**Question:** What does an older version do with the new cardio type?
**Choice:** Nothing special: `CardioRecord.type` is text, it keeps "run" and shows it as a typed name.
**Why:** No value is lost in a backup in either direction.

### Letter spacing and line height
**Question:** The contract gives tight letter spacing (-3.5 % for titles) and a line of 46 for size 40.
**Choice:** No letter spacing for text, -2.5 % for the large digits; a line is never lower than 1.2 of the size (48 for 40), and the extra air of a style does not grow with Dynamic Type.
**Why:** Seen in the pictures of the simulator: the system font is already set tighter than the font of the drawings ("Upper A" came out 8 % narrower than drawn), a lower line cut off "g" and "y", and tighter digits lost the edge of the last one. Without letter spacing the widths agree with the drawings.

### "Done" is "בוצע"
**Question:** The old catalog said "סיום" for the button Done, the contract says "בוצע" under a plate.
**Choice:** "בוצע" everywhere.
**Why:** One English text has one Hebrew text, and "סיום האימון" is Finish.

### Tab symbols stay outlined
**Question:** The system fills the symbol of the chosen tab; the drawings show outlines.
**Choice:** Outlines, through the symbol variant of the label. The symbols are the nearest SF Symbols, not drawn by us.
**Why:** As in the drawings, and the system keeps weight and size right.

### The double-tap guard has a clock
**Question:** A unit test of the guard (0.7 s) failed on a slow CI machine.
**Choice:** `WorkoutScreenModel.uptime` can be held still by a test.
**Why:** The behaviour is tested, not the speed of the machine.
