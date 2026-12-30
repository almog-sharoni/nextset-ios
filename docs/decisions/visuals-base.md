### Red is the muscle colour inside a body, the plate colour everywhere else
**Question:** The working muscle of a figure is red, and red is also the plate of Upper A. How are they told apart?
**Choice:** Muscle red (`VisualColors.workingMusclePrimary`) fills only areas inside a drawn body (figure, badge, muscle map strip). It is never a dot, bar, header, button or text; the one exception is the small colour key beside the words "Main muscles" and "Also working" in `MusclesStrip`. A figure stands on a neutral card or tile and is never tinted with, or placed on, a plate colour, also on the screens of a workout. The names of the muscles are next to it or in its VoiceOver label. Weekly sets on the muscle map use the teal steps, never red.
**Why:** The approved pictures are red, and one colour for "this muscle works" on every screen is easier to learn than a figure that changes with the plate. Shape and place separate the two meanings.

### Seeded exercises have a fixed figure, own exercises store a choice
**Question:** Where does the figure of an exercise come from?
**Choice:** By the exercise's id for the 36 seeded ones, even when a `movementID` is stored on them; from `ExerciseRecord.movementID` for own ones. No choice or an unknown id shows the muscle badge. The id is stored and backed up as it is, also when this version does not know it.
**Why:** A renamed seeded exercise keeps its picture, and a backup of a later version never fails or loses the choice.

### Adding `movementID` does not make a new schema version
**Question:** The store of an installed app has no such column.
**Choice:** The property is optional, the schema stays 1.0.0, and the container is opened without a migration plan while the plan has no stages (`AppMigrationPlan.current`). SwiftData adds the column.
**Why:** A plan that lists only the new shape refuses a store of the old shape. `LiftDataSchemaTests` opens a store without the property.

### A figure rests with Reduce Motion, in Low Power Mode and in UI tests
**Question:** When does a figure move by itself?
**Choice:** On appearance, unless one of the three is on; then it is the still picture of the movement with a play button. The user's tap wins either way. It stops off screen and when the app is not in front.
**Why:** Movement nobody asked for is tiring and costs battery; a still picture makes screenshots repeatable (`-uiTestingFigureMotion moving` turns it on).

### The figure is never mirrored
**Question:** Does a right-to-left layout flip the figure, or the direction of the drag?
**Choice:** Neither. The buttons around it follow the language.
**Why:** Left and right hand are facts of the exercise, and a finger that pulls to the right moves the front of the figure to the right in every language.

### Sixty pictures are the loop
**Question:** How does a figure stay smooth?
**Choice:** A repetition goes out and back on one path, so 61 pictures per angle are the whole loop. They are computed away from the main thread, the needed one first, and thrown away when the angle changes or the figure leaves the screen. Thumbnails are bitmaps, drawn once per size, appearance, contrast and scale.
**Why:** Computing costs a few milliseconds per picture; drawing it again costs much less.

### MotionKit is optimised in debug builds
**Question:** Without optimisation one picture takes about ten times longer.
**Choice:** `-O` as an unsafe flag for debug builds of the two drawing targets.
**Why:** Debug builds run on the simulator, in the UI tests and from Xcode on a phone. Unsafe flags are allowed for packages used by path.

### Thumbnails do not grow with the text size
**Question:** 44, 56 or 64 pt at every Dynamic Type size?
**Choice:** Yes; they are hidden from VoiceOver because the exercise's name stands next to them.
**Why:** At the largest sizes the text needs the width.
