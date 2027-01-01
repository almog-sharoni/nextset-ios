# w3-list: the sheet with the list, its pages, the hints, "How it works" (packet 3)

- **D-660** One sheet, `WorkoutListSheet(model:page:)`. A page asked for alone (`WorkoutModel.openPage` or `page:`) is the
  bottom of the stack: its way out closes the sheet. The other pages lie on top of the list. "Change a set" alone is as
  high as its content, everything else large (the list also half).
- **D-661** No test host: until the old screen is gone, `WorkoutSheetView` shows the new sheet for each of its sheets, so
  that the old screen and its tests run the new list and pages. Remove it, and `WorkoutSheet`, at the join.
- **D-662** The sheet holds Undo for as long as it is up, shows the Undo message over the list only (a page's buttons stay
  free), and presents the "not saved" message itself.
- **D-663** "2.5 kg more than last time" is said only when the sets hold a step up and last time, the very workout the
  suggestion was worked out from, was at one weight. Else the full reason of the model stays.
- **D-664** In "Change a set" a done set's chip shows that set (the changes so far are kept first); a set still to do has a
  chip with a menu of its kind. Repetitions have minus and plus only, the weight also the keypad. "Another set" saves,
  goes to the exercise and closes the sheet. There is no cross.
- **D-665** Ending or finishing from the sheet drops a pending Undo of a set or an exercise, which would change a finished
  workout.
- **D-666** Hints: what is over is kept by number in `workoutHintsSeen` (1 to 3, and 4 for the line of the question), the
  cross sets `workoutHintsOff`; neither is in a backup. While nothing is written, somebody with finished workouts counts
  as having seen 1 and 3. UI tests run without hints unless `-uiTestingHints`.
- **D-667** "How it works" draws the four sentences with small shapes in the colours of the app, not with pictures of the
  screen, so it cannot go stale with them and follows light, dark and the language.
- **D-668** `WorkoutPage` got `openList`, `waitForListToClose`, `hideWorkout`, `hittableUndo` and `back`; the other test
  classes use them, so they hold on the old and on the new screen.
- **D-669** The page of all exercises (to add or to swap) is `ExerciseBrowser` in the sheet's stack: `ExercisePickerSheet`
  brings a stack of its own.
