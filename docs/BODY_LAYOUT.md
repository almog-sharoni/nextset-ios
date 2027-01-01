# 3D bodies: BodyKit and the layout of its data

`Packages/MotionKit/Sources/BodyKit` moves two 3D bodies (man, woman) with MotionKit's poses on the processor:
file reader, rig (MotionKit's 19 bones to 46), joint corrections, muscle swelling, skinning, taut places, bar on
the back, normals, pads that meet the body, camera. `BodyKit/Drawing` adds what a drawing step needs: the list of
passes, the equipment as triangles, cameras and lamps as matrices, the text of the shader. Foundation and MotionKit only:
no UIKit, no call of Metal, tested on Linux.

`App/NextSet/DesignSystem/Body3D` draws it with Metal ("Drawing" below). **Nothing in the normal app shows it yet.** The look
is not decided; until then the bodies have a plain one (`NeutralLook`).

## Making the files

```
cd Packages/MotionKit
swift run -c release body-pack <folder>/body-man.json Sources/BodyKit/Bodies/body-man.nsbody
swift run -c release body-pack bench Sources/BodyKit/Bodies/body-man.nsbody     # time per picture
node scripts/body-golden.mjs <folder of the JavaScript base> Tests/BodyKitTests/Fixtures/golden.bin
```

The JSON files and the JavaScript base are not in this repository. The golden file depends on MotionKit's poses: after a
change of a movement, export the poses again (`tools/pose-export`, `tools/pack_moves.py` of the base) and make it again,
or `livePosesGiveTheSameSkin` fails.

The two `.nsbody` files are made from MakeHuman's base mesh, targets and weights, which are released as CC0 1.0 (public
domain); none of MakeHuman's program code (AGPL) is used. The texts are in `Packages/MotionKit/LICENSES`. They are
resources of BodyKit (2.1 MB in the app).

## The file (`.nsbody`, version 1, little endian)

Header, 32 bytes: `NSBD`, then uint32 version, body (0 man, 1 woman), points V, triangles T, units per metre
(12000), float32 `distance` (metres of 127 steps of a zone or muscle byte), number of sections.
Then per section 16 bytes: four-letter tag, offset from the start of the file, length, bytes per element.
Every section starts on a multiple of 16, so the whole file can be one `MTLBuffer` and each section a
`setBuffer(_:offset:index:)` (`BodyMesh.data`, `BodyMesh.ranges`).

| Tag | Element (as in a shader) | Count | Content |
|---|---|---|---|
| `RPOS` | `packed_short3` | V | rest pose with closed hands, units |
| `TRIS` | `ushort[3]` | T | corners |
| `BONE`, `WGHT` | `uchar[6]` | V | skin bones and their weights; the weights add up to 255 |
| `ZONE` | `uchar[6]` | V | shorts, top, hair, sock, sole, shoe: signed distance, 128 = border |
| `MUSC` | `uchar[16]` | V | the muscles of MuscleKit in `Muscle.allCases` order, same coding |
| `OPIX`, `OPPS` | `ushort`, `packed_short3` | O | the points that differ when a hand lies flat, and where they are then |
| `BIND` | `float[12]` | 21 | rest joints (`BodyRig.bindNames`): origin, rotation row by row (processor only) |
| `CTAB` | `uint[8]` | 11 | per joint: joint, shapes k, points n, first of `CIDX`, first of `CSHP`, first of `CMAP` for the map, for the lower limits, for the upper limits |
| `CIDX` | `ushort` | | points of a correction |
| `CSHP` | `char` | n·k·3 per table | offsets in units, times weight / 127 |
| `CMAP` | `float` | | k x features matrix, k lower and k upper limits (processor only) |
| `NBST`, `NBTO` | `uint`, `ushort` | V+1, | neighbours of point v: `NBTO[NBST[v] ..< NBST[v+1]]` |
| `VFST`, `VFTR` | `uint`, `ushort` | V+1, 3T | triangles at point v |
| `SWEL` | `uint[4]` | 4 | per swelling muscle: which (`BodyShape.swelling`), first, count, 0 |
| `SWIX`, `SWDR` | `ushort`, `packed_float3` | | points, and their direction times share in metres |
| `TAUT` | `uint[4]` | 2 | rounds, first, count, 0 |
| `TTIX`, `TTKS` | `ushort`, `float` | | points that are evened out, and how strongly |

## One picture

World: metres, +X the lifter's left, +Y up, +Z forward, floor at 0. Working buffers are `float3` (16 bytes,
`SIMD3<Float>` in Swift): `shape`, `bent`, `position`, `normal` (V), `pulled` (largest count of `TAUT`),
`faceNormal` (T).

**On the processor, per picture** (small; it stays there): `BodyStage.inputs(atProgress:)` or `BodyMesh.inputs` gives
`BodyInputs`, about 2.5 KB: 46 matrices (`float[12]`: three rows of rotation and translation), the weights of the k
shapes of each of the 11 tables one after another (already divided by 127), the swelling left and right for each row of
`SWEL`, which hands lie flat, the bar on the back (y, z, radius) and the joint angles.

