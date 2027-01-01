# Decisions: small still pictures of the 3D body (body-crops)

### D-770 The page's crop stays as it is, changes lie on top
**Question:** Is the crop of the page corrected inside the port, or beside it.
**Choice:** `AnatomyCrop.near` is `near()` of `stage.js` unchanged (focus on both sides, half way). What was changed after looking lies in `AnatomyCrop.corrections` and is applied by `still`.
**Why:** The port can be compared number by number and made again when the page changes; each change can be read and taken out alone.

### D-771 The telling moment of each exercise
**Question:** At which place on the path a still picture stands.
**Choice:** `TellingMoment.progress`, all 37 named. The turning point, except: chest press machine 0.3; both shoulder presses 0.3; overhead extension 0.7; lying and seated leg curl, both pushdowns, the four curls, incline chest press, assisted pull-up, total abdominal and cable crunch 0.5. It is not part of the look, and `Movement.still` of the flat figure is left alone.
**Why:** At the turning point the front shoulders vanish under the raised arms, the dumbbell behind the head is hidden, the dumbbells of the curls cover the biceps, the hands leave the picture. Cable crunch: the abs are hidden at the end (table.md).

### D-772 Eight crops are corrected
**Question:** Where the page's crop does not show the muscle or the exercise at 48 and 92 points.
**Choice:** Seated leg curl (no head rule, moved towards the legs), cable crunch (wider, up), assisted pull-up (up), seated dumbbell press (wider), the three dumbbell curls (a little left), lying leg curl (wider, right, up). The same for both bodies, widths and for any angle.
**Why:** Judged by eye on the contact sheets. Left as they are, although not ideal: the side shoulders of the lateral raises are small (they are small muscles; closer would lose the arms), the far dumbbell there is cut, the calf raises show legs and little machine, the hamstrings of the seated leg curl are only a strip (the seat hides them).

### D-773 The 3D camera is nowhere held inside `Movement.turn`
**Question:** Six cameras of the look lie outside the range; `BodyStage.shot` still clamped to it.
**Choice:** `BodyStage.shot` takes any yaw. `AnatomyLook.angle(of:)` gives the look's first view. MotionKit and the flat figure are unchanged.
**Why:** A real body is right from every side (D-737).

### D-774 The pictures were looked at with the page's drawing
**Question:** There is no phone and no Metal here.
**Choice:** The crops and moments come from Swift; the pictures were drawn by the look's own three.js code.
**Why:** The owner chose that drawing, and the Metal draft was within 1.2 of 255 of it (handover). Not seen on Apple hardware.

### D-775 The app is not touched
**Question:** Lists, widgets and Reduce Motion live in the app, on a branch that others are working on.
**Choice:** Only BodyKit. The join puts `TellingMoment.progress(of:)` where `movement.still` stands in `Body3DView`, `BodySurface` and `BodyStills`.
**Why:** No Mac job and no writing into their files; until the look is joined the app draws the neutral body.
