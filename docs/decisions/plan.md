# Decisions of the plan editor (feat/plan)

### The order of workouts in a plan is the plan's own order

**Question** The design asks for the workouts "in week order". Is the list sorted by weekday, or is it the order the user gave it?
**Choice** The list shows the plan's own order (`sortOrder`), which the user can change by dragging or with the up and down buttons of "Change the order". When that order is not the order of the week, a "Sort by weekday" button puts it right in one tap: by weekday starting at the first weekday of the settings, workouts for any day last, workouts on the same weekday in the order they had.
**Why** LiftCore's `Schedule` and Today list plan days in plan order, so the editor has to show and change that order; a list that sorted itself would make "reorder" meaningless and would hide the order Today uses. The example plan is in week order, so nothing changes for it.

### Reordering has buttons next to dragging

**Question** How are workouts and exercises reordered?
**Choice** Both lists accept a drag (`onMove`). "Change the order" also shows an up and a down button on every row (44 pt, labelled "Move <name> up/down"); "Done reordering" hides them again.
**Why** A drag after a long press is hard to find, hard with VoiceOver and Switch Control, and unreliable in UI tests. The buttons are a second, explicit way, as the accessibility rules ask for every drag.

### The plan screens have no toolbar buttons

**Question** Where do "Add workout", "Change the order" and the other actions live?
**Choice** In the list itself, as rows below what they act on. The navigation bar holds only the title and Back.
**Why** The actions stay next to their list at every text size, and the tests of the More tab and the screenshot tour rely on the first button of the bar being Back.

### A copy of a workout is for any day and takes the next unused colour

**Question** What does "Duplicate workout" copy?
**Choice** The exercises in order with planned sets, overrides and superset groups. The copy is named "<name> copy" ("copy 2" when taken), is for any day, takes the next unused plate colour and is placed right after the original.
**Why** A copy on the same weekday with the same colour would change the week at once and look like the original; this way the user decides when it is planned.

### A copy of a plan is complete and not active

**Question** What does "Duplicate plan" copy?
**Choice** Everything: workouts with names, weekdays, colours, exercises and overrides, and the training block. The copy is not active and opens right away.
**Why** A plan is copied to try a variation; the active plan stays what Today shows until the user says otherwise.

### "Add the example Upper/Lower workouts" adds new records

**Question** What does the shortcut of an empty plan add?
**Choice** The four workouts of `SeedData.examplePlan()` with their names, weekdays, colours, exercises and planned sets, as new records with new identifiers. An exercise that is no longer in the library is left out.
**Why** The seeded plan has fixed identifiers; reusing them would collide with a plan that still exists or was restored from a backup.

### A value changed in a workout is an override until it is reset

**Question** When does rep range, rest or weight step of an exercise in a workout count as "custom"?
**Choice** As soon as the user changes it with a stepper, even when the new value equals the exercise's own. The section then says "Custom for this workout" and offers "Use exercise default", which removes the override. The rep range is always stored as a pair.
**Why** Simple and predictable: what the user touched stays as set, also when the exercise's own value changes later; one button gives it back.

### Steppers and their ranges

**Question** How are sets, reps, rest and weight step entered?
**Choice** With minus and plus buttons: sets 1 to 20, reps 1 to 100, rest 0:00 to 15:00 in steps of 15 s (a value off that grid moves to it), weight step along a list of common steps in the display unit (kg: 0.25, 0.5, 1, 1.25, 2, 2.5, 5, 10, 20; lb: 0.5, 1, 2.5, 5, 10, 20), stored in kg.
**Why** No keyboard, no invalid input, 44 pt targets, and the value stays readable at the largest text sizes. Unusual values still come from the exercise itself (its editor is the library's).

### Names are saved while typing

**Question** When is a changed plan or workout name saved?
**Choice** With every keystroke, as long as the name is not blank. A blank field takes the stored name back when it loses the focus.
**Why** "Every change saves immediately", and a name can never be empty.

### An exercise can be in a workout twice

**Question** Does "Add exercise" hide the exercises the workout already has?
**Choice** No.
**Why** The data model allows it and some programs want it (the same lift early and late in a workout).

### No active plan

**Question** What does the editor show when no plan is active (the active one was deleted, or none exists)?
**Choice** "No active plan" with "Create a plan" (creates the active plan "My plan") and, when plans exist, the row to all plans, where any plan can be opened and made active. Deleting the active plan activates nothing by itself (D-239).
**Why** The user is never stuck, and nothing is chosen for them.

### A new plan starts with a default name

**Question** How is a new plan named?
**Choice** "New plan" creates a plan called "New plan" (in the app's language), opens it, and the name is changed in the name field of that screen.
**Why** One tap instead of a form; the same screen renames every plan.

### Words for a plan day

**Question** What is a plan day called in the editor?
**Choice** "Workout" ("אימון"). The Undo messages of the stores still say "Workout day deleted"; they are shared and were left as they are.
**Why** The owner speaks of "adding new workouts"; the Undo texts can be aligned by the integrator.