**Passes**, in `BodyPoser` one loop each, in a shader one kernel each. A serial compute encoder gives the order.
No pass writes a point twice (`LayoutTests`), so there are no atomics.

| # | Threads | Does |
|---|---|---|
| 0 | only when the flat hands change | `shape = RPOS / 12000`, then `shape[OPIX[i]] = OPPS[i] / 12000` for the hands that lie flat (`rest.x > 0` is the left) |
| 1 | V | `bent = shape` |
| 2 | n, one dispatch per table | `bent[CIDX[i]] += sum over k of weight[k] * CSHP[i·k]` |
| 3 | count, one per muscle | `bent[SWIX[i]] += (rest.x > 0 ? left : right) * SWDR[i]` |
| 4 | V | `position = sum over 6 of WGHT * (matrix[BONE] * (bent, 1)) / 255` |
| 5 | count, two dispatches per round | `pulled[q] = p + (mean of the neighbours - p) * TTKS`, then `position[TTIX[q]] = pulled[q]` |
| 6 | V, only with a bar on the back | push the trunk behind (`rest.y >= 0.36`, `rest.z <= 0`, `abs(x) <= 0.28`) out of the bar, `BodyPoser.press` |
| 7 | T | `faceNormal = cross(b - a, c - a)` |
| 8 | V | `normal = normalize(sum of faceNormal[VFTR])`, zero stays zero |

A drawing step reads `position`, `normal`, `TRIS` (`drawIndexedPrimitives`, uint16), `ZONE`, `MUSC`.

**For a Metal layer**

- `position` and `normal` are read by the picture that is being drawn while the next one is computed: one pair per picture
  on its way (3). `shape`, `bent`, `pulled`, `faceNormal` are needed once.
- Bind sections in the `device` address space; the offsets are multiples of 16. In the `constant` address space the
  simulator wants multiples of 256.
- Shaders use fast math by default: in pass 8 test the length before dividing, `normalize` of zero is not zero.
- The simulator cannot start a number of threads that is no multiple of a group: whole groups are started, and every
  kernel leaves when `i >= n[0]`.
- `BodyMesh` keeps the bytes of the file and unpacked copies for `BodyPoser`, about 3 MB per body. Load one body at a time.
- About 3 % of the points are collapsed: all their triangles together are specks under 0.1 square millimetres in every
  pose, so their normals are noise but cannot be seen.

## Around a picture

- `BodyStage` does it all for one `Movement`: hands, pads, camera, then `pose(atProgress:)` returns the equipment.
- `BodyPads.meet`: pads move at most 3 cm to meet each body; once per exercise and body.
- `BodyFraming`: the points to hold and the camera for an angle; in the squat it follows the lifter down. The
  angle is MotionKit's `view`, inside `turn`.

## Proof

`BodyKitTests` compares with numbers of the JavaScript base for all 37 exercises, both bodies, 5 places on the path.
`golden.bin` keeps every 32nd point, starting at another point from picture to picture, so every point is checked in 5
or 6 pictures. The numbers are stored as whole units of 1/12000 m; rounded the same way, 3 or 4 in 10,000 come out as the
unit next to it, none further away. With poses computed live the largest difference is 0.41 mm, because the reference reads
its poses from a table of 17 steps.

`aComputeStepCanWorkFromTheFile` runs the passes above from the bytes of the file and `BodyInputs` alone, with the
threads in a mixed order, and gets the points of `BodyPoser`. `Body3DTests` (app, simulator) does the same with the
real kernels for 37 exercises, both bodies and 3 places; `scripts/body-shader-check.sh` runs the text of the shader on
Linux as C++ and draws a picture, without proving that Metal accepts the text.

A file with every point (`node scripts/body-golden.mjs <base> full.bin 1`, 35 MB, not committed) is checked with
`BODYKIT_GOLDEN=full.bin swift test --filter skinMatches`.

## Drawing

`Body3DView(movement, person:)` is a SwiftUI view around one `MTKView` (`BodySurface`), which owns the clock and the
camera. `BodyWorkshop` compiles the shader of a look once and builds a `Body3DFigure` (one body in one exercise) away
from the main thread. `Body3DFigure.draw` encodes one picture: compute step, shadow map (1024), then body, equipment and floor
with 4 samples per pixel. `BodyStills` draws the same scene off screen to a `UIImage` or PNG: for lists, and as files for
widgets, which cannot use Metal.

- **Colours**: `VisualColors.body3D`, tokens only. The shader computes in linear light and ends with the exact sRGB curve; the
  target is `bgra8Unorm` tagged sRGB, so a clear edge mixes with the page as everything else in the app.
- **Floor**: only shade, premultiplied black of the look; it fades out with the distance and towards the edge of the picture, so any page can be behind it and no frame shows.
- **Muscles**: `BodyMesh.work` takes the largest stored distance of the main and of the helping muscles; the border is one
  pixel or 2 mm wide, whichever is more.
