# Decisions: timecalc (LiftCore Schedule, Trend, Nutrition, RestTimer)

All four modules are pure: every function takes `now: Date` and `calendar: Calendar`, and none reads the
clock, `Calendar.current` or `TimeZone.current`.

## Days and weeks

### A day key is always a Gregorian date
**Question:** `dayKey` is "yyyy-MM-dd". What if the device calendar is Hebrew, Buddhist or Japanese?
**Choice:** `DayKey` reads only the *time zone* of the calendar it is given and always produces a Gregorian
date. Valid keys are 0001-01-01 … 9999-12-31. Parsing is strict: exactly `dddd-dd-dd` in ASCII digits and a
date that exists.
**Why:** Keys are stored in backups and compared between devices; they must not change with a device
setting. The seven-day week and the start of a day are the same in every calendar Foundation offers.

### Day arithmetic never uses seconds
**Question:** How do "the next day", "seven days back" and "days until" stay right when a day has 23 or 25
hours?
**Choice:** The day of an instant is decided once (from the time zone). After that all arithmetic is done on
the civil date (a day number), never by adding 86 400 seconds. The start of a day as a `Date` is found by
asking the calendar for the start of the day that contains local noon.
**Why:** SPEC requires clock changes to be handled. Local noon exists on every day in every time zone, so
the lookup cannot land in a skipped hour.

### The first weekday is a parameter, not the calendar's value
**Question:** Where does "the week starts on Sunday" come from?
**Choice:** Every function takes `firstWeekday` (1 = Sunday … 7 = Saturday, default 1). `calendar.firstWeekday`
is never read. A value outside 1…7 is read as Sunday.
**Why:** ARCHITECTURE 3.2 asks for a "configurable first weekday (default Sunday)" and lists it among the
shared settings. Reading it from the calendar would silently change weeks when the device region changes.

## Schedule

### A workout belongs to the day it started on
**Question:** Which day does a workout count for when it runs past midnight, or past the end of the week?
**Choice:** The local day of `startedAt`, always. `endedAt` is not used by the schedule.
**Why:** The task brief says so; it is also the simplest rule that never moves a workout after the fact.

### What "done this week" means
**Question:** When is a plan day done?
**Choice:** When a *finished* workout with that `planDayID` belongs to a day of the current week, on whatever
weekday. Workouts without a `planDayID`, or from another plan, never mark a plan day.
**Why:** "Any plan day can be started on any day": doing Thursday's workout on Tuesday must count.

### What "due today" means
**Question:** When is a workout due today?
**Choice:** When its plan day's weekday is today's weekday and it is not done this week. A workout in progress
stays due. Today is one of three kinds: `workoutDue`, `workoutDone` (everything planned for today is already
finished this week) or `restDay` (nothing planned for today; also no plan, an empty plan, or a plan with only
"any day" workouts).
**Why:** A workout done ahead of time should not be asked for again on its own day.

### In progress wins over done
**Question:** A plan day was finished this week and then started again. Which state does the week show?
**Choice:** `inProgress`, with the open workout's id; `isDoneThisWeek` and `doneWorkoutIDs` still report the
finished ones. An open workout counts as in progress whenever it was started (even last week). With several
open workouts from one plan day the newest is used.
**Why:** The open workout is what needs attention. An open workout is not tied to a week because it is not
finished yet; hiding it after the week turns would lose track of it.

### Plan days without a weekday are "any day" workouts
**Question:** `PlanDayRecord.weekday` may be nil. What about a stored value outside 1…7?
**Choice:** Both are "any day" workouts: listed in the week status, never due on a particular day, never
"missed". Several plan days on one weekday are all due, in plan order (a workout in progress first).
**Why:** The plan is editable, so these shapes will exist. Nothing crashes and nothing is invented.

### The next workout
**Question:** What does a rest day show as "next"?
**Choice:** The plan day with the earliest planned day among the next seven days (tomorrow … today's weekday
next week). An occurrence is skipped when the plan day is already finished in the week of that occurrence.
Plan order breaks ties. Only when no such occurrence exists (normally: the plan has no plan day with a
weekday) is the next workout the first "any day" plan day not finished this week, without a date. Missed
workouts are not "next"; they carry `isMissed` in the week status and can still be started.
**Why:** "Next" should be something that is still ahead. Offering a missed workout as "next" would hide the
one that is planned for tomorrow.

