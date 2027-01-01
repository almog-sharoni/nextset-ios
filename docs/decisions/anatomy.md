# Decisions: the Anatomy look in Swift

### D-750 One small container for the drawing and the head
**Question:** In which form do the designer's JSON files with WebP pictures reach the app?
**Choice:** Two binary files per body with tagged sections; pictures as planes, each byte minus the one above, raw
DEFLATE, unpacked by a short decoder of our own. A script makes them again from the designer's folder.
**Why:** No picture decoder or colour space can change a number that names a muscle, and BodyKit keeps to Foundation
and MotionKit, so it is tested on Linux. About 5 MB per body instead of 2.5 MB for the JSON: the relief is kept without
loss.

### D-751 Plain textures
**Question:** Compressed GPU textures?
**Choice:** No: relief as three `r8Unorm`, head as `rgba8Unorm`, both with mipmaps; fibres as `rgba8Unorm` without,
read texel by texel.
**Why:** About 28 MiB per person is small enough, and the fine lines are the look. EAC or ASTC can be tried later on the
phone, for the relief and the head only.

### D-752 The muscle bellies are a second body file
**Question:** The bellies move the rest shape. Add them at run time or in the file?
**Choice:** `body-pack` writes `anatomy-*.nsbody` with the shift added.
**Why:** The lists for swelling and tightening are then computed from the same shape as on the page.

### D-753 Swelling switch and extra shapes
**Question:** How does a working muscle get bigger without getting bigger twice?
**Choice:** Ribs and bellies are "shapes" of the poser (points, directions, one value); the base's swelling of a working
muscle is set to 0 in the inputs.
**Why:** As `life.js` and `anatomy.js` do it, and the skin code stays as it is.

### D-754 The head is placed by the vertex function
**Question:** Where is the head computed?
**Choice:** In the vertex function, from 80 bytes per point and the moved body; the same code in Swift for tests.
**Why:** It follows a body that is skinned on the GPU without copying points back.

### D-755 One block of numbers per picture
**Question:** How do the uniforms reach the shader?
**Choice:** 131 rows of four at buffer 9 (docs/ANATOMY_LAYOUT.md).
**Why:** It is the place `BodyLook` has for them, within its 250 rows.

### D-756 The look's first camera angles
**Question:** MotionKit's view or the angles chosen for this look?
**Choice:** Both are kept; the look has its own table (`cameras.js`), the base's framing is unchanged.
**Why:** The angles were chosen so that the working muscle is seen.

### D-757 Proof with the page's poses
**Question:** Against what is "below 0.5 mm" measured?
**Choice:** Against the page's JavaScript fed with its own pose table; live poses are reported apart (up to 1.6 mm).
**Why:** The difference between MotionKit and the table is the base's, not the look's.

### D-758 The shaders stay a draft
**Question:** Part of the build?
**Choice:** `docs/anatomy-shaders.metal`, outside the package.
**Why:** The drawing is another engineer's files, and nothing here can compile Metal.

### D-759 Files in the test fixtures until the look is drawn
**Question:** Ship them as resources now?
**Choice:** No.
**Why:** The app does not draw them yet, and the designer is still changing them; each new version stays in the history.

### D-760 Cloth over a working muscle stays clothes
**Question:** The glutes, the lower abs and the woman's chest lie under cloth. Seen from behind in the squats, a full colour
with a sharp edge looked like a piece of clothing of its own.
**Choice:** Under cloth the colour has 78 % and a soft border (7 mm), the relief, the grooves and the fibres are weaker, the
hem is clearer, and the glutes fade out towards the middle line. The gluteus medius reaches under the quadriceps, so no
grey notch is left at the front of the hip.
**Why:** The muscle is still named clearly, and the person looks dressed.

### D-761 Equipment tones in the order of `Equipment.Kind`
**Question:** The theme listed the kinds in another order than the equipment mesh of feat/body-metal.
**Choice:** One order, that of `Equipment.Kind`.
**Why:** Both are plain arrays: the handles and plates would have swapped their tones without an error.
