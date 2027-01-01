# Today, Plan, Library, widgets: choices of the quality pass

### Where "the first workout" is decided
Question: Start, the deep link, the preview and the widget must name the same workout for somebody who has not trained yet.
Choice: one function in LiftCore (`TodaySchedule.firstWorkout`): the next workout if it has exercises, else the first of the week that has some. Today asks it through `TodayContent.dueStatus`, the widgets through `WidgetDay`.
Why: two rules would drift apart. The widget file gets two optional fields (`neverTrained`, `firstWorkoutAt`); a file without them means "has trained", so the version stays 1.

### What "never trained" means
Question: does a started and discarded workout count?
Choice: no finished workout and none open.
Why: a discarded workout left no history, so "start light" is still true.

### Only one leg part
Question: "Legs" for a day with thighs only?
Choice: no. "Legs" replaces two or more of thighs, back thighs and calves; one keeps its own name. "Whole body" needs chest, back and at least one of them.
Why: it says no more than the exercises do.

### Labels of the swap and add pickers
Question: how does a picker for several keep the old one-tap picker compiling unchanged?
Choice: a second initialiser with its own first label, `init(adding:excluding:onAdd:)`.
Why: two initialisers that differ only in the label of a trailing closure cannot be told apart at the call.

### A name that is taken, before the equipment is said
Question: own exercises no longer guess "Machine". Is "Chest Press Machine" without equipment a new exercise?
Choice: while equipment is not chosen, the name counts against every kind of equipment.
Why: otherwise a second exercise of the same name would slip in without a word. Choosing an equipment or adding a seat still keeps two apart.

### Renumbering and Undo
Question: a day taken away in the builder can come back with Undo. May its name be reused meanwhile?
Choice: no, its name and colour stay reserved in that renumbering.
Why: Undo must not end with two "Workout 1".

### Muscle filled in from a chip
Question: when does the filter chip fill in the muscle of a new exercise?
Choice: only when the chip stands for exactly one muscle group.
Why: "Arms" does not say biceps or triceps.

## Words changed

| Where | Old | New |
|---|---|---|
| First start | Four example workouts are ready. Change anything, any time. | The example: four workouts a week, two for the upper body, two for the legs. Change anything, any time. |
| Today, nothing done this week | No workout done yet, four to go. / עוד לא בוצע אימון | Four workouts this week. / ארבעה אימונים השבוע. |
| Today, rest day row | (arrow) | Do it today / לעשות היום |
| Floor switch | On the floor / על הרצפה | Done on the floor / תרגיל על הרצפה |
| Floor switch, below | On easy days the app offers another exercise. / ביום קל מציעים במקומם תרגיל אחר. | On easy days another exercise is offered instead. / בימים קלים יוצע תרגיל אחר במקומו. |
| Fewest reps (he) | הכי מעט חזרות | מינימום חזרות |
| Most reps (he) | הכי הרבה חזרות | מקסימום חזרות |
| Go up by (he) | עולים ב- | תוספת משקל |
| Weight means (he) | המשקל שרושמים | איך רושמים משקל |
| All of it (he) | סך הכול | המשקל כולו |
| Assistance (he) | סיוע | עזרה |
| Least assistance (he) | הכי פחות סיוע | הכי מעט עזרה |
| Weight explanations (he) | המכונה | המכשיר |
| Finish the open workout… (he) | סיים את האימון הפתוח לפני שתתחיל אימון אחר. | קודם מסיימים את האימון הפתוח, ואז מתחילים אחר. |
| Enter a weight step above zero. (he) | הזן קפיצת משקל גדולה מאפס. | תוספת המשקל צריכה להיות גדולה מאפס. |
| Enter a full web link… (he) | הזן קישור מלא | צריך קישור מלא |
| Move %@ up / down (he) | הזז את %@ למעלה / למטה | הזזת %@ למעלה / למטה |
| Unlock your iPhone (he, app and widgets) | ביטול נעילת ה-iPhone | צריך לפתוח את ה-iPhone |
| Widgets, +30 s (he) | +30 שנ׳ | +30 שנ׳, with the number isolated as in the app |
| Widgets, Rest over (he) | המנוחה הסתיימה | סוף המנוחה |
