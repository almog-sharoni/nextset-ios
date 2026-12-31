# Decisions: widgets (Today, Week, Home and Lock Screen)

### The widget reads a snapshot file, never the database
**Question:** How the extension gets its data.
**Choice:** The app writes `Widgets/snapshot.json` into the App Group after every change of the store or the settings and when it comes to the front or leaves it, plus pictures of the persons for light and dark. The extension only reads. The snapshot holds facts (plan days, finished workouts of the last 14 days, the open workout), and LiftCore `WidgetDay` works out a day from them with the same `Schedule` rules as Today.
**Why:** No second writer on the store, and midnight, the start of a week and another time zone are right without opening the app.

### Lock Screen kinds of both widgets
**Question:** The contract lists rectangular and inline for Today and circular and rectangular for Week; the task also asks for a circular Today.
**Choice:** Both lists. Circular Today: the sets of an open workout as a ring with "5/17", a plate sign with the minutes on a training day, a tick when the day or week is done, a moon on a rest day, a plus without a plan.
**Why:** It costs little and every kind then has an answer for every state.

### A workout done on a rest day leaves the widget on "Rest day"
**Question:** "Done for today" after a workout that was not planned for today.
**Choice:** As the Today screen does: only when the workouts planned for today are done.
**Why:** The widget must not say something else than the app.

### Nothing to read
**Question:** What the widget shows before the first unlock or before the app was ever opened.
**Choice:** "–" with "Unlock your iPhone" (file there but not readable, asked again after 15 minutes) or "Open NextSet" (no file). Only the widget gallery and the placeholder show made-up example training.
**Why:** Unknown is never invented.

### What is private on a locked iPhone
**Question:** No body weight is in these widgets; what still is private.
**Choice:** Workout names, set counts and the week's count on the Lock Screen kinds are `privacySensitive`; the system covers them when the person hides private data. The Home Screen is not marked. The snapshot file is left out of the device backup and can be read after the first unlock.
**Why:** The names are the person's own words.

### Start and Continue are links
**Question:** Button or intent.
**Choice:** Links (`nextset://today/start`, `nextset://workout`) on the medium widget; a small widget and the Lock Screen kinds open Today, or the workout while one is open.
**Why:** The person wants to see the workout anyway, and nothing has to write outside the app.

### Largest text
**Question:** How far widget text grows.
**Choice:** Up to the first accessibility size, scaled like a title. From XXL the small Today widget shows the mark of the workout instead of the person (a ring without the person while a workout is open, a smaller tick when done, no barbell when the week is done), the medium one drops the exercise count and the Week rows drop the weekday. A workout name longer than 16 characters leaves the exercise count off the medium widget too, so that the name can take two lines. On the smallest iPhones the pictures of the small widget shrink to stay under the words. The rows of the week stop growing at XXXL.
**Why:** 158 points of height hold no more.

### Weight widget later
**Question:** The contract has a third widget for body weight.
**Choice:** Not built.
**Why:** It belongs to the Apple Health step and was not asked for.

### Test launches write no snapshot
**Question:** Whether UI and unit tests fill the App Group.
**Choice:** No; the writer is tested in unit tests with its own folder, and the pictures come from the debug gallery (`-uiTestingWidgets`), whose page `live` writes and reads a snapshot of the launch's store.
**Why:** Tests stay away from real data (CONTRIBUTING section 7).
