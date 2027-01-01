# Device checklist

What CI and the simulator cannot verify. Each section lists what to check on a real iPhone, how, and what
must happen. One section per feature; its owner keeps it up to date.

## Rest timer

CI verifies the timer's logic (unit tests with a fake clock, a fake notification centre and a fake Live
Activity) and the clock on the block (UI tests in the simulator). CI does **not** verify anything below: sound
and vibration, the Lock Screen, the Dynamic Island, and the buttons of the Live Activity while the app is
suspended. Check them on the phone after each change to the timer.

Before you start: iPhone with iOS 26, the app installed (`docs/INSTALL.md`), ring/silent switch on **ring**,
volume at half, no Focus active. In the app: Today ▸ gear: "Sound" at "Chime" and "Vibration" on. Start a workout with one
exercise whose rest is 30 seconds or more (shorten it: tap the clock during a rest).

| # | Do this | Expect |
|---|---|---|
| 1 | Fresh install. Open the app, look around, do not log a set. | No permission prompt appears. |
| 2 | Tap the block: the first set is saved. | The system asks "NextSet Would Like to Send You Notifications". The rest already counts down behind the prompt. Tap **Allow**. |
| 3 | Stay in the app until the rest ends. | One short vibration and the chosen sound at 0:00. The block pushes up and shows the next set. **No** notification banner appears. |
| 4 | Flip the ring/silent switch to silent, log a set, wait in the app. | No headphones: vibration only, no sound. Flip back to ring. |
| 5 | Settings in the app: "Sound" ▸ "No sound". Log a set, wait in the app. | Vibration only. Then "Vibration" off as well: neither. Then log a set and lock the phone: the "Rest over" notification is silent but vibrates. Choose a sound again and switch "Vibration" on. |
| 6 | Log a set, lock the phone at once, put it on the table. | Lock Screen shows the Live Activity: the picture of the exercise, "Next: set 2" with the name, weight and reps, a large countdown that runs every second, buttons "+30 s" and "Skip". Nothing is cut off at the top or the bottom. At 0:00: the notification "Rest over" with the exercise name arrives with the chosen sound and vibration, the Live Activity says "Rest over" with an "OK" button. |
| 7 | As 6, but on the Lock Screen tap **+30 s** once in the middle of the rest (Face ID may ask once). | The countdown jumps up by 30 seconds. The notification arrives at the **new** end, not at the old one, and only once. |
| 8 | As 6, but tap **Skip**. | The Live Activity disappears. No notification arrives later. Open the app: no rest is shown. |
| 9 | Log a set, go to the Home Screen (iPhone with Dynamic Island). | Compact island: the picture on the left, the countdown on the right in the colour of the workout, both readable, countdown not cut off. Long-press the island: expanded view with the picture, the name, "Set 2: …", a large countdown, "+30 s" and "Skip rest" — nothing clipped, buttons easy to hit. Tap +30 s and Skip rest there: same results as 7 and 8. |
| 10 | Log a set, go to the Home Screen, start a second Live Activity from another app (a Clock timer). | NextSet's minimal view (a small ring that empties, or a bell when over) is shown in the island. |
| 11 | Log a set, go to the Home Screen and wait for the end. | Notification banner "Rest over" with sound. The island / Lock Screen activity says "Rest over". Tap the banner: the app opens, the next set stands there, the activity and the notification are gone. |
| 12 | Log a set, swipe the app away in the app switcher (force quit), wait for the end. | The notification still arrives with sound. The Live Activity says "Rest over" and "OK"; "OK" removes it. If nobody taps: note how long it stays (the system removes it after its own limit, expected: no longer than 4 hours on the Lock Screen). |
| 13 | Log a set, force quit, open the app again before the end. | The workout is there and shows the right time left. |
| 14 | Log a set; tap the clock, then plus twice, and lock the phone. | The Lock Screen countdown shows the extended time; one notification at the extended end. |
| 15 | During a rest: finish the workout (and, another time, discard it). | Rest, Live Activity and pending notification are all gone; nothing rings later. |
| 16 | iOS Settings → NextSet → Notifications: off. Back in the app: Today ▸ gear. | The row "Notifications are off" and the button "Turn on in iPhone Settings" are shown; the button opens the app's notification settings. A rest still counts down in the app and on the Lock Screen, without notification. Switch notifications back on: the row disappears. |
| 17 | iOS Settings → NextSet → Live Activities: off. Today ▸ gear. | The row "Live Activities are off". A rest shows no Lock Screen activity; the notification still arrives. Switch back on. |
| 18 | iPhone language Hebrew (or the app's language in iOS Settings). Repeat 6 and 9. | Texts in Hebrew ("הבא: סט 2", "דילוג", "המנוחה הסתיימה", "סגירה"), layout mirrored (picture on the right), the countdown reads left to right. Notification: "המנוחה הסתיימה". |
| 19 | iOS Settings → Accessibility → Display & Text Size → Larger Text at the maximum. Repeat 6. | The Lock Screen activity is larger but nothing is cut off (it stops growing at the first accessibility size). In the app the full time and "Start now" are shown. |
| 20 | VoiceOver on. Log a set, stay in the app. | Focus on the clock reads "Rest, 1 minute 25 seconds" (the current value). At the end VoiceOver says "Rest is over." and the next set with its weight and reps. |
| 21 | Dark appearance and light appearance: look at 6 and 9 in both. | Text and buttons readable in both; on the always-on display (dimmed Lock Screen) the countdown is readable. |
| 22 | Play music (Music or Spotify) through the speaker, log a set, stay in the app until the end. | The sound plays over the music; the music does not stop or pause (on the speaker it is not turned down). |
| 23 | Apple Watch paired (if you have one): repeat 6 with the phone locked. | The notification is mirrored to the watch with a tap on the wrist. |

### Ring like an alarm

Nothing about the alarm itself is verified by CI: CI checks that the code compiles against AlarmKit, the
logic with a fake alarm service, and the switch in Settings. Whether the alarm rings is checked here.

| # | Do this | Expect |
|---|---|---|
| 24 | Today ▸ gear. Look at "Ring like an alarm". | Off. Nothing was asked so far about alarms. |
| 25 | Switch it on. | The system asks whether NextSet may schedule alarms, with the text "NextSet rings like an alarm when a rest is over, if you switched this on in Settings." Tap **Allow**. The switch stays on, no hint below it. |
| 26 | Ring/silent switch on **silent**. Log a set, lock the phone. | The Lock Screen shows the usual Live Activity with the countdown. At 0:00 the phone **rings and vibrates like an alarm** although it is on silent, with "Rest over" and a stop control. No second alert (no notification banner). It keeps ringing until stopped. |
| 27 | Stop the alarm on the Lock Screen. | The ringing stops and the "Rest over" Live Activity disappears. Open the app: no rest is shown. |
| 28 | As 26, but tap **+30 s** on the Lock Screen during the rest. | The alarm rings at the new end, once. |
| 29 | As 26, but tap **Skip**. | Nothing rings. |
| 30 | Log a set and stay in the app until the end. | The alarm rings over the app (system alert at the top). The workout shows the next set. No extra sound from the app. The alarm stops when you tap its stop control or log the next set, or by itself after about 8 seconds. |
| 31 | Log a set, go to the Home Screen, wait for the alarm, then open the app without stopping it. | Opening the app stops the alarm; the next set is shown. |
| 32 | Turn a Focus on (Do Not Disturb). Repeat 26. | The alarm still rings. |
| 33 | During a rest, switch "Ring like an alarm" off in Settings, lock the phone. | No alarm at the end; the normal notification arrives (audible only with the ring switch on). |
| 34 | iOS Settings → NextSet: turn alarms off for the app. Back in the app: Today ▸ gear. | Under the switch (still on): "Alarms are not allowed" and "Turn on in iPhone Settings". A rest ends with the normal notification. Allow alarms again: the hint disappears. |
| 35 | Force quit the app during a rest with the loud alert on. | The alarm still rings at the end. Open the app: the alarm stops, no rest is shown. |
| 36 | Finish or discard the workout during a rest with the loud alert on. | Nothing rings later. |
| 37 | Clock app → Alarms / Timers. | NextSet's alarm is not listed there and no NextSet countdown appears besides the app's own Live Activity. |

If the alarm does not ring in 26 although 25 was allowed, switch "Ring like an alarm" off: rests then use the
notification as before. Please report it with the iOS version.

If something differs, note the row number, the iPhone model and the iOS version.

### The sounds

Nothing here can be heard in CI, and nobody has listened to the six sounds yet.

| # | Do this | Expect |
|---|---|---|
| S1 | Ring switch on. Today ▸ gear ▸ Sound. Tap each sound, then the same ones quickly one after another. | Each is heard at once, pleasant, about equally loud, no crack at the start or end; a new tap cuts off the one before. |
| S2 | Silent mode on, no headphones, music playing. Tap a sound; then log a set and stay in the app. | The tap is heard from the speaker, the music gets quieter and comes back. At the end of the rest no sound, only vibration. |
| S3 | Silent mode on, AirPods (then wired headphones). Play music. Tap a sound; then a rest in the open app. | The sound is heard in the headphones. The music gets quieter, comes back to its volume right after, and never stops. |
| S4 | As S3 with a podcast, and with the car (CarPlay or Bluetooth). | The same. |
| S5 | A Bluetooth speaker, silent mode on. | The sound is heard (the app cannot tell a Bluetooth speaker from headphones). |
| S6 | With headphones and music, choose "No sound" and finish a rest. | The music does not change at all. |
| S7 | Ring switch on, lock the phone during a rest. Repeat with each sound. | The notification plays the chosen sound, not the system's. |
| S8 | Silent mode on, lock the phone during a rest, with and without AirPods. | As the sentence under the list says: vibration only. Note whether AirPods play it anyway. |
| S9 | Change the sound during a running rest, then lock the phone. | The new sound at the old end. |
| S10 | "Ring like an alarm" on, lock the phone. Once with a sound chosen, once with "No sound". | It rings with the iPhone's alarm sound until stopped, each time. The iPhone does not go black or back to the lock screen by itself when it starts to ring (D-571). |
| S11 | "Ring like an alarm" on, silent mode on, no headphones, alarms not allowed for the app (iOS Settings). Finish a rest in the app. | The sound is heard from the speaker. |
| S12 | Update an install that had "Sound" off. | Settings shows "No sound". |

## Language

Settings ▸ Language. Try it with the iPhone in English, and once with the iPhone in Hebrew.

| # | Do this | Expect |
|---|---|---|
| L1 | During a running rest choose עברית. | Settings is in Hebrew at once, right to left; the workout is still open and the rest still counts. |
| L2 | Lock the phone during that rest (and look at the Dynamic Island). | The Live Activity is in Hebrew: words, side, buttons. |
| L3 | Let a rest end with the phone locked; once more with "Ring like an alarm" on. | The notification and the alarm are in Hebrew. The notification plays the chosen sound, the alarm the iPhone's alarm sound. |
| L4 | Change the language, then Backup ▸ "Choose a copy" and "Send the copy". | These screens of the iPhone may still be in the old language; after a start in Hebrew and a change to English the back arrow still points right. After the app is closed and opened they follow. |
| L5 | Change the language, open a date wheel (Body ▸ log weight) and turn on VoiceOver. | Dates and the spoken words are in the chosen language, with a voice of that language. |
| L6 | Choose Automatic, close and open the app. Then set a language for NextSet in the iPhone's Settings. | The app follows the iPhone again, also its setting for this app. |

## Rest per exercise

Every exercise has its own rest. Use a workout with at least two exercises that rest 2 minutes, with the phone
locked or on the Home Screen where the row says so.

| # | Do this | Expect |
|---|---|---|
| R1 | Log a set of A, go to B from the list, log a set, go back to A, lock the phone. | The Lock Screen and the island count what is left of A's rest, name A's next set, and the alert comes once, at A's time. Nothing comes at the time of B. |
| R2 | As R1 with "Ring like an alarm" on. | One alarm, at A's time. |
| R3 | Lock the phone and wait for the end of a rest, in English and once more in Hebrew. | The Live Activity says "Rest over" ("המנוחה הסתיימה") and still names the set that waits, with weight and reps, in the chosen language. |
| R4 | Force quit the app during a rest, tap "+30 s" (another time "Skip") on the Lock Screen, open the app. | The exercise has the longer rest (or none); the rest of another exercise is as before. |
| R5 | A superset: log the first exercise of a round, then the second, and lock the phone. | No alert in the middle of the round; after it the Lock Screen names the next set of the round. |
| R6 | Log A, B, A, then the next set each time the app goes there; lock the phone between them. | The app goes back and forth, and the Lock Screen always shows the rest of the one that is next. |

## Reminders

| # | Do this | Expect |
|---|---|---|
| M1 | Settings, Reminders, turn on Training days and set the time two minutes ahead on a day of your plan; lock the phone. | The system asked once; the reminder arrives with the workout's name; a tap opens Today. |
| M2 | The same for Weigh-in; close the app completely first. | The tap starts the app and opens the weigh-in. |
| M3 | Start a workout before the time of the training reminder; save a weigh-in before the time of the weigh-in one. | Neither arrives. |
| M4 | Change the language in the app, then look at the next reminder. | In the chosen language. |
| M5 | Refuse notifications, then allow them in iPhone Settings and come back. | The warning goes; the reminders arrive. |
| M6 | Set a reminder, change the iPhone's time zone and do **not** open the app; wait for the time. | It arrives at the chosen time of day of the new zone. |
| M7 | Log all sets, Finish, stay on the end screen, lock the phone and tap a weigh-in reminder. | The weigh-in opens; no bar of an open workout is left. |
| M8 | With a workout open, swipe the app away; tap a reminder. | The app starts on Today with the weigh-in; the workout waits behind "Continue". |

## Widgets

| # | Do this | Expect |
|---|---|---|
| G1 | Add "Today's workout" (small, medium) and "Your week" (small, medium) to the Home Screen; look at the gallery first. | The gallery shows examples; the widgets show your plan, not the examples. |
| G2 | Add the Lock Screen kinds (circle, rectangle, line above the clock). | Readable on your wallpaper. |
| G3 | Tap a small widget; tap Start on the medium one; with a workout open tap Continue. | Today; the workout starts; the workout comes in front. |
| G4 | Log a few sets, then lock the phone. Finish the workout. | The counts follow within seconds; afterwards "Done for today", and the week has one plate more. |
| G5 | Look the next morning without opening the app. | The widget shows the new day. |
| G6 | Restart the phone and look before unlocking. | "Unlock your iPhone" or the system's placeholder, never made-up training. |
| G7 | Turn off Lock Screen widget data while locked (Face ID & Passcode) and lock the phone. | Names, counts and rings are hidden; VoiceOver does not read them. |
| G8 | Tinted and clear Home Screen. | Words and plates stay readable. |
| G9 | Change the language in the app. | The widgets follow. |
| G10 | Install on a free account. | The widgets show data (the App Group works). |

## Release 1 acceptance

The six conditions of `docs/SPEC.md`. Log a real workout for the first three.

| # | Do this | Expect |
|---|---|---|
| A1 | Airplane mode on. Today ▸ Start, log all seven exercises, Finish. | Everything works; the workout is in Progress ▸ past workouts. |
| A2 | In the middle of a workout: swipe the app away in the app switcher, open it again. | The workout comes back in front with every set, weight and note as it was. |
| A3 | Rest timer rows 6, 7 and 12 above. | The alert comes on time with the phone locked. |
| A4 | Import of the web log. | Not possible yet: the importer was postponed by the owner (D-003). |
| A5 | Today ▸ gear ▸ Backup and restore ▸ "Save a copy to Files". Delete the app, install it again, choose to build your own plan at the first start, then restore that file in the same place. | The summary names the numbers of workouts, sets, plans and measurements; afterwards Today, Plan, Progress, past workouts and body weight are as before, and so are the settings. |
| A6 | Use the app for a while in Hebrew and in English, light and dark, and once with Larger Text at the maximum. | Nothing cut off, nothing untranslated, numbers read left to right. |

## Workout and Today

| # | Do this | Expect |
|---|---|---|
| W1 | A whole workout with one hand, standing, without thinking about the app. | Every set is one tap. Nothing needs the other hand or a second look. |
| W2 | iPhone Pro (120 pictures a second), then the oldest iPhone with iOS 26 (60): slide the number slowly, flick it, save sets. Once with Instruments (Animation Hitches) while sliding. | The number stays under the finger and nothing stutters; no dropped picture. The phone does not get warm. |
| W3 | Save a set with "Vibration" on, slide the number over the planned one; then with "Vibration" off. | A heavy knock when the colour hits the top, a light one when the number lands; a small tick for each number, a stronger one for the planned number. Off: nothing. |
| W4 | Save a set with wet or shaking hands: two or three quick taps on the block. | One set; no answer and no "Start now" by accident. |
| W5 | VoiceOver, screen curtain on: a whole workout by ear, in English and in Hebrew. | You always know the exercise, the set, the weight and the number. "Set 1 saved, …", then the question, then "Rest is over. Set 2, …". The dial changes with up and down; Magic Tap saves the set and starts the next one. |
| W6 | VoiceOver: start with the third exercise; log a set a few minutes late. | "… moved up to first place" after "Set 1 saved"; the line "Did it earlier?" stays long enough to be found. |
| W7 | Finish a workout whose colour is blue, in light mode; also look at the other colours. | With everything done the time and the battery at the top can be read on the colour. After Undo or Finish the page is light as before, without a dark flash. |
| W8 | Reduce Motion on: save a set, let the rest end. Another time Low Power Mode. | Nothing shoots up or flies, it only fades; the person stands still. |
| W9 | During a rest lock the phone, look at the Dynamic Island, touch and hold it, tap "+30 s". | Time and picture in the colour of the workout; the clock in the app has the same time afterwards, and nothing is printed again. |
| W10 | Open the keypad for a weight and type at once, as fast as you can, then Done. | Every digit counts. |
| W11 | Hebrew: read every line of a workout aloud, with the list and "How it works". Somebody who grew up with Hebrew. | It sounds like a person. Names stay in English and nothing stands in the wrong order. |
| W12 | Leave the phone for 10 minutes in the middle of a workout. | The display stays on while you train and turns off after about 10 minutes without a touch. The set says how long it waits. |
| W13 | Leave the app open on Today over midnight. | The next day is shown in the morning without a restart. |
| W14 | Drag an exercise in the list and in "Change the order"; leave one out. | It moves with the finger; taken out with Undo. |

## Charts (Progress and body weight)

| # | Do this | Expect |
|---|---|---|
| C1 | Tap a point; hold and move the finger. | The values of the nearest day follow the finger. |
| C2 | Swipe up starting on the chart. | The screen scrolls. |
| C3 | VoiceOver on the chart, rotor "Audio Graph". | Name, axes and values are read. |

## Backup

| # | Do this | Expect |
|---|---|---|
| B1 | "Save to Files", to iCloud Drive and to "On My iPhone". | The file `nextset-backup-<date>.json` is there; The first line says that the last copy is from today. |
| B2 | "Send the copy" → AirDrop or Mail; another time close the share sheet without sharing. | The file arrives; closing without sharing does not change the age of the last copy. |
| B3 | "Choose a copy" → a file from iCloud Drive that is not downloaded yet. | It is loaded, then the summary appears. |
| B4 | Choose another JSON file and a photo renamed to .json. | A clear message, nothing is changed. |

## Today, Plan, Progress and History (first quality pass)

| # | Do this | Expect |
|---|---|---|
| Q1 | Fresh install, any weekday: open Today and add the Today and Week widgets before the first workout. | The first workout with Start, never "Rest day" or "Not done yet"; the widgets name the same workout. |
| Q2 | Plan, open a workout, add three exercises at once; then Swap one. | Numbered marks and "Add 3", in the order tapped; the swap is titled "Instead of …" with the same muscle first. |
| Q3 | Weigh in on two days; the second time tap only Save. | The button names the value ("Save 83 kg") and one tap stores it. |
| Q4 | History, open a workout, tap the sets of an exercise, change a set, Save. | The change page starts at that exercise; the new numbers show in History and Progress. |
| Q5 | Settings with no backup for two weeks: save a backup to Files and go back. | The due row stands first, then moves back to its place with today's date. |
| Q6 | Largest text size and Hebrew: All exercises, Results, Change a set. | Nothing is cut; units and numbers stand on the right side. |
| Q7 | VoiceOver: the picture in the plan card, the marked exercises in the picker, the tabs of Results. | "How to do it", the place of each mark and "selected" are read. |
