# Decisions of body-base (3D bodies, the part below the look)

### D-700 BodyKit is a library target of the MotionKit package
**Question:** A target of `Packages/MotionKit` or a package of its own.
**Choice:** Target `BodyKit` and tool `body-pack` in `Packages/MotionKit`. No app target links it.
**Why:** It is the same subject and depends only on MotionKit; CI already runs this package's tests on Linux, so no workflow or `project.yml` changes.

### D-701 The binary body files are committed with the tests, uncompressed
**Question:** Where the converted bodies live and whether they are packed.
**Choice:** `Tests/BodyKitTests/Fixtures/body-*.nsbody`, about 1 MB each, not compressed. The JSON sources and the JavaScript stay outside the repository. The app gets the files as resources when a look is built.
**Why:** Nothing ships before the look is chosen. Uncompressed, a compute step binds the bytes as they are; the app download packs them to about half.

### D-702 What never changes is worked out by the tool, not on the phone
**Question:** Neighbour lists, swelling lists and taut places: computed at load or stored.
**Choice:** `body-pack` stores them, plus a table of the triangles at every point.
**Why:** Loading is a plain copy, and each step of a picture is a loop without dependences that can become a kernel with the same buffers.

### D-703 The processor computes the skin in Float, the rig in Double
**Question:** Precision of the Swift port.
**Choice:** Rig, angles and correction weights in Double; points, matrices and normals in Float, as a shader will.
**Why:** The difference to the reference stays under 0.1 mm for the same skeleton.

### D-704 Only what both looks share is ported
**Question:** The JavaScript has more in places that belong to one look.
**Choice:** Left out: the anatomy look's own muscle bellies and extra shapes, breathing, its switching off of the swelling for working muscles, textures, heads, colours, light, drawing of equipment, and the hand-picked first angles of the demo page.
**Why:** None of that may be built before the look is chosen.

### D-705 The reference moves with the corrected lifts
**Question:** The JavaScript data was made with a trial patch of four lifts (squat, goblet squat, chest press, curl) that failed MotionKit's tests.
**Choice:** The patch is not used. The four lifts are corrected in MotionKit (`lifts.md`), and the golden file is made from
poses exported from this MotionKit. All 37 exercises are compared, with stored and with live poses, without exceptions.
**Why:** One source for the poses. The data of the web page still has the trial patch until its poses are exported again.

### D-706 The golden file keeps a rotating sample
**Question:** All points of 370 pictures are 35 MB.
**Choice:** Every 32nd point, the start moving by 7 from picture to picture, so each point of a body is checked in 5 or 6 pictures; the full file can be made and checked by hand.
**Why:** 1.5 MB in the repository; the full run finds no larger difference than the sample's by more than 0.002 mm.

### D-707 What a compute step needs comes out of BodyKit as one value
**Question:** Matrices, shape weights and swellings were worked out inside `BodyPoser`; a Metal layer outside BodyKit could not get them.
**Choice:** `BodyInputs` (`BodyMesh.inputs`, `BodyStage.inputs`): the whole input of the passes. `BodyPoser` uses the same value.
A test runs the passes of `docs/BODY_LAYOUT.md` from the bytes of the file and `BodyInputs` alone, with the threads in a mixed order.
**Why:** The layout is now proven as far as it can be without a GPU.

### D-708 BodyKit is compiled for iOS in CI, but not linked
**Question:** No app target used BodyKit, so nothing said whether it builds for iOS.
**Choice:** `project.yml` names it as a product of the unit tests with `link: false`. The app does not contain it.
**Why:** One word, a few seconds, and it cannot rot before the look is chosen.
