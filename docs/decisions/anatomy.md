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

### D-762 A look is two types: `BodyLook` and `BodyDress`
**Question:** Where does a look say that it has its own body file?
**Choice:** `BodyLook.dress(person)` reads everything of one body once and returns a `BodyDress`: body, triangles, pictures,
tables, growth, numbers, rods. It replaces `parts` and `moment`. The app keeps the last one (`BodyOutfit`) by look and person.
**Why:** Tables and growth change with the exercise, files and 28 MB of pictures do not: changing the exercise must not
read them again.

### D-763 The pads use the muscles half way
**Question:** The bellies change during the repetition, the pads stand still. Which size do they meet?
**Choice:** That of the half-way place (`bulgeValue(short: 0.5)`), with the working swellings off; the look gives it through
the same function as for a picture.
**Why:** As the page does it.

### D-764 The studio of a picture is computed in BodyKit
**Question:** How do the pictures on Linux prove the app's own way and not a second one?
**Choice:** `Body3DPicture` and `BodyScene.studio(_:moment:aspect:)` are in the package. The app hands the result to Metal, `body-pack
pictures` writes it to a file.
**Why:** Camera, lamps, tones, numbers and growth are then the same code. What is left to Metal alone are buffers and passes.

### D-765 Tones of the look, colours of the app
**Question:** Body, clothes and equipment from the app's tokens or from the theme of the look?
**Choice:** From `AnatomyTheme`; the working muscles and the glow from the tokens. The glow is the plate yellow
(`WorkoutColors.yellow.platePair`) and only for the yellow workout.
**Why:** The owner chose the look with its tones. The muscle colour is the workout's and has to follow the palette. Without the
glow orange muscles look brown.
With the Fresh Plates palette the tokens are exactly the colours of the ten pictures (tested).
A machine on a disc (`VisualColors.onDisc`) keeps the theme's tones in this look: the disc tones of the palette are for today's figure and the
plain look.

### D-766 The floor is drawn as long as the eye is above it
**Question:** The floor was left out below a tilt of 1 degree. The cable crunch is looked at from -4 degrees.
**Choice:** The height of the eye decides.
**Why:** The page shows the floor there, and the eye is above it.

The page cuts the shade at the edge of its picture. In the app pictures are clear, and a cut shade would show their frame, so it is
gone at the edge (as on feat/body-metal); `Body3DPicture.hasEdge` keeps it for the ten pictures.

### D-767 The lowest tilt is -5 degrees
**Question:** Two first angles are lower (-4, -5) than the -2 a finger may tilt to: the first touch would make the picture jump.
**Choice:** `BodyCamera.pitches` starts at -5. The ranges for turning sideways are not touched.
**Why:** One number, and no first angle lies outside.

### D-768 Shadow map of 1024
**Question:** The page has 2048.
**Choice:** 1024, as before.
**Why:** Drawn with both on Linux, 0.3 to 1.5 % of the pixels differ, by at most 6 of 255, and the distance to the page is the
same: the soft edge of 6 mm is wider than a pixel of the map. It is a quarter of the memory and work.

### D-769 The pictures of the page are in the repository
**Question:** How does CI know how the look should be?
**Choice:** The ten PNG files (2.8 MB) are resources of the unit tests, not of the app. Each picture may be 0.1 of
255 further from the page, as a mean, than it was when the look was joined. The iOS job prints the comparison into its log.
**Why:** A change of a shader, a file or a pose that changes the look is then seen before a phone shows it. One limit for all (2 of 255) was
tried first: it did not notice that the muscle bellies were missing.