- **Pace**: 30 pictures a second, 60 while a finger turns it or it still spins; 20 and 30 in Low Power Mode or when the phone
  is hot. Standing still it draws only when something changes. Off screen or with the app behind, none.
- **Covered**: iOS does not say that a sheet or another screen lies over a view, and not always that a view has been scrolled
  away. So a running body looks whether any of it can be seen; if not, it draws nothing and looks again 4 times a second. A
  menu, a question and a low sheet do not stop it.
- **Main thread**: never waits for iOS. With two pictures on their way the next one is left out; a still one comes 20 ms later.
- **Leaving the app**: iOS refuses work on the graphics chip then. A body that was being loaded is loaded again when the app is
  back; the rest pose counts as made only when the chip has reported it. Stills can be made only while the app is in front.
- **Memory**: a hidden body gives back what depends on its size; the shadow map is taken over when the size changes.
- **Reduce Motion**: stands still at `Movement.still`, and does not spin on.
- **Fallback**: `Body3DView` shows the view it was given (today's figure) when there is no Metal, a shader does not compile, a
  file is broken, memory is missing, or two pictures in a row fail.
- **Times**: signposts `load`, `picture`, `chip` (subsystem NextSet, category Body3D) for Instruments; `-body3d stats` shows
  pictures a second, milliseconds of processor and graphics chip, and memory.

### Measured

In the simulator of CI, which draws with a shared Mac and calls itself `apple2`: the compute step differs from BodyKit by at most
0.0009 mm; a picture takes about 0.6 ms of the processor at 1206 x 1200, 30 pictures a second are reached, and the app
uses 53 MB with a moving body in the gallery. Its times for the graphics chip are not to be trusted, and it reports 0 MB for Metal. Memory
that exists only inside a tile (`memoryless`) is replaced by ordinary memory there. Only a phone can tell heat, real
times and memory: `-body3d stats`, and Instruments with the signposts.

### Fingers

`BodyTouch.sideways`, the default: the first movement decides, once per touch. More sideways than up or down turns the body (any
angle, with a short spin); up or down is left alone, so a list scrolls. Two fingers zoom (0.85 to 3.2), a double tap goes
back. A single tap does nothing. `.free` also tilts, for a screen of its own. `.none` lets everything through.

On the workout screen:

- The recognisers belong to the body's own view. A touch that starts on the block never reaches them, so the sideways slide of
  the number dial is not theirs, and a slide that starts on the body never reaches the dial.
- The swipe down on the person (80 points, workout aside) is handed on: `Body3DView.onSwipeDown`. The view needs to know it because
  only one recogniser may decide between "turn" and "down".
- The contract of that screen says that a sideways swipe outside the block does nothing. Turning the body changes this:
  the owner has to agree before the body goes there, or the screen uses `.none` or passes the swipe down only.

The way of a finger is measured from where it came down (`shouldReceive`), not with the recogniser's `translation`, which is zero
when it asks whether it may begin. A finger that rests for 0.08 s before it leaves gives no spin. `Body3DUITests.testTurning`
repeats turn, vertical slide and double tap, because such faults show only now and then.

### A look

`BodyLook` is all that differs between one look and another: the text of its surface function, its lamps, its field of view, and, if
it needs them, its own triangles, up to 4 tables, pictures, lists of points that grow, and numbers per picture. To put one in,
write one type and pass it to `Body3DView(look:)`; poses, skin, equipment, floor, camera, fingers, stills and tests stay.

| Member | Anatomy | Sculpture |
|---|---|---|
| body file | its own, packed with its muscle bellies (`body-pack`) | the same as now |
| `shader` / `fragment` | skin-less muscle: relief, fibres, tendon colour per muscle | stone or clay: one map, baked shade, warm areas |
| `vertex`, `parts.triangles` | own vertices with places on the pictures, seams, and its own head; finds the moved point through a table | a finer mesh: each point is three weights on a body triangle plus an offset along the normal |
| `parts.tables` | place and point number per vertex; 16 muscles | weights and offsets; baked light per point, for each exercise |
| `parts.pictures` | 3 reliefs of 2048 (with smaller copies), the map of the fibres (`smaller: false`, read pixel by pixel) | one map of fine relief |
| `parts.growth` | bellies of the working muscles, breathing | breathing |
| `moment(_:)` | sets `inputs.swelling` to 0 for muscles whose own belly swells; table of 64 rows: tone and tension per muscle | how warm each area is, where hands and bar touch |
| `fieldOfView` | 22 | 17 |
| `light(dark:)` | own numbers | own numbers, harder key |

What still has to be built for them: a reader for their pictures (ASTC files instead of raw bytes; `BodyLookPicture` has only
grey and RGBA now), `body-pack` for Anatomy's body and Sculpture's fine mesh, and a place for the body file in `BodyLook`, because
`BodyWorkshop` reads the two neutral ones. A look that grows points cannot run with `skin: .cpu`.
