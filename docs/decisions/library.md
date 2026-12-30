# Decisions: library (exercise library, exercise editor, exercise picker)

### Search also finds an exercise by its muscle group or equipment, in both languages
**Question:** The spec asks for a search that tolerates case and diacritics "in Hebrew or English", but exercise names are data and exist in one language only. What does a Hebrew search find in a library of English names?
**Choice:** Every word of the search text has to occur in the exercise's name, or be the start of a word of its muscle group or equipment in English, Hebrew or the app's language ("chest", "חזה", "cable"). Exercises found by name come first, then those found through muscle group or equipment. Case, accents, Hebrew points and punctuation are ignored ("45° Incline Leg-Press" reads "45 incline leg press").
**Why:** Exercise names are never translated, so without this a Hebrew speaker who types "חזה" finds nothing. Name matches first keeps the result the user most likely meant at the top.

### Edits of an existing exercise are stored field by field; an invalid field is held back
**Question:** "Every change saves immediately", but a name can be blank or taken and a rep range can be reversed while the user types. What is stored?
**Choice:** Every valid field is stored at once. A field that cannot be stored (blank name, a duplicate, minimum above maximum, a weight step that is not a number above zero, a video link that is no web link) shows its reason under itself and keeps its stored value until it is right; the other fields are stored all the same. A new exercise is created only with the "Add" button, which is disabled while a problem is shown.
**Why:** No Save button and no lost edits, and the store never holds a value the progression engine cannot use.

### The duplicate guard looks at name, equipment and machine setting, and says how to keep two machines apart
**Question:** How does the editor guard against duplicates while letting different machines stay separate?
**Choice:** The store's rule (D-243) is used as is: same normalized name, same equipment and same machine setting is a duplicate, archived exercises included. The message under the name says that the exercise is already in the library and that a machine or seat setting keeps two machines apart; when the twin is archived it says to show archived exercises and restore it. "Leg Press" and "45° Incline Leg Press" are different names and never collide.
**Why:** One rule in one place (the store); the message tells the user the way out instead of only refusing.

### Archiving shows an Undo toast; restoring by hand dismisses it
**Question:** Archiving is not a delete, but it takes an exercise out of every picker. Does it go through the undo service?
**Choice:** Yes. Archiving registers an undo (`UndoKind.archivedExercise`) that restores the exercise; "Restore from archive" on the same exercise dismisses a pending toast for it.
**Why:** The effect the user sees is the same as that of a delete with history (the store archives then, too, and offers Undo), so the two behave alike.

### Delete is offered only for an exercise without history
**Question:** The store archives instead of deleting when an exercise has history (D-244). Does the library show a Delete button that silently archives?
**Choice:** No. "Delete exercise" is shown only when the exercise has no history; with history the footer says that it can be archived but not deleted. Deleting removes the exercise from the plan days that use it and can be undone with the toast.
**Why:** A button should do what it says; state is explained in words, not by a surprise.

### "Recent" in the picker is the six exercises trained most recently
**Question:** The picker shows "recent first". What is recent, and how many?
**Choice:** The exercises of the most recent workouts, most recent first, at most six, shown as a "Recent" section above the sections by muscle group while nothing is searched and no muscle group is chosen. An exercise that is excluded or archived is not listed. Without history there is no section.
**Why:** Six rows fit on one screen above the list; with a search or a filter the user is already looking for something specific.

### The picker filters by muscle group only
**Question:** The library filters by muscle group and equipment. Does the picker need both?
**Choice:** The picker has search (which also finds equipment names) and muscle-group chips; no equipment menu and no archived toggle.
**Why:** The task asks for exactly this in the picker, and a sheet opened in the middle of a workout should stay short.

### A new exercise starts with neutral defaults
**Question:** Which values does the editor of a new exercise start with?
**Choice:** Machine, "total weight", 10–12 reps, a step of 2.5 kg (5 lb when the unit is pounds), 2:00 rest, not a floor exercise; the muscle group is the one the list is filtered by, or chest. The name is the search text when the search found nothing.
**Why:** These are the most common values among the spec's exercises; every one of them can be changed before "Add".

### The weight step is typed in the current unit and stored in kilograms
**Question:** The step is stored in kg. What does a user who works in pounds see and type?
**Choice:** The field shows the step in the current unit with at most two decimals and its unit symbol. The stored kilograms are left untouched as long as the text is not edited, so opening and closing the editor in pounds never changes a step of 2.5 kg. Switching the unit while the editor is open rewrites the field.
**Why:** Round trips through pounds must not drift the stored value.

### Rest time is set in steps of 15 seconds, from no timer to 15 minutes
**Question:** How is the rest time edited?
**Choice:** A stepper in steps of 15 s between 0 and 15:00; 0 reads "No rest timer". Reps are steppers from 1 to 100.
**Why:** A stepper needs no keyboard and cannot hold an invalid value; 15 s is finer than anyone times a rest.

### A video link has to be a full web link
**Question:** What counts as a valid video link?
**Choice:** Empty, or an http or https link whose host has a dot and no spaces; "example.com/v" gets "https://" in front, anything else is refused with a message under the field. The link opens in the browser from an "Open video" button.
**Why:** A link that cannot be opened is worse than none, and other schemes could open arbitrary apps.

### Exercises the app never suggests are ordinary custom exercises once the user creates them
**Question:** The seed has no deadlifts and no hip abduction or adduction machines. What happens when the user creates one?
**Choice:** Nothing special in the library: it is listed, searched, picked and edited like any custom exercise, marked "Custom". The library itself never suggests exercise names, so there is nothing to hide.
**Why:** The rule is about what the app proposes, not about what the user may log.
