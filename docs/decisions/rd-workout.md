# The workout: decisions

The screens 10-28, 70-72, 87, 88 and 91 of docs/DESIGN.md. Only what the design does not say, or where the app differs.

## Structure

- `WorkoutModel` keeps where the user is (exercise, chosen set, typing, lock). Everything else is written to the store
  before it is shown. The exercise on screen is remembered beside the settings (`WorkoutPlace`), so a closed app opens there.
- `WorkoutLayout` holds the fixed places of 5.0. `WorkoutWords` holds every sentence that is put together from data.
- The old workout screen, its set editor and its finish sheet are deleted. A workout that is finished and opened again
  shows "Good work"; past workouts are corrected in the history.

## Behaviour

- The lock of the round button: 0.8 s after a set; after the last set of an exercise until 0.8 s after the next one stands
  still. The answers are locked for 0.25 s, so that a second quick tap cannot hit one. A change of exercise by hand locks
  for the time of the slide.
- The next exercise does not slide in while a sheet, the keypad, "change a set" or the exercise screen is open. The
  button then says "Next". With VoiceOver it waits for the answer.
- The result of the exercise before stays readable only after logging or a restart, not after a swipe.
- A field of the keypad starts with an invisible character instead of the old number, which is only drawn: the first digit
  replaces it and nothing is written back into the field, so the second of two quick keys is never lost.
- Typed numbers are stored when the app leaves the foreground; the cross still brings back the old ones.
- An exercise with the own body and no added weight logs at once and says "No weight".
- A warm-up has no question and no number.
- An easy day ends with its workout: finishing it, or "Back to normal", also switches the setting off.
- Speed and incline of a walk start at "–". The first plus starts at a usual speed (5 km/h, run 9, bike 20).
- The display stays on while the workout is in front, until nobody has touched it for 10 minutes.

- A sheet asked for while another one is still closing opens as soon as that one is gone (`WorkoutModel.openSheet`).
- After the last set of the workout no rest starts and a running one ends: nothing is left to rest for [16].
- A rest that ended while the app was closed is gone after the start ("Then rest"); one that still runs goes on.

## Layout

- On phones taller than 874 points the stage takes up to 60 points more, the rest goes above the dock.
- Text above the standard sizes, below the accessibility sizes: the person shrinks to 160 so that the name fits.
- Hebrew: weight, unit and reps are one piece that runs from the right, as in the drawings (`LTR.measure`): the number
  stands right of "ק״ג". Speed too; a percentage keeps its order.
- "Done" is "בוצע" (section 11), also where a drawing has "סיימנו": one word of the app for one button.
- The menus of a set and of the plus are menus of the system: their place, glass and ticks are those of iOS.
