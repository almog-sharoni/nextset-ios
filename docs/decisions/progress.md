# Decisions of the Progress feature

Decisions taken while building Progress and Records (docs/DESIGN.md 4.4). The integrator moves them
into `docs/DECISIONS.md` and numbers them.

### Progress list: which exercises, in which order

**Question**: Which exercises does the Progress list show, and in which order?
**Choice**: Every exercise of the library (archived ones too) that has at least one finished session
with a done set that is not a warm-up, the one trained last first. An exercise whose library entry no
longer exists is left out.
**Why**: "Exercises that have history" (DESIGN 4.4). Most recent first puts what the user is training
now at the top. An exercise without a library entry has no name to show, and a name is never made up.

### Progress list: the trend

**Question**: What does the small trend indicator compare?
**Choice**: The last two sessions that are not part of a lighter week and that have a weight or an
estimate, compared with LiftCore's `WeeklyReview.isImprovement` (estimated 1RM when both have one, else
top weight and reps; for assistance less is better). Three states: "Improved", "No change", "Down",
each an arrow and the word; only the arrow of an improvement is tinted. With fewer than two such
sessions no trend is shown.
**Why**: The same rule the weekly review uses, so that two screens never disagree. A planned lighter
week is not a decline. State is never shown by colour alone.

### Progress list: recent records

**Question**: What is a "recent" record, and how many are shown?
**Choice**: Records of workouts of the last 30 days, newest first, one row per workout and exercise
(the heaviest weight before the estimated 1RM before the reps; "+N more" for the rest), at most 3
rows. With none, one quiet line says so. The section steps aside while a search text is entered.
**Why**: The list is for finding an exercise; the records are an overview and must not push the
exercises off the first screen. A first-ever session is not a record (D-050), so a new user does not
get a wall of trophies.

### Exercise chart: what a point is and what is left out

**Question**: What does the chart draw for a session that has no value for the chosen metric?
**Choice**: Nothing. A session without a value (no weight logged, or for the estimate only sets of
more than 15 reps) has no point, the line is broken there, and a line under the chart says how many
sessions of the range are not drawn.
**Why**: Unknown values are blank, never 0, and a line across the gap would draw data that does not
exist.

### Exercise chart: lighter weeks

**Question**: How are sessions of a planned lighter (deload) week shown?
**Choice**: As a ring instead of a filled point, with a legend line under the chart; they stay on the
line. "Best in range" and "Change in range" leave them out.
**Why**: The sessions happened and belong in the history, but a planned drop is neither a best nor a
change of form. Shape, not colour, carries the difference.

### Exercise chart: value axis and ranges

**Question**: Where does the value axis start, and which range does the chart open with?
**Choice**: The axis surrounds the data with round ticks (steps of 1, 2, 2.5, 5 or 10 times a power
of ten) and does not start at zero; it never goes below zero. The chart opens with the shortest of
3 months, 6 months and 1 year that holds at least two sessions, otherwise with everything. The time
axis spans the sessions that are shown, not the whole range.
**Why**: A weight chart from zero flattens every change. A range with a single point is not a chart.
An axis over the whole range would squeeze six weeks of data into a corner of a one-year chart.

### Exercise chart: selection

**Question**: How is a session selected on the chart inside a scrolling screen?
**Choice**: A tap selects the nearest session; holding a finger for a moment and dragging moves the
selection. The selection stays (its values replace those of the last session above the chart) until
the clear button is tapped or the range changes. A plain swipe over the chart scrolls the screen.
**Why**: The chart sits in the middle of a scrolling screen; a drag that selected at once would trap
the scroll. A selection that stays can be read without keeping a finger on the screen.

### Exercise chart: time runs left to right in Hebrew

**Question**: Is the chart mirrored in a right-to-left layout?
**Choice**: No. Time runs from left to right in both languages, the value axis is on the right; the
labels are localized.
**Why**: DESIGN 5 ("charts stay LTR in time"); numbers and time series read left to right in Hebrew.