### Blocks and lighter weeks
**Question:** How are block weeks counted from `blockStartDate`, `blockLengthWeeks` and `deloadEveryWeeks`?
**Choice:** Weeks are calendar weeks (they change on the first weekday). Week 1 is the calendar week that
contains the start date, also when it starts mid-week; before that week there is no block (`nil`). With a
block length, blocks repeat back to back; without one (or with a value below 1) there is one open-ended
block. Every N-th week of a block is a lighter week and the count starts again with each block. N below 2 is
read as "none". When N is larger than the block length no lighter week ever comes (`weeksUntilDeload` nil).
Stored values are not range-checked, so the calculation is written so that no block length or interval, up
to `Int.max`, can overflow.
**Why:** The usual 4-week block with week 4 lighter is `blockLengthWeeks = 4, deloadEveryWeeks = 4`. Counting
calendar weeks keeps the number stable across clock changes. "Every week is lighter" is not a plan.

## Trend

### Seven-day average
**Question:** What exactly is the 7-day rolling average?
**Choice:** For day D: the mean of the *day values* of the calendar days D-6 … D that have a weigh-in. A day
value is the mean of that day's weigh-ins. Days without a weigh-in are left out; nothing is carried forward
or interpolated. No weigh-in in the window gives nil. A weigh-in that is not a positive finite number (0,
negative, NaN) is not a body weight and is left out everywhere; the same holds for waist values.
**Why:** "Never invent data". Averaging a day first stops a day with three weigh-ins from counting three
times.

### Weekly rate
**Question:** How is the weekly rate computed "only from averages"?
**Choice:** (Average of the 7 days ending today minus the average of the 7 days before) divided by the days
between the two averages, times 7, in kg per week. The days between them are the distance between the mean
weigh-in day of each window: exactly 7 when both weeks are weighed evenly, fewer when the weigh-ins sit close
to the border between the windows, more when they sit at the far ends. It needs at least 2 days with a
weigh-in in *each* window (`Trend.minimumDaysPerWindow`); otherwise nil. (Changed after review: it was the
plain difference. For a steady loss of 0.7 kg/week the review measured -0.45 with weigh-ins on days -8 … 0,
the second week of use, and -1.2 with weigh-ins on days -13, -12, -1 and 0, so a week that was exactly on
track was judged too slow or too fast.)
**Why:** With one day per window the "averages" would be two raw weigh-ins, which SPEC forbids. Two is the
smallest number that makes it an average. An average of weigh-ins is the weight at their mean day, so the
change between two averages has to be divided by the time between those days to be a rate; a regression
would be more exact still but harder to explain.

### Current numbers are read at today
**Question:** Is "current" the last day with data or today?
**Choice:** Today. With no weigh-in in the last 7 days there is no current average, no rate and no judgement
(`noRecentWeighIns`). Weigh-ins dated after today are ignored for the current numbers but appear in the chart
series.
**Why:** A week-old average shown as "current" would mislead.

### Needed rate and goal range
**Question:** What is the needed rate towards a range?
**Choice:** (nearest edge of the range - current average) / (calendar days to the goal date / 7). Zero inside
the range (edges included). Nil without a usable current average, a target weight, or a goal date after
today. The current average is usable for this, and for `kgToGoal`, only with at least 2 days with a weigh-in
in the last 7 days (changed after review: no goal number is derived from a single weigh-in). A
goal with only one of `targetMinKg` / `targetMaxKg` is a range of that single weight; bounds the wrong way
round are swapped; values that are not finite are ignored.
**Why:** The nearest edge is the least the user has to do to be "in range".

### Judgement
**Question:** How is `TrendJudgement` decided?
**Choice:** In this order: fewer than 2 days with a weigh-in in the last 7 → insufficientData; no target
weight → insufficientData; average in range → inRange; no goal date, or it is today or earlier →
insufficientData; no rate → insufficientData; otherwise compare the rate towards the goal with the needed
rate: onTrack within max(0.1 kg/week, 25 % of the needed rate), fasterThanNeeded above, slowerThanNeeded
below. Standing still or moving away from the goal is slowerThanNeeded, whatever the needed rate: the
direction is checked before the band (changed after review: with a needed rate below 0.1 kg/week the band
reached past 0 and called a gain "on track" for a goal that needs a loss).
**Why:** A single weigh-in is never judged, not even as "in range". The band stops the label from flipping on
noise; the 0.1 kg floor matters when the needed rate is tiny.

