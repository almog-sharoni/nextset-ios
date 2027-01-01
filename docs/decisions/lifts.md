# Decisions of lifts

### D-710 The barbell back squat goes to about parallel, with no limit raised
**Question:** With wider feet and knees in line with the toes the ankle bent to 43 degrees, above the limit of 40.
**Choice:** Less depth (hip crease just below the top of the knee, hips at 0.37 m), feet a little wider (toes out 30 degrees),
trunk 34 degrees forward at the bottom. The ankle stays under 40 degrees; `JointLimits` are unchanged.
**Why:** About parallel with the heels down is what a normal lifter reaches; a raised limit would only have hidden a
squat that asks for more of the ankle than it needs to.

### D-711 The bar sits 11 cm behind the middle of the chest
**Question:** The bar has to lie on the back of a fuller body, and the drawn trunk allows at most 6 mm of air under it.
**Choice:** z = -0.11 (it was -0.104; the trial patch had -0.115, 9 mm off the drawn trunk).
**Why:** It is on the back in both drawings.

### D-712 Knees in line with the toes is a checked target of both squats
**Question:** Nothing failed when a change of the stance let a knee leave the line of its foot.
**Choice:** `Target.kneeOverFoot`: seen from above, the knee is within 2 cm of the heel-to-ball line, half way down and at
the bottom. Goblet squat: feet a little wider (x = 0.225, toes out 28 degrees), hips at 0.37 m.
**Why:** It is the point of the change, so it is tested.

### D-713 Chest press and curl: the drawing decides the last centimetre
**Question:** The patched chest press ended with the elbow at 21 degrees (target 6 to 20), and the patched curl made the
forearm muscle jump in the flat drawing.
**Choice:** Chest press: the lever turns 26.5 degrees (patch 25.9), so the arms end almost straight. Curl: the upper arm
hangs a little further out and the forearm starts at 0.27 sideways; the dumbbells pass the legs as far out as in the patch.
**Why:** No target or tolerance was widened; `motion-render --only check` says `none` for all four.

### D-714 Back squat: hands closer, elbows further out
**Question:** Seen on the 3D body from behind, the hands were tipped 46 degrees sideways on the bar: the grip was 88 cm wide and
the elbows were held against the ribs. The flat drawing hides it, and the limit for the wrist (70) is for bending it back.
**Choice:** Grip 80 cm, elbows pointing down and a little out: 33 degrees. Checked as a target of the movement (at most 36).
**Why:** About where a lifter takes the bar, and the forearms stand under it. Nothing else of the squat moves.
