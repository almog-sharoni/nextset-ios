# Decisions: Today, first start, settings, backup, messages, Live Activity

### Smaller screens
**Question**: The drawings are one screen size; what gives way on a shorter phone?
**Choice**: The block with the person or the barbell takes what the other parts leave, up to 328 points; the screen scrolls only when that is not enough.
**Why**: Start and the week stay in the first view.

### Train without a plan
**Question**: Where does the link on Today without a plan lead?
**Choice**: It starts an empty workout; adding exercises happens on the workout screen.
**Why**: The exercise picker belongs to the workout screen.

### Numbers one and two
**Question**: The string catalog has no plural variations.
**Choice**: One (and, where Hebrew needs it, two) has its own string.
**Why**: It is the convention the catalog already follows.

### Restore summary
**Question**: Which kinds of record are listed?
**Choice**: Those a person knows (workouts, exercises, plans, weight and waist, walks and runs, goals, food); parts of a workout or plan are not listed on their own.
**Why**: Drawing 63 lists four lines.

### Spreadsheet row
**Question**: One row in the drawing, but CSV can be saved or sent.
**Choice**: The row asks "Save to Files" or "Send it".
**Why**: Both stay possible without a second row.

### Picture on the Lock Screen
**Question**: The widget extension cannot draw the figures.
**Choice**: The app writes the picture into the App Group and names the file in the activity's content.
**Why**: The extension reads the App Group; no drawing code moves.

### +30 s from the Lock Screen
**Question**: The button's intent knows the timer only, not the next set.
**Choice**: An update without a next set keeps the one on screen.
**Why**: The card would lose its picture and values otherwise.