### Reason for insufficient data
**Question:** The brief lists five judgement cases; the screen needs to say *why* data is insufficient.
**Choice:** `TrendJudgement` keeps exactly the five cases. A separate `TrendInsufficiency` (noRecentWeighIns,
tooFewWeighIns, noGoal, noTargetDate, targetDatePassed) is set when the judgement is insufficientData.
**Why:** Keeps the contract's enum as specified and still lets the UI give a useful hint.

### Approximate values
**Question:** Are approximate weigh-ins used?
**Choice:** Yes, like any other value. Every day value, window and summary reports how many of the weigh-ins
it used were approximate.
**Why:** ARCHITECTURE 3.2: "Approximate values are included in averages but flagged."

### Waist
**Question:** What are "latest", "change" and "due" for the waist?
**Choice:** Latest = the measurement with the latest date. Change = latest minus the most recent measurement
taken on an *earlier calendar day* (`changeSinceFirstCm` uses the oldest such one). Due = no measurement, or
the latest is at least 7 calendar days old (measured on a Sunday → due the next Sunday). A measurement dated
after today is not due.
**Why:** Measuring twice on one day is a correction, not a change. Calendar days keep "weekly" on the same
weekday whatever the hour.

## Nutrition

### Missing is not zero
**Question:** Items may lack protein or calories, days may lack steps or a record.
**Choice:** A day total is the sum of the known values and nil when none is known. The summary counts the
items that lack a value (so the total can be shown as a lower bound). Averages are taken over the days that
have a total and report that day count; other days are left out. A logged 0 is a value. Values that are not
finite, or negative (protein, calories or steps), are missing.
**Why:** "Unknown numeric values are nil." Counting an unlogged day as zero would drag every average down.

### Targets and remaining
**Question:** What is "remaining" with nothing logged, or without a target?
**Choice:** A target that is not a positive finite number is "not set": remaining, excess, fraction and
isMet are nil. With a target and nothing logged, remaining is the whole target, fraction 0 and isMet false;
`hasData` tells the two apart. Remaining and excess are never negative.
**Why:** The whole target really is left when nothing is logged; the total itself stays nil.

### Several records for one day
**Question:** CloudKit cannot enforce uniqueness, so two records may share a `dayKey`.
**Choice:** They are read as one day: items are put together, an item id counts once (newest `updatedAt`
wins; copies with the same `updatedAt` are told apart by their content, never by which record is read
first) and steps are the highest known value. The items are summed in a fixed order (`loggedAt`, then id),
so the total is the same number for every order of the input. Records whose `dayKey` is not a valid day are
ignored by the averages.
**Why:** Steps are a running total; adding two copies would double it. Summing a duplicated item twice would
invent protein.

## Rest timer

### State and time
**Question:** What does the timer store and how does it react to clock oddities?
**Choice:** `startDate` and `endDate` (absolute instants) plus the exercise name and optional ids. Remaining
time is `endDate - now`, never negative and never more than the duration (a clock set back cannot lengthen
the rest). A duration that is zero, negative or not finite gives a timer that is already finished. Decoding
needs only `endDate`.
**Why:** SPEC: store the end time, not a running count. `Date` is an instant, so a clock change in Israel
does not alter a running timer.

### Extend and skip
**Question:** What do +30 and Skip do in the edge cases?
**Choice:** While running, extend moves `endDate` (a negative value shortens it, not past now). After the
timer has ended, a positive extend starts a fresh rest of that length from now for the same exercise. Skip
sets `endDate` to now and `wasSkipped` to true; skipping a finished timer changes nothing. An extend that
leaves the timer running clears `wasSkipped`, also when the clock was set back after the skip.
**Why:** Pressing +30 a few seconds after the alert should give 30 seconds, not a timer that is already
over. `wasSkipped` lets the app leave out the "rest finished" alert.

### Supersets share one rest
**Question:** When does the rest start in a superset, and for how long?
**Choice:** Members of a `supersetGroup` are ordered by `order`. Round r is the r-th non-warm-up set of each
member. Completing a set starts the rest only when its exercise is the last member that has a set in that
round; earlier members get "continue with the next exercise". The rest is the longest rest time of the
group's members. Warm-up sets follow the plain rule (rest after each, with the exercise's own rest time). A
group with one member is a plain exercise. A rest time of zero or less starts no timer. The rule looks only
at the completed set, not at whether the other sets of the round are done.
**Why:** One rest per round is the meaning of a superset; the longest rest is the safe choice when members
differ. Looking only at the completed set means doing the exercises out of order can never leave the lifter
without a timer.
