# Decisions: timer (rest timer, notification, Live Activity)

### The app sets no notification delegate
**Question:** At the end of a rest in the foreground: present the notification, or play the app's own feedback?
**Choice:** The app's own feedback (haptic, a short chime when "Timer sound" is on, a VoiceOver announcement). The app sets no `UNUserNotificationCenterDelegate`, so the system presents nothing while the app is in front; the notification that fires then is removed from Notification Centre at once.
**Why:** "Never both" holds without any code that decides per notification, and the chime obeys the silent switch like every interface sound.

### Feedback only for an end that is at most 3 seconds old
**Question:** The user comes back to the app a minute after the rest ended. Haptic and sound again?
**Choice:** No. The feedback plays only when the app sees the end in the foreground at most 3 seconds after the end date; a later return shows "Rest over" without sound.
**Why:** The notification already rang when the rest ended; a second signal a minute later says nothing new.

### The permission prompt belongs to the first start of a timer
**Question:** When exactly is the notification permission asked?
**Choice:** In the update that follows a `start`, when the status is "not determined" and the app is in the foreground. A launch, a restore after a relaunch, +30 s, Skip and the buttons of the Live Activity never ask. The timer starts before the prompt and runs whatever the answer is.
**Why:** The spec says "the first time a timer starts, never earlier"; a prompt at launch or from the Lock Screen would have no visible reason.

### "Rest over" stays 8 seconds (20 with VoiceOver)
**Question:** How long is "a few seconds" for the finished state of the bar?
**Choice:** 8 seconds from the moment it appears in the foreground, 20 seconds while VoiceOver runs; then the timer is removed. "Done" removes it at once and "+30 s" starts half a minute for the same exercise. With a frozen test clock (`-uiTestingNow`) it stays until dismissed.
**Why:** Long enough to see after putting the bar down, short enough not to cover the next set; VoiceOver users need the time to reach the buttons.

### A rest that ended in the background shows "Rest over" on return, not after a relaunch
**Question:** What does the app show when the user comes back after the rest ended?
**Choice:** If the app was still running: "Rest over" for the usual seconds, counted from the return. If the app was launched fresh: nothing, the old timer is removed (as before).
**Why:** Coming back from the Lock Screen right after the alert the message confirms it; after a new launch it is old news.

### The Live Activity says "Rest over" through its stale date
**Question:** The app is suspended when the rest ends and cannot update the Live Activity. How does it show the end?
**Choice:** The activity's `staleDate` is the end date; the widget views show "Rest over" and a "Done" button when the content is stale or the end date has passed. When the app does see the end in the background it ends the activity with that content and lets the Lock Screen keep it 2 minutes. Opening the app, "Done", a new rest or Skip remove it at once.
**Why:** No push server exists, so the stale date is the only way to change the content without the app; 2 minutes is enough to see it after picking the phone up.

### The finished Live Activity offers "Done" only
**Question:** Should "+30 s" stay on the Live Activity after the end?
**Choice:** No: one button "Done". In the app the bar keeps "+30 s" after the end.
**Why:** After the end the next thing is the next set, and the next rest starts when that set is marked done; one clear button is simpler on a small surface.

### The buttons of the Live Activity run in the app's process through one bridge
**Question:** Where does the code of "+30 s" and "Skip" run, and what if the app's services do not exist there?
**Choice:** The intents (`App/Shared/RestTimer/RestTimerIntents.swift`) call `RestTimerIntentBridge`; the running app connects its `RestTimerController` to it at launch. Without a connected controller the bridge works on the App Group directly (`RestTimerHeadless`): it changes the saved timer, moves the pending notification and updates the activity.
**Why:** One code path while the app lives (no second writer of the state), and still a correct result if the system runs the intent somewhere the controller does not exist.

### No time-sensitive notification
**Question:** Should the end-of-rest notification break through a Focus?
**Choice:** No. It is a normal notification with the default sound.
**Why:** Time-sensitive notifications need an entitlement in the provisioning profile; the app must build with a free Apple ID without extra capabilities.

### Live Activity text is capped at the first accessibility size
**Question:** Dynamic Type up to AX5 on the Lock Screen?
**Choice:** The Live Activity scales up to `accessibility1`; the bar in the app scales to AX5.
**Why:** The system gives a Lock Screen activity at most 160 pt of height; above that size the countdown or the buttons would be cut off.

### A timer is cleared with its workout by a root modifier
**Question:** Who removes the timer when the workout is finished or discarded?
**Choice:** `restTimerLifecycle()` on the root view watches `services.changes.openWorkout` and calls `restTimer.reconcile(openWorkoutID:)`: a timer whose `workoutID` is not the open workout is removed. A timer without a `workoutID` is left alone.
**Why:** It works for every way a workout can end (Finish, Discard, undo, import) without each screen having to remember to call `clear()`.

