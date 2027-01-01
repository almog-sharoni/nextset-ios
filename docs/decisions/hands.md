# Decisions of hands (the movements as the 3D bodies show them)

### D-720 A fist may be bent sideways by at most 40 degrees, in every movement
**Question:** How to keep the hands right once a 3D body shows them.
**Choice:** `Pose.sideways(wrist:)` measures the bend; the render check (`Inspector`) refuses more than 40 degrees at
every tenth of every movement, and the repaired movements have their own, tighter `wrists` targets.
**Why:** The flat drawing cannot show it, so only a number keeps it. 40 is the limit the round was asked to repair;
the back squat sits at 34 because its grip cannot widen further (D-714), the assisted pull-up at 25 (fixed bars).

### D-721 Where the hand cannot move, the handle turns
**Question:** Machine handles, dumbbells and rope ends gave bent wrists: move the hand or turn what it holds.
**Choice:** `PoseSpec.squareWrists(to:)` turns the handle in the fist towards square with the forearm. Machine side
handles, dumbbells, the rope and the cable stirrup are drawn along the turned handle.
**Why:** The arm path, the grip place and the contacts stay as checked. A real machine's handles are set at such an
angle, and in a free hand the dumbbell turns by itself.

### D-722 The assisted pull-up grips are almost level
**Question:** Its two fixed grips cannot turn during the movement.
**Choice:** Slope 0.03 instead of 0.25, and the start 1 cm higher.
**Why:** The largest sideways bend goes from 41 to 25 degrees.

### D-723 Overhead extension and goblet squat are held with open palms, facing up
**Question:** Two fists on an upright dumbbell bend the wrists 68 degrees.
**Choice:** Flat hands under the upper head, palms up (`ArmSpec.palm`, new; without it a flat palm faces down as
before). The extension's dumbbell is one grip between the two hands.
**Why:** That is how the two exercises are held. The goblet dumbbell is also 2.6 cm closer to the chest.

### D-724 Bars and dumbbells keep their distance from the thighs, as a target
**Question:** The flat figure is thinner than the 3D bodies, so the render check did not see a bar in a thigh.
**Choice:** `clearOfThighs` targets for the pushdown bar, the cable curl bar and the two dumbbell rows.
**Why:** The distance that is clear on both bodies is now written down and checked on Linux.

### D-725 Pads were moved in MotionKit, BodyKit is unchanged
**Question:** Some pads went deep into a 3D body. `BodyPads.meet` can push a pad further in when a point has sunk past
the middle of it (seen with the woman's hair knot on the incline dumbbell press).
**Choice:** The head is held less far back, the shoulder pads of hack squat and calf raise and the thigh pad of the
seated calf raise sit about 1 cm higher. `meet` stays as it is.
**Why:** `meet` has to give the same numbers as the JavaScript base, which is outside the repository; changing one
alone breaks the reference. Fix both together when the base is next touched.
