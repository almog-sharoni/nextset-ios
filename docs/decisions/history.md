# Decisions of the History feature

### A workout belongs to the day it started on

**Question:** Which day of the calendar (and which month of the list) shows a workout that started before midnight and ended after it?

**Choice:** The local day of `startedAt`, in the time zone of the user's calendar. The end time plays no part.

**Why:** One workout must appear on exactly one day. The start is the day the user went to train, and it is the same rule Today and the schedule use (`DayKey`).

### Month grid and month titles are Gregorian

**Question:** Which calendar draws the month grid when the device uses another calendar (Hebrew, Buddhist)?

**Choice:** Always the Gregorian calendar in the user's time zone. Weekday initials and month names follow the app language; the first column is the configured first weekday.

**Why:** `DayKey`, the schedule and the backup format are Gregorian. A second calendar system would need its own month arithmetic and its own tests for no request in the spec.

### A volume that is not known is blank, never 0

**Question:** What does the history show for the volume of a workout in which no set has a weight (or only assisted exercises)?

**Choice:** The list row leaves the volume out; the detail tile shows "–". "0 kg" appears only when LiftCore computed a volume of zero from recorded sets. The same holds for a missing end time: the row leaves the duration out, the tile shows "–".

**Why:** The product rule: unknown values are blank, never invented.

### Volumes are whole numbers with a thousands separator, in the display unit

**Question:** How precise is a workout's volume in the history?

**Choice:** Converted to the display unit, rounded to a whole number, grouped with "," in every language, followed by the unit: "8,420 kg", "18,564 lb". The formatting lives in `HistoryText` of the feature.

**Why:** A volume is a sum of many sets; decimals add nothing. The design-system example of the volume tile reads "8,420". If the finish screen formats its volume differently, the integrator can move `HistoryText.volume` into the shared presentation layer and use it in both places.

### The record count of a row comes from one pass over the history

**Question:** A row shows a trophy when the workout set records. `PersonalRecords.newRecords` reads the whole history for one workout; calling it per row is quadratic.

**Choice:** `HistoryIndex` walks the history once in chronological order, keeps the best values per exercise and counts for every workout what it beat. The count equals `PersonalRecords.newRecords(in:history:loadTypes:).count` (a unit test compares both on random histories). The detail screen calls LiftCore's function directly for its one workout.

**Why:** Years of history must not slow the tab down; the detail needs the events themselves, not only their number.

### The calendar marker: a letter for one entry, a number for several

**Question:** What stands next to the plate colour on a day with more than one workout, or with a workout and a stand-alone cardio entry, or with cardio only?

**Choice:** One workout: its first letter on its plate colour. Several entries (workouts and stand-alone cardio together): their number on the colour of the first workout. Cardio only: the cardio symbol on the neutral fill. VoiceOver reads every entry by name.

**Why:** DESIGN 4.3 asks for "dot plus first letter" and never colour alone; a letter cannot stand for two workouts, a number can.

### Turning the month selects a day

**Question:** Which day is selected (and listed under the grid) after the month changes?

**Choice:** Today when the month is the current one; otherwise the last day of the month that has an entry; otherwise the first day of the month.

**Why:** The list under the grid should show something useful without a second tap, and the selected day must always be in the month on screen.

### The grid stops growing at the first accessibility text size

**Question:** Seven columns do not fit a 402 pt screen at AX5. What happens to the grid?

**Choice:** The numbers and markers of the grid grow up to the first accessibility size (`accessibility1`) and stop there. Every cell stays at least 44 pt high, VoiceOver reads the full day, and the workouts of the selected day under the grid use the full text size.

**Why:** A calendar that scrolls sideways or wraps weeks is no calendar any more. The information of the grid is repeated in full size below it.

### Stand-alone cardio in the history

**Question:** How do cardio entries that belong to no workout appear, and what can be done with them here?

**Choice:** As rows of their own in the list and under the calendar, with a cardio symbol instead of a plate bar. They cannot be opened; a swipe deletes them with Undo. Cardio logged inside a workout is shown in that workout's detail only.

**Why:** SPEC lists history "as a list and a calendar" and cardio outside a workout; editing such an entry belongs to the screen that logs it.

### Deleting from the list

**Question:** Is the detail menu the only way to delete a workout?

**Choice:** No: a swipe on a row deletes the workout too. Both go through the undo service, so the Undo toast appears.

**Why:** The standard iOS gesture; nothing is lost because every delete can be undone.

### List or Calendar is remembered per device

**Question:** Where is the chosen mode kept?

**Choice:** In the app's defaults under `history.viewMode`, outside the backed-up settings. An empty history shows the empty state without the switch.

**Why:** It is a view preference, not data. With nothing to show there is nothing to switch.

### Repeat while a workout is open

**Question:** What does Repeat do when another workout is open already?

**Choice:** Nothing is started. An alert says that a workout is open and offers "Go to the open workout" (which brings it in front) or Cancel.

**Why:** Only one workout can be open (`StoreError.openWorkoutExists`); discarding the open one from here would lose data silently.

### Every set of the workout is listed, with its state

**Question:** Does the detail list sets that were not marked done?

**Choice:** Yes, every stored set, in order; a set that is not done says "not done". RIR is its own column and reads "–" when blank. Supersets are not marked in the detail.

**Why:** DESIGN 4.3: "exercises with all sets". A finished workout normally holds done sets only (the finish step drops the others), so the label appears only after an edit. Superset grouping is a logging aid; it was left out to keep the first version simple.

### The calendar's months are pages, from the first entry to the current month

**Question:** How far can the calendar be turned, and how does a swipe turn it?

**Choice:** The months are pages of a horizontal paging scroll view that follows the finger. The first page is the month of the oldest entry, the last one the current month (later only when an entry is dated after today). At either end the arrow is disabled. The title, the selected day and the rows under the grid change when the pages have come to rest.

**Why:** DESIGN 4.3 asks for "swipe/arrow between months". The system's paging gives the native feel, mirrors itself in Hebrew and works with VoiceOver's three-finger swipe. Months before the first workout and after today can never hold history, so they are not offered.
