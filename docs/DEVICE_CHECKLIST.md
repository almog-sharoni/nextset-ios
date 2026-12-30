# Device checklist

What CI and the simulator cannot verify. Each section lists what to check on a real iPhone, how, and what
must happen. One section per feature; its owner keeps it up to date.

## Rest timer

CI verifies the timer's logic (unit tests with a fake clock, a fake notification centre and a fake Live
Activity) and the bar in the app (UI tests in the simulator). CI does **not** verify anything below: sound
and vibration, the Lock Screen, the Dynamic Island, and the buttons of the Live Activity while the app is
suspended. Check them on the phone after each change to the timer.

Before you start: iPhone with iOS 26, the app installed (`docs/INSTALL.md`), ring/silent switch on **ring**,
volume at half, no Focus active. In the app: More → Settings → "Timer sound" on, "Haptics" on. Start a workout with one
exercise whose rest is 30 seconds or more (shorten the rest in the exercise's settings to save time).

| # | Do this | Expect |
|---|---|---|
| 1 | Fresh install. Open the app, look around, do not mark a set. | No permission prompt appears. |
| 2 | Mark the first set done. | The system asks "NextSet Would Like to Send You Notifications". The rest timer bar already counts down behind the prompt. Tap **Allow**. |
| 3 | Stay in the app until the rest ends. | One short vibration and a two-note chime at 0:00. The bar says "Rest over" for about 8 seconds, then goes away. **No** notification banner appears. |
| 4 | Flip the ring/silent switch to silent, mark a set, wait in the app. | Vibration only, no chime. Flip back to ring. |
| 5 | Settings in the app: "Timer sound" off. Mark a set, wait in the app. | Vibration only. Then "Haptics" off as well: neither. Switch both back on. |
| 6 | Mark a set, lock the phone at once, put it on the table. | Lock Screen shows the Live Activity: "Rest", the exercise name, a countdown that runs every second, a progress line, buttons "+0:30" and "Skip". At 0:00: the notification "Rest over" with the exercise name arrives with the default notification sound and vibration, the Live Activity says "Rest over" with a "Done" button. |
| 7 | As 6, but on the Lock Screen tap **+0:30** once in the middle of the rest (Face ID may ask once). | The countdown jumps up by 30 seconds. The notification arrives at the **new** end, not at the old one, and only once. |
| 8 | As 6, but tap **Skip**. | The Live Activity disappears. No notification arrives later. Open the app: no timer bar. |
| 9 | Mark a set, go to the Home Screen (iPhone with Dynamic Island). | Compact island: a timer icon on the left, the countdown on the right, both readable, countdown not cut off. Long-press the island: expanded view with "Rest", the exercise name, large countdown, progress line, "+0:30" and "Skip" — nothing clipped, buttons easy to hit. Tap +0:30 and Skip there: same results as 7 and 8. |
| 10 | Mark a set, go to the Home Screen, start a second Live Activity from another app (a Clock timer). | NextSet's minimal view (a small ring that empties, or a bell when over) is shown in the island. |
| 11 | Mark a set, go to the Home Screen and wait for the end. | Notification banner "Rest over" with sound. The island / Lock Screen activity says "Rest over". Tap the banner: the app opens, the bar says "Rest over" for a few seconds, the activity and the notification are gone. |
| 12 | Mark a set, swipe the app away in the app switcher (force quit), wait for the end. | The notification still arrives with sound. The Live Activity says "Rest over" and "Done"; "Done" removes it. If nobody taps: note how long it stays (the system removes it after its own limit, expected: no longer than 4 hours on the Lock Screen). |
| 13 | Mark a set, force quit, open the app again before the end. | The bar is there and shows the right time left. |
| 14 | Mark a set; in the bar tap "+30 s" twice and lock the phone. | The Lock Screen countdown shows the extended time; one notification at the extended end. |
| 15 | During a rest: finish the workout (and, another time, discard it). | Bar, Live Activity and pending notification are all gone; nothing rings later. |
| 16 | iOS Settings → NextSet → Notifications: off. Back in the app: More → Settings. | The row "Notifications are off" and the button "Open Settings" are shown; the button opens the app's notification settings. A rest still counts down in the app and on the Lock Screen, without notification. Switch notifications back on: the row disappears. |
| 17 | iOS Settings → NextSet → Live Activities: off. More → Settings. | The row "Live Activities are off". A rest shows no Lock Screen activity; the notification still arrives. Switch back on. |
| 18 | iPhone language Hebrew (or the app's language in iOS Settings). Repeat 6 and 9. | Texts in Hebrew ("מנוחה", "דילוג", "המנוחה הסתיימה", "סיום"), layout mirrored (title on the right), the countdown and "+0:30" read left to right and are not reversed. Notification: "המנוחה הסתיימה". |
| 19 | iOS Settings → Accessibility → Display & Text Size → Larger Text at the maximum. Repeat 6. | The Lock Screen activity is larger but nothing is cut off (it stops growing at the first accessibility size). In the app the bar shows the full time and both buttons. |
| 20 | VoiceOver on. Mark a set, stay in the app. | Focus on the time reads "Rest, 1 minute 25 seconds" (the current value). Swipe up / down on it adds / removes 30 seconds. At the end VoiceOver says "Rest over". The message stays about 20 seconds. |
| 21 | Dark appearance and light appearance: look at 6 and 9 in both. | Text and buttons readable in both; on the always-on display (dimmed Lock Screen) the countdown is readable. |
| 22 | Play music (Music or Spotify), mark a set, stay in the app until the end. | The chime plays over the music; the music does not stop or pause. |
| 23 | Apple Watch paired (if you have one): repeat 6 with the phone locked. | The notification is mirrored to the watch with a tap on the wrist. |

If something differs, note the row number, the iPhone model and the iOS version.
