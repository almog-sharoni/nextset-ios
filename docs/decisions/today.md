### Today: the date is the first line of the screen, the navigation title stays "Today"

**Question** DESIGN 4.1 shows the weekday and the date as the screen's large title. Where does the date go?
**Choice** The navigation title stays "Today" (the tab's name, as on every tab root). Weekday and date ("Sunday, March 15") are the first line of the content, a header for VoiceOver, and carry the identifier `screen.today`.
**Why** A large navigation title does not wrap: at the accessibility text sizes a long weekday plus a month would be cut. A normal text line wraps.

### Today: the three states of a plan day read "Completed", "Open" and "In progress"

**Question** Which words does the week strip use next to its icons, and does a workout that was planned for an earlier day of the week read "missed"?
**Choice** "Completed" (checkmark), "Open" (circle) and "In progress" (half circle). A workout whose weekday has passed reads "Open" like every other workout that is not done; the workout planned for today is marked with the word "Today" in place of its weekday and with a frame.
**Why** SPEC "Today" names exactly three states, and any workout can be started on any day, so "missed" would be a judgement the spec does not make. "Done" is already the label of a button, so the state got its own word for the translators.

### Today: with an open workout the screen resumes and nothing else can start

**Question** What does Today show while a workout is open, and what happens in a preview of another plan day?
**Choice** A resume card (name, sets done so far, when it started) takes the place of the due card or the rest-day card, and "Resume workout" is the pinned button. The week strip stays, with the open workout "In progress". The preview of another plan day shows its Start button disabled with one line: "Finish the open workout before you start another one." The preview of the plan day in progress offers Resume. The "not feeling well" switch and "Log cardio" are hidden while a workout is open.
**Why** At most one workout is open (the store refuses a second one); a disabled button with its reason is clearer than an error after the tap. The switch only changes how a workout is started, and cardio during a workout belongs to the workout screen.

### Today: "not feeling well" stays on until it is switched off

**Question** Is the switch a property of one start or a setting, and when is it reset?
**Choice** It is the stored setting `notFeelingWell`: it stays on, across launches and days, until the user switches it off. It sits under the due card and in every preview sheet, with the line "No increases, and swaps without lying on the floor". Every preview on the screen is recomputed at once.
**Why** The task asks for it to be persisted in the settings, and nothing in SPEC says when it ends. Resetting it silently (at midnight, after a workout) would change suggestions without the user doing anything.

### Today: Start and Resume in the preview sheet run after the sheet has closed

**Question** The shell presents the open workout full screen as soon as one exists. What happens when Start is tapped inside a sheet?
**Choice** The sheet closes first; the workout is started (or resumed) when the dismissal has finished.
**Why** Two presentations at the same time are dropped by SwiftUI. An error of the start is shown in an alert on Today, with "Your data was not changed." and the store's own description.

### Today: the deep link "start today's workout" resumes, starts or does nothing

**Question** What does `nextset://today/start` do when a workout is open, when nothing is due or when there is no plan?
**Choice** An open workout is resumed. Otherwise the workout that is due today is started with the current "not feeling well" setting. On a rest day, when today's workout is done or without a plan, the link only shows Today.
**Why** Starting some other workout than the one that is due would be a guess. The rest-day screen already offers every open workout.

### Today: cardio from the rest day

**Question** Which units does the cardio sheet use, what is required, and where does a logged entry show?
**Choice** Type (the fixed list, "Walk" first), minutes, speed in km/h, incline in percent, date and time (not in the future). Every number is optional: an empty field is stored as unknown, never as 0; text that is not a number of zero or more blocks Save and marks the field. Speed is always km/h, also when weights are shown in lb. Standalone cardio dated today is listed on Today under "Cardio today" with a delete button; the delete goes through the undo service.
**Why** The store keeps speed in km/h and the app has no distance unit setting. Listing today's entries gives the user proof that the entry was saved and a place to take it back.

### Today: "Log cardio" and "Start another workout" are on rest days and after today's workout

**Question** On which days are these two offered?
**Choice** On a rest day and on a day whose workout is completed. "Start another workout" lists every open plan day of the week, including the one named as next. On a day with a workout that is due, other workouts start from the week strip.
**Why** SPEC puts both on rest days; after today's workout the day is the same situation. On a due day the screen stays short: the due card and Start are what matters.

### Today: the quick weight row

**Question** When is "Log today's weight" shown?
**Choice** While no body weight (approximate or not) is dated today, on every state of Today that has a plan with workouts. It opens the shared log-weight sheet and disappears after the weigh-in.
**Why** Without a plan the screen has one job: lead to the Plan screen.

### Today: empty states

**Question** What does Today show without a plan, without an active plan, and with a plan that has no workouts?
**Choice** No plan: "No plan yet" with "Create a plan". Plans but none active: "No active plan" with "Go to Plan". An active plan without workout days: "No workouts in the plan yet" with "Go to Plan". All three open the Plan screen of More through the router. A plan day without exercises can still be started; its card says "No exercises in this workout yet".
**Why** Creating and editing plans belongs to the Plan feature; Today only leads there. Exercises can be added during a workout, so an empty plan day is not an error.

### Today: when the screen reloads

**Question** Today shows data from four stores and the clock. When is it read again?
**Choice** When the screen appears, when the app becomes active, when a store reports a change (open workout, history, cardio, plans, exercises, body), when a setting that changes the content changes (first weekday, "not feeling well") and when the calendar day changes while the screen is visible.
**Why** The screen must never show yesterday's due workout or a suggestion from before a change.

### Today: exercises that are no longer in the library

**Question** A plan day can name an exercise that was deleted. What does the due card show?
**Choice** The exercises that still exist, and one warning line: "Some exercises of this workout are no longer in the library".
**Why** The store's preview leaves such exercises out (a workout started from the plan day does too); saying so is better than a silently shorter list.