### The end-of-rest chime is a file in the app
**Question:** Which sound plays in the app at the end?
**Choice:** A two-note chime (`RestOver.wav`, 0.75 s, generated for this app) played as a system sound; the notification uses the system's default notification sound.
**Why:** No third-party asset and no licence question; a system sound follows the silent switch and needs no audio session, so music keeps playing.

### The hint in Settings is a view of the timer feature
**Question:** Where does "Notifications are off" live?
**Choice:** `RestTimerSettingsRows()` (in `Features/RestTimer`) is embedded in the "Sound and haptics" section of Settings. It shows a row when notifications are refused, a row when Live Activities are switched off, and "Open Settings".
**Why:** The Settings screen stays a list of rows; the knowledge about the timer's permissions stays with the timer.

### AlarmKit is offered as "Loud alert (alarm)", off by default
**Question:** Can the end of a rest break through silent mode, and at what price?
**Choice:** Yes, as an opt-in switch in Settings. With it on, the end of a rest is an alarm of the system (AlarmKit, iOS 26) with a fixed date at the end of the rest. AlarmKit needs the Info.plist text `NSAlarmKitUsageDescription` and the user's permission, and no entitlement, so it builds and signs with a free Apple ID. The declarations were read from the SDK that CI builds with (Xcode 26.6, iPhoneSimulator 26.5), not from memory.
**Why:** A notification is silent when the phone is on silent, which is the usual state in a gym. An alarm rings until it is stopped, which is too much as a default.

### With the loud alert the alarm replaces the notification
**Question:** Alarm and notification together?
**Choice:** No. While an alarm is scheduled for a rest, no notification is pending for it. The notification is used whenever the switch is off, alarms are refused, less than a second is left, or the system refuses the alarm.
**Why:** Two alerts for one event are noise; the fallback means a rest is never without an alert because of the alarm.

### The alarm also rings while the app is open
**Question:** The app's own chime or the alarm when the rest ends in the foreground?
**Choice:** The alarm. The app then plays neither chime nor haptic (only the VoiceOver announcement). The alarm stops with its Stop button, with "Done" or "+30 s" in the bar, or by itself when "Rest over" leaves the bar after 8 seconds. Coming back to the app after the end stops it too.
**Why:** The alarm is scheduled when the rest starts, so nothing has to be scheduled at the moment the phone is locked (the app may get no time for it). Someone who asked for a loud alert has the phone on a bench, not in the hand.

### The alarm permission is asked when the switch is turned on
**Question:** When does the system prompt for alarms appear?
**Choice:** When the user switches "Loud alert (alarm)" on, never at a rest and never at launch. If the answer is no, the switch stays on, Settings show "Alarms are not allowed" with "Open Settings", and rests use the notification.
**Why:** The prompt appears right after the user asked for the thing it allows. The app never calls AlarmKit while the switch is off.

### Stopping the alarm closes "Rest over"
**Question:** What happens to the timer when the alarm is stopped on the Lock Screen?
**Choice:** The alarm carries a stop intent with the end date of its rest. When it runs, the timer is removed if it is that rest and it is over: the bar and the Live Activity go. For any other rest it does nothing.
**Why:** Stop is the answer to "rest over"; a second "Done" on the Lock Screen would be one tap too many. The end date keeps a late stop from removing the next rest.

### No AlarmKit countdown
**Question:** AlarmKit can show its own countdown on the Lock Screen. Use it?
**Choice:** No. The alarm has a date and no countdown; the countdown stays the app's own Live Activity.
**Why:** One countdown on the Lock Screen, with the exercise name and the same buttons whether the loud alert is on or off.

### "Loud alert" is stored next to the settings, not in the backup
**Question:** Where is the switch saved?
**Choice:** In the App Group defaults under its own key (`restTimerLoudAlarmOn`, an extension of `SharedSettings` in `App/Shared/RestTimer`), not in `SharedSettings.Key` and not in a backup.
**Why:** It depends on a permission of one device; restoring it on another phone would switch on something that cannot work there without asking. It also keeps the change out of the shared package.

### A throwaway branch printed the AlarmKit interface
**Question:** How to write against a framework that cannot be compiled or read locally?
**Choice:** The branch `timer/probe` (never merged) replaces the workflow with one short macOS job that prints `AlarmKit.swiftinterface` from the CI machine's SDK.
**Why:** One minute of CI instead of several failed 10-minute builds from guessed signatures.


### A slow Live Activity does not delay the alert

**Question**: Should the notification, the alarm and the Live Activity be updated in one chain?
**Choice**: No. The Live Activity calls run in order in their own chain, apart from the notification and the alarm.
**Why**: A CI simulator run showed the notification of a short rest arriving late while the calls shared one chain. ActivityKit can take a while to answer, and the alert at the end of a rest must not wait for it.
