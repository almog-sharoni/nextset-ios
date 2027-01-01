# Decisions: reminders

### The choices stay on this iPhone
**Question:** Are the reminder switches, times and weekdays part of the backup?
**Choice:** No. They are kept in the settings' `UserDefaults` under `reminders.*` and are not in `snapshot()`.
**Why:** A notification permission belongs to the device, and a restore must not start notifying on its own.

### A passed day is not chased
**Question:** What happens to a planned day that is skipped?
**Choice:** Nothing is moved, repeated or mentioned. The next reminder is that of the next planned day. A plan day
already finished in the week of a date (done ahead of time) gets no reminder on that date.
**Why:** The app has no "skip" action, and "you missed" wording is excluded.

### Fourteen days ahead, at most 28 requests
**Question:** iOS keeps 64 pending notifications per app.
**Choice:** One request per kind and day for today and the next 13 days. Only identifiers that start with
`reminder.` are touched, so the rest timer's request is safe. After 14 days without opening the app the reminders
stop.
**Why:** A repeating trigger cannot leave out one day.

### A reminder follows the wall clock
**Question:** What does 17:30 mean after travelling?
**Choice:** The calendar trigger carries no time zone: 17:30 wherever the phone is. Which days are left is worked
out again when the app sees the new zone.
**Why:** The person means a time of their day.

### The first time of the training reminder
**Question:** Which time is offered?
**Choice:** One hour before the middle start time of the last 8 finished workouts, rounded to 15 minutes; with
fewer than 4 workouts 17:00. It is set once, at the first switch, and does not follow later habits.
**Why:** A time that moves by itself would surprise.

### A notification delegate for taps only
**Question:** D-300 says the app sets no `UNUserNotificationCenterDelegate`.
**Choice:** There is one now, `ReminderTapHandler`, with `didReceive` only and no `willPresent`, so nothing is
shown while the app is in front, for the rest timer and for reminders. This changes D-300.
**Why:** Without a delegate a tap cannot open the weigh-in.

### Where a tap leads
**Question:** The weigh-in lives on Today and on the Body weight screen.
**Choice:** Today with the weigh-in sheet (`nextset://today/weigh-in`). An open workout is minimised first.
**Why:** It is the shortest way back.

### Permission and the refused state
**Question:** What does the page show when iOS says no?
**Choice:** iOS asks at the first switch that is turned on, unless it already answered. The switch stays on; one row
under the first switch that is on says "Notifications are off" and leads to the app's page in iPhone Settings.
Nothing is pending meanwhile.
**Why:** The person's wish is kept, and it works as soon as they allow it.

### No plan with fixed days
**Question:** Can the training switch be turned on then?
**Choice:** It is disabled when off; when already on it can still be turned off. A workout day without exercises
does not count.
**Why:** It could never fire, and a switch that cannot be turned off would be a trap.

### No smart-scale note yet
**Question:** The design shows "Your scale already fills this in." after a weigh-in from Apple Health.
**Choice:** Not built; it comes with the Apple Health feature.
**Why:** The app cannot know it yet.
