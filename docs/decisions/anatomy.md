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

### D-776 The life belongs to the view
**Question:** Who owns the time of the living body: SwiftUI, the movement's tempo, or the view that draws?
**Choice:** `BodySurface` holds one `AnatomyLife` and moves it on with its own clock. SwiftUI says only "runs", "paused" or a place.
**Why:** A picture costs SwiftUI nothing, and pause, another screen, the background and heat all become the same thing: the clock stops, the
moment stays.

### D-777 From a still picture the body wakes up
**Question:** What happens when play is pressed on a still picture?
**Choice:** `start(from:)`: same place, full tension, no breath, then 0.7 s in which time speeds up; the weight goes up first.
**Why:** The still picture is drawn with tension 1. Everything else would jump in the first picture.

### D-778 Steps of any length
**Question:** `life.js` is made for 60 pictures a second. The app draws 20 to 60.
**Choice:** `advance(_:)` cuts the time into steps of at most 1/25 s, and never makes up for more than a tenth of a second.
**Why:** The movement is the same at every pace, and after a stall the lifter goes on instead of jumping.

### D-779 The equipment answers the lean
**Question:** The upper body leans by some millimetres. What of the equipment follows?
**Choice:** In standing lifts all of it, and the plates of a bar on the back with it; the right dumbbell follows the right arm.
**Why:** In those lifts the person carries everything. A dumbbell that stays behind the hand is seen at once.

### D-780 Critical heat: it stands still
**Question:** 20 pictures a second when the phone is hot. And when iOS says "critical"?
**Choice:** No movement until it has cooled down; turning with a finger still works.
**Why:** The workout is more important than the picture, and a person who stands still is no fault.

### D-781 No sway, no first turn of the camera
**Question:** The page lets the camera sway and begins with a turn.
**Choice:** Not in the app.
**Why:** The camera would be fitted again for every picture, and in the workout a picture that moves by itself beside the numbers
takes attention.

### D-782 The trial: where, and who sees it
**Question:** How does the owner try it on his phone without a Mac beside it?
**Choice:** One row in Settings and one page, all of it inside `#if DEBUG`. The switch, and man or woman, are kept in the app's settings. `-body3d` wins
over the switch. The screen of the workout needs one line: `.workoutBody3D { ... }`.
**Why:** A release build has none of the code. The new workout screen can take the same line.

### D-783 What the readout says
**Question:** Which numbers, and in which words?
**Choice:** Pictures a second with the wanted number, slowest picture, graphics chip per picture, memory, heat, battery now and when the
page was opened, minutes in motion; below it the model and the version of iOS. What the phone does not tell is a dash.
**Why:** They answer the open questions (smooth? hot? hungry?) with one screenshot. The first second of every start does not count as slow: the
graphics chip is still getting ready. The display stays on while it moves, for the battery needs a quarter of an hour to say anything.

### D-784 Memory is given back
**Question:** The pictures of the last body (about 28 MB) are kept for the next exercise. Always?
**Choice:** Until iOS warns of low memory.
**Why:** The next body then takes a moment longer; an app that is closed in the middle of a workout is worse.

### D-785 Movement is proven by numbers, not by eye alone
**Question:** How does one see without a phone that nothing jumps?
**Choice:** `LifeTests` measures speed and change of speed of the place and of every joint and handle in all exercises at three paces;
`anatomy-strip.py` shows 16 moments of eight exercises.
**Why:** A jump of one picture is not seen in still pictures. Numbers see it, and only pictures show whether it looks like a lifter.

### D-786 Behind a sheet the body waits
**Question:** A sheet does not take the screen below it out of its window, and SwiftUI and iOS say nothing. The body went on with 30
pictures a second behind it. How does it notice?
**Choice:** `BodySurface` asks before each picture whether what was presented over its screen holds all of its frame. Then it draws nothing and
its clock looks only four times a second. A menu, a question or a low sheet changes nothing.
**Why:** No screen has to think of it, and where a sheet leaves the body free it goes on.

### D-787 Work that iOS refuses is no fault
**Question:** While an app leaves the screen iOS refuses work for the graphics chip. If that was the first picture of an exercise, the rest pose was
never made and the body stayed invisible; if it was the smaller copies of the relief, the muscles stayed black for all exercises.
**Choice:** The rest pose counts as made when a picture with it is finished without an error. The smaller copies are waited for (away from the main
thread); when they are refused the view loads again as soon as the app is in front.
**Why:** Locking the phone just after opening the workout is an ordinary thing to do.

### D-788 Two pictures on their way, not three
**Question:** iOS has three pictures for a view, one of them is on the screen. Asking for another one holds up the main thread.
**Choice:** With two on their way a beat is left out. A still picture tries again after 20 ms, for about a second.
**Why:** On a slow or hot phone the body gets slower, the buttons do not.

### D-789 What is not seen gives its memory back
**Question:** Another tab or the background: what stays?
**Choice:** The shadow map (4 MB) goes at once, the body and its pictures stay until iOS warns or another person is shown. A change of size keeps the
shadow map. An exercise that was tapped past is not made.
**Why:** Small and free of cost; the 28 MB would take a third of a second to come back.

### D-790 Every exercise as a picture in CI
**Question:** Ten pictures are compared with the page. And the other 27 exercises?
**Choice:** `AnatomyStillsTests` draws all 37 with both bodies, light and dark, as a list would show them, puts them on contact sheets and tests three
simple things: the corner is the page, somebody is there, the working colour is seen. No second set of 148 pictures in the repository.
**Why:** People look at the sheets; the ten pictures guard the numbers.

### D-791 The trial page says what to do
**Question:** The page showed numbers, but not how they come about, and two of them in words of a programmer.
**Choice:** One paragraph: what the fingers do, and the test itself (unplug, play, 15 minutes, screenshot). "Longest wait for a picture", "Time to draw a
picture", "Memory in use" in place of "Slowest picture", "Graphics chip, for each picture", "Memory of the app". A pause keeps the last number.
**Why:** On the cable of a Mac the battery tells nothing, and nobody guesses the 15 minutes.

### D-792 Release builds
**Question:** The app had only been built for tests. Does it build as it would go to people, and how big is it?
**Choice:** It did not: a helper of the gallery stood outside its `#if DEBUG`, on main too. Repaired here. Measured with a throwaway branch, not in every
run: 20.0 MB to download as one archive, 9.8 MB without the files of the bodies.
**Why:** One Mac job takes six minutes more for it; whoever prepares a release should add it.

### D-793 New poses, new numbers of the page
**Question:** D-798 and D-799 (body-native.md) changed the overhead extension and the bar of the pushdown. The look was compared with a page that had the old poses.
**Choice:** The poses were exported again into a copy of the page's folder; `anatomy-golden.mjs`, `anatomy-crop-golden.mjs` and the ten pictures were run from there.
Only these two exercises changed, and of the ten pictures only the ninth; the limits stay. The muscles were not baked again.
**Why:** To leave the two out would leave them unwatched from now on.

### Checked
The whole suite ran before feat/body-metal 8b1a763 was merged (run 53179099658: all but two UI tests green). On the merged code ran all unit tests and the UI tests
of the 3D body, the trial page and the flat figure (run 53188384946, green); the others did not run again. The 148 pictures of that run were compared with the page.
