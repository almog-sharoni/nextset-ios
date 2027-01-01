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

### D-705 MotionKit's four lifts are not changed here
**Question:** The reference was made with `coach.patch` (squat, goblet squat, chest press, curl).
**Choice:** Not applied. Tests compare these four with the reference's stored skeletons, and the other 33 also with poses computed live by MotionKit.
**Why:** The patch fails MotionKit's tests and needs a coach. With it applied to a copy, all 37 live lifts were within 0.5 mm.

### D-706 The golden file keeps a rotating sample
**Question:** All points of 370 pictures are 35 MB.
**Choice:** Every 32nd point, the start moving by 7 from picture to picture, so each point of a body is checked in 5 or 6 pictures; the full file can be made and checked by hand.
**Why:** 1.5 MB in the repository; the full run finds no larger difference than the sample's by more than 0.002 mm.
