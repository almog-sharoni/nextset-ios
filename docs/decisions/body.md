# Decisions: body (body weight, waist, goal)

### A waist is logged and shown in cm in both weight units
**Question:** The weight unit can be kg or lb; is a waist then shown in inches when the unit is lb?
**Choice:** A waist is always typed, stored and shown in cm. The weight unit changes weights only.
**Why:** The record holds cm and the app has one unit setting, for weights. A second unit setting for one weekly number is not worth a setting; guessing inches from "lb" would be wrong for many users.

### Weekly rates are shown with two decimals
**Question:** How precise are "current rate" and "needed rate" in the header?
**Choice:** Two decimals at most (`−0.25 kg`), with a real minus sign and a plus for a gain; the 7-day average has one decimal, a weigh-in is shown as logged (up to 0.01 kg, 0.1 lb).
**Why:** The two rates are often a few hundredths of a kg apart; with one decimal "−0.3" and "−0.3" would stand next to "Slower than needed".

### The judgement line is the LiftCore judgement, and nothing else changes its words
**Question:** Does the screen add its own reading of the trend (for example of today's weigh-in)?
**Choice:** No. The one line with its icon is `TrendPresenter.line(for:)` of `Trend.weightSummary`; the header shows no single weigh-in at all. When the trend cannot be judged, the line says so and full sentences below it say what is missing (how many days have a weigh-in, that the goal or its date is missing, that the date has passed).
**Why:** SPEC: judge on averages only; a single weigh-in must never change the wording.

### The log sheet starts with an empty field
**Question:** Does "Log weight" start with the last weigh-in filled in?
**Choice:** The field is empty and **Save** is disabled until a number is typed. The last weigh-in is the grey placeholder, is named under the field ("Last time: …") and is where − and + start from.
**Why:** A prefilled value can be saved by mistake and would be a weigh-in that was never measured. Starting − and + from the last value keeps the "one tap up or down" speed.

### − and + change a weight by 0.1 in the unit on screen, a waist by 0.5 cm
**Question:** What is one step?
**Choice:** 0.1 kg or 0.1 lb for a weight; 0.5 cm for a waist.
**Why:** Bathroom scales show 0.1; a tape measure is not read finer than half a centimetre.

### A measurement can be dated now or in the past, not in the future
**Question:** Which dates does the log sheet allow?
**Choice:** Any date and time up to now; the default is now. Several weigh-ins on one day are allowed; LiftCore uses their mean for that day.
**Why:** A weigh-in in the future is not a measurement. Forgotten weigh-ins must be loggable later.

### Editing keeps the stored value while the number is not touched
**Question:** A weight stored as 82.45 kg is shown as "181.8" in lb. What is stored when the user opens it, changes only the note and saves?
**Choice:** The stored kg stay exactly as they were unless the text of the field was changed. The same holds for the weights of the goal.
**Why:** Showing a value in another unit and saving it again must not move it.

### Delete is offered in three places and always goes through Undo
**Question:** Where can a measurement be deleted?
**Choice:** In its edit sheet (**Delete**), in the context menu of its row, and by a swipe in the full list; VoiceOver has a "Delete" action on the row. Each one deletes at once and shows the undo toast.
**Why:** The product rule: no confirmation dialogs, every delete can be undone.

### The root shows the latest five weigh-ins and three waist values
**Question:** How long is the list on the Body tab?
**Choice:** Five weigh-ins and three waist values, each with "See all" (with the count) to the full list, newest first and grouped by month.
**Why:** The chart is the history; the list is for the latest entries and for corrections.

### Time runs left to right in the weight chart in every language; the weight axis is on the right
**Question:** Is the chart mirrored in Hebrew?
**Choice:** No. The chart is laid out left to right in English and in Hebrew: older on the left, today on the right, the weight axis at the right edge, next to the newest values. The legend and the texts around it follow the language.
**Why:** Numbers and time series are read left to right in Hebrew too (the app's rule for numbers); a mirrored time axis is read wrong by most people.

### One point per day; hollow when one of the day's weigh-ins is approximate
**Question:** What is drawn for a day with two weigh-ins, one of them approximate?
**Choice:** One point at the day's mean (`Trend.dailyWeights`), hollow when at least one of the day's weigh-ins is approximate. The legend names the hollow point only while one is in view. Days without a weigh-in have no point, and the average line breaks where LiftCore has no average.
**Why:** The chart shows what the trend is computed from, and never a point that was not measured.

### The chart starts at three months and never shows less than two weeks
**Question:** Which period is shown first, and what happens with very little data?
**Choice:** The picker has 1M, 3M, 6M and All and starts at 3M. The period starts at the first weigh-in when that is later. The time axis spans at least 14 days and the weight axis at least 2 kg (or 2 lb), fitted to the points, the average and the goal range.
**Why:** A single weigh-in on an axis of one day and 0.2 kg looks like a dramatic change.

### The goal date is drawn only when it is within reach of the chosen period
**Question:** The goal date is usually in the future. Does the time axis always run on to it?
**Choice:** The axis runs on to the goal date when the date is ahead by no more than the period looks back (30, 91 or 182 days; always for All). Otherwise the chart ends today and the rule is not drawn; the date is still in the Goal section. A date that has passed is drawn while it is inside the period.
**Why:** A goal ten weeks ahead on the 1M chart would squeeze the month of weigh-ins into the left third.

### A day is selected by a tap, or by holding and moving
**Question:** How does the selection in the chart work inside a scrolling screen?
**Choice:** A tap selects the nearest day with a weigh-in; holding and then moving follows the finger. The day, its value and its 7-day average are shown under the chart and stay until the selection is cleared or the period changes. A swipe that starts on the chart scrolls the screen.
**Why:** A chart that captures every drag makes the screen hard to scroll; a value under the chart is not covered by the finger and fits the largest text sizes.

### Target range: two fields; one target weight is the same number twice
**Question:** How is a single target weight entered, and what is validated?
**Choice:** "Lowest weight" and "Highest weight"; the same number in both is one target weight. A field may stay empty (LiftCore then uses the other end alone). **Save** is refused, with a sentence in the sheet, when a field holds something that is not a number above zero or when the lowest weight is above the highest.
**Why:** SPEC asks for a range with validation; LiftCore already defines what one missing end means.

### Target date and start date are optional, behind a switch; a new target date starts twelve weeks ahead
**Question:** How is "no date" entered with a date picker?
**Choice:** Each date has a switch. Off means no date. Turning the target date on starts at today + 84 days, the start date at today. A target date that is today or earlier gets a warning line in the editor and the header then asks for a new date.
**Why:** A date picker cannot be empty; twelve weeks is a usual length of a cut or a gaining phase and is only a starting point.

### The daily targets of Release 2 are not in the goal editor
**Question:** `GoalRecord` has daily protein, calories, steps and weekly cardio minutes. Does the editor show them?
**Choice:** No. The editor of Release 1 shows the weight goal only; the four fields keep whatever is stored (a restored backup keeps its values).
**Why:** Nothing in Release 1 reads them: four inputs without any effect would be a promise the app does not keep. They belong with the nutrition and steps features of Release 2.

### The header is replaced by an empty state while no weigh-in is stored
**Question:** What does the Body tab show before the first weigh-in?
**Choice:** An empty state that says what the tab will show and that the trend is judged on 7-day averages, with **Log weight**. The waist and the goal are available below it from the start.
**Why:** A header of dashes says less than one sentence; the goal can be set before the first weigh-in.

### The numbers of LiftCore are published to UI tests through `body.probe`
**Question:** A UI test cannot import LiftCore. How does it check the header "through LiftCore, no magic numbers"?
**Choice:** In a UI-test launch only, the Body tab has an invisible element `body.probe` whose label lists what `Trend.weightSummary` and `Trend.waistSummary` return for the stored data. It calls `Trend` itself and does not go through the screen's own snapshot. The tests format these values with the rules of the screen and compare.
**Why:** The expected values then come from LiftCore for whatever the fixtures hold, and the test fails when the screen shows something else.