### Estimated 1RM: one decimal in Progress

**Question**: How many decimals does an estimated 1RM show in the chart and the records card?
**Choice**: One at most ("56.3 kg"); a volume shows none and groups thousands ("12,500 kg").
**Why**: An estimate is not precise to 10 g; two decimals on an axis and in a header are noise.

### Assistance exercises

**Question**: What do the chart and the records show for an assistance exercise?
**Choice**: One metric, named "Assistance" (LiftCore gives no estimate and no volume for assistance,
so those chips are not offered). "Best in range" is the lowest value, the record is "Least
assistance", and a line under the exercise's properties says that less assistance is better.
**Why**: SPEC and DESIGN 4.4. A metric without values is hidden rather than shown empty.

### Records card: the rep table

**Question**: In which order are the weights of "Most reps at a weight" listed, and how many?
**Choice**: The weight whose record is the most recent first; three weights until "Show all N
weights" is tapped.
**Why**: The weights the user is lifting now are the ones worth seeing; a year of training has
dozens of weights.

### Set history

**Question**: How much of the history does the exercise screen list?
**Choice**: Every session, newest first, in a lazily built list; a tap opens the workout.
**Why**: "Full set history grouped by session" (DESIGN 4.4). Lazy building keeps a long history cheap.

### Chart samples screen

**Question**: How are charts with a year of data, lighter weeks, assistance, gaps and very large
numbers checked in screenshots when the seeded history has none of them?
**Choice**: A test-only screen (`ProgressSamplesView`, reached from the Progress tab only in a
UI-test launch with `-uiTestingGallery`) shows the real exercise screen for made-up histories
(`ProgressSamples`). It reads and writes no store; its own texts are English and not in the catalog.
**Why**: The fixtures of LiftData are shared and stay as they are; the screen under test is the real
one, fed with other data.

### Exercise chart: date labels

**Question**: Which dates does the time axis name, and how, when the range is three months or
several years and the text is large?
**Choice**: The chart sets its own ticks (`ProgressDateAxis`): whole days, weeks, months (every
1, 2, 3 or 6, counted from January) or years, the finest step whose label has room at the current
text size, and no tick so near the end of the axis that its label would not fit. The label is
"8 Mar" for days and weeks, "Mar" for months in a span under about ten months, "Mar 2026" for
months in a longer span, "2026" for years. The value axis has numbers without a unit; the unit is in
the values above the chart.
**Why**: The automatic ticks of Swift Charts cut the last label off ("M…") and at large text sizes
several; "Jun 25" read as the 25th of June. Fewer labels that can be read are better than more
that cannot.

### Exercise chart: hold and drag is a UIKit gesture

**Question**: How does the chart tell a hold-and-drag (inspect sessions) from a swipe (scroll)?
**Choice**: A `UILongPressGestureRecognizer` (0.2 s) through `UIGestureRecognizerRepresentable`; a
tap selects as before.
**Why**: With a SwiftUI long press followed by a drag on the chart, a swipe that started on the
chart did not scroll the screen (seen in a UI test). The UIKit recognizer fails when the finger moves
before the hold is over, and the scroll view takes the swipe.

### Hebrew lines that start with "1RM"

**Question**: A Hebrew line such as "1RM משוער הכי גבוה · 62.5 ק״ג" starts with Latin text, and a
line of text takes its direction from its first letter. How is it kept right to left?
**Choice**: In a right-to-left language, the metric names, the record titles and the record lines of
Progress start with a right-to-left mark (U+200F). The spoken labels do not have it.
**Why**: Without it the line was laid out left to right: the parts were in the wrong order.

### Exercise detail: the name once
**Question** The navigation bar and the heading both showed the exercise name.
**Choice** The bar has no title; the heading of the content stays.
**Why** A long name wraps in the heading and would be cut off in the bar.
