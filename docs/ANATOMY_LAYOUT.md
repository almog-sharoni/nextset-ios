# The Anatomy look in Swift

Look 1, "Anatomy", is the look of the 3D body (owner, 1 Jan 2027). This is everything of it that is not a shader:
the files, the reader, what moves, and what the shader gets. `AnatomyLook` and `AnatomyDress` hand it to the drawing of
the app; the shader is `BodyShaders.anatomy` (`Anatomy/AnatomyShader.swift`). The base (poses, skin, equipment, the parts of
a look) is [BODY_LAYOUT.md](BODY_LAYOUT.md). No screen shows a 3D body yet.

## Making the files again

The designer's folder (`src/`, `data/`) is the source. When it changes:

    cd Packages/MotionKit
    scripts/anatomy.sh <folder of the look>      # writes Sources/BodyKit/Bodies
    swift test --filter BodyKitTests

It needs python3 with numpy and Pillow, node with the look's `node_modules`, and swift (or docker, `swift:6.2`).
The tool stops on a table or a muscle value it does not know. It does **not** see changes of the shaders: compare
`anatomy.js`, `head.js`, `studio.js`, `stage.js` and `life.js` with the shader and the Swift by hand. The committed files
are from the look after its last round through all exercises (1 Jan 2027), with the poses of feat/hands 3102251.

## Files

In `Sources/BodyKit/Bodies`, resources of the library. Per body (`man`, `woman`):

| File | What | man | woman |
|---|---|---|---|
| `anatomy-*.nsbody` | the body with the muscle bellies (format of BODY_LAYOUT.md, written by `body-pack`) | 1.04 MB | 1.05 MB |
| `anatomy-*.nsanat` | the drawn mesh of the muscles, tables, relief and fibre pictures | 3.50 MB | 2.82 MB |
| `head-*.nshead` | the head and its picture | 1.07 MB | 1.10 MB |
| sum | | 5.60 MB | 4.96 MB |

About 10.6 MB for both in the app, and the download is hardly smaller (they are packed already).

### The container (`.nsanat`, `.nshead`)

Little endian. Magic `NSAN` or `NSHD`, `uint32` version 1, ten `uint32` numbers, `uint32` count of sections, then per
section `char[4]` tag, `uint32` offset, stored length, plain length. Sections start at multiples of 16.

Pictures are packed plane by plane: every byte minus the byte above it, then raw DEFLATE (unpacked by
`AnatomyInflate`, plain Swift). `SUMS` holds a CRC-32 per plain picture for the tests.

`.nsanat` numbers: body (0 man, 1 woman), points of the body, drawn points V, triangles T, side of the relief maps
(2048), side of the fibre map (1024), muscles M (53).

| Tag | Content |
|---|---|
| `NAME` | muscle names, one per line |
| `MUST` | per muscle 20 bytes: `u8` muscle of MuscleKit (place in `Muscle.allCases`, 255 none), `u8` bone, `u16` 0, `f32` width, length (metres), tendon at start, at end |
| `VERT` | `u16[V]` body point of every drawn point |
| `INDX` | `u16[3T]` |
| `UVCO` | `u16[2V]` place in the unrolled picture |
| `STRP` `ALNG` `EDGE` | `u8` per body point: 1 + muscle on top, way along it, way to its edge |
| `RLF0` `RLF1` `RLF2` | relief: slope across, slope down, distance to the next groove (255 = 12 mm) |
| `FIBR` | fibre map, four planes: muscle number, way along, way across (high, low byte) |

`.nshead` numbers: body, points H, triangles, body triangles, 400000 (steps of an offset per metre), bits of the
height of the seam at the neck (`f32`), width and height of the picture, first point of the knot, its length.
Sections, per head point: `TRI_ u16` (a triangle of the body), `BARY u8[2]`, `OFFS i16[3]`, `NORM i16[2]`,
`TANG i8[2]`, `UVCO u16[2]`, `ZONE u8` (hair), `OWN_ u8`; `INDX u16`; `PMAP` three planes (slope, slope, cavity and
iris); for the woman `UPOF`, `UPNO`, `UPTA`: the knot when the head lies on a pad or the floor.

## Textures

All are read as plain numbers (never sRGB), rows from the top.

| Texture | Format | Size | Mipmaps | Memory | Sampling |
|---|---|---|---|---|---|
| 1, 2, 3 relief | `r8Unorm` | 2048 x 2048 | yes, made on the phone | 3 x 4 MiB (16 MiB with mipmaps) | linear, mip linear, anisotropy 8, clamp |
| 4 fibres | `rgba8Unorm` | 1024 x 1024 | **no** | 4 MiB | `read()` only, **never sampled**: a texel names a muscle |
| 5 head | `rgba8Unorm` | 1294 x 1227 (woman 1303 x 1229), alpha 255 | yes | 6.1 MiB (8.1) | as the relief |

About 28 MiB per person with mipmaps. Only one or two people are shown, so load one body at a time. GPU compression
(EAC, ASTC) is not used; see D-751. Unpacking takes about 0.17 s for one body on a Linux x86 machine (release build),
not measured on a phone: do it away from the main thread.

## Buffers

Buffers 0 to 2 are the base's (`Studio`, moved points, moved normals, as `float4`).

| Buffer | Content | Size |
|---|---|---|
| 5 | `AnatomyDrawing.Corner[]`, 16 bytes: `uchar4` zoneA (shorts, top, hair, sock), `uchar4` zoneB (sole, shoe, face or hair, calm towards the seam), `ushort2` uv, `ushort` body point, `ushort` 1 on the right | 14 095 (woman 13 539) |
| 6 | `AnatomyHead.Corner[]`, 80 bytes: `float4` share of three body points, offset, normal, tangent; `ushort4` the three points; `ushort2` uv; `uchar2` hair, own; `ushort` 0. `corners(knotUp:)` | 13 235 (15 913) |
| 9 | `AnatomyUniforms.numbers`, 131 `float4`, new for every picture | 2 KB |
| indices | `AnatomyDrawing.triangles`, `uint32`: the body below the seam (`bodyIndexCount`), then the head; head points follow the body's corners | 42 941 (48 033) triangles |

The head is placed by the vertex function from the moved body: normal from the three points, tangent from point 0 to
point 1 made square to it, then offset, normal and tangent in that frame. `AnatomyHead.pose` does the same on the CPU
(about 2 ms on the same machine) for tests.

### Buffer 9

| Row | x | y | z | w | GLSL |
|---|---|---|---|---|---|
| 0 | relief 1.25 | fibres 1 | tension 0...1 | night | `uRelief uFine uTense uNight` |
| 1 | side of the fibre map | left works | right works | body corners | `uSize uSides` |
| 2 | lines 1 | glow r, below 0: none | g | b | `uLines cGlow` |
| 3 + n | main 0/1 | helping 0/1 | fibres across | how short (1 rest) | `uMuscle[n]` |
| 67 + n | tendon at start | at end | colour runs out under cloth from | to | `uEnds[n]` |

n is the muscle number of the fibre map (0 none), 64 rows each. For a picture narrower than 320 points call
`detail(points:)`: fewer fibres, flatter relief, fainter lines. Glow is a second tone of the main colour; only the
yellow workout colour has one.

## Every picture

`BodyEffort` is what the muscles do: place on the path, how short the working muscle is, its tension, the chest.
A still picture is at a place on the path: short = u where the lift comes first (`tempo.liftFirst`), else 1 - u; tension 1, chest at
rest. A living body (`Body3DPicture.life`) takes all of it from `AnatomyLife`:

    var life = AnatomyLife(movement)                 // once per exercise
    life.advance(seconds)                            // the time since the last picture, any length
    picture.life = life                              // BodyScene and Body3DFigure do the rest:
                                                     // BodyStage.moment(life), dress.grow and dress.numbers with BodyEffort(life)

- **Life** (`life.js`): breathing, the load at the turning point, the eased movement, and a small lean of standing lifts, up to
  9 mm at the shoulders. `BodyStage.moment(_:)` turns the equipment with the lean, and gives the right dumbbell the place of the
  right arm where that arm is a little late (`rightProgress`), so nothing leaves a hand.
- It is a body that goes on, not a loop that is played again: two repetitions are never quite the same, and there is no seam.
  `start(from:)` goes on from a still picture (awake after 0.7 s); a pause simply stops calling `advance`.
- **Extra shapes**: `ribs` moves the chest with the breath, `bulge` lifts a working muscle more the shorter it is.
- **Switch of swelling**: where a muscle works, the base's swelling of it (biceps, triceps, hamstrings, forearms) is set
  to 0, because the bulge does that now.
- **Pads** must meet this body: pose with `bulge` at `bulgeValue(short: 0.5)` and the same swellings off before
  `BodyPads.meet`.
- **Capsules** are the soft shadows of limbs on the body (`uCapA`, `uCapB`), 16 places, fill the rest with a rod far
  below. The Studio block of feat/body-metal has `rodA`, `rodB` for them.

## Light, tones, camera

`AnatomyTheme.light` and `.dark` carry `THEMES` of `stage.js`: body tones, gear colours (in the order of
`Equipment.Kind`, which is also that of `GearMesh.kinds`), lamps as colour and strength, shine, edge, shade, floor, night.
`AnatomyTheme.lamps(yaw:)` turns the three lamps with the camera; the static `shadow` values are the shadow camera's.
The camera is 22 degrees from top to bottom; framing is `BodyFraming` (the base, the same as `src/frame.js`), the first
angle of each exercise is `AnatomyLook.angles` (`cameras.js`), not MotionKit's.

## In the drawing of the app

| `AnatomyLook` | |
|---|---|
| functions | `anatomyVertex`, `anatomyShadow`, `anatomyBody`; equipment and floor of the page: `anatomyGearFragment` (gloss by kind: `AnatomyTheme.gearGloss`), `anatomyFloorFragment` |
| light, tones | `AnatomyTheme`; only main, helping and the glow come from the app (`VisualColors.body3D`; glow: the plate yellow, for the yellow workout alone) |
| first angle | `AnatomyLook.angles`, not MotionKit's. The ranges a finger may turn in are MotionKit's |
| shadow map | 1024 pixels, soft 6 mm |

| `AnatomyDress` | |
|---|---|
| body | `anatomy-*.nsbody` |
| tables, pictures | corners (5), head corners (6, `knotUp:` from `lyingMovements`); relief x3, fibres, head |
| growth | ribs, bulge: values (0, 0, bulge, bulge), and `restSwelling` |
| rods | `BodyCapsule.all` |

Small pictures (`Body3DPicture.points`, set by the view and by the stills): under 320 points less detail (`AnatomyUniforms.detail`), up
to 92 points the close crop (`BodyDress.crop(in:)`, `AnatomyCrop`). Not ported from the page: the camera that sways and its first
turn of 26 degrees. The app's camera stands still until a finger moves it.

## How it moves

`GLM=<folder> python3 scripts/anatomy-strip.py <build> <out.jpg>` draws one repetition in 16 pictures for eight exercises, with the app's scene,
life and shader, and writes seconds, place, tension and chest below each. `LifeTests` measures all 37 exercises for 30 s at 60, 30 and
20 pictures a second:

| | |
|---|---|
| fastest lift, lowering | 1.10 and 0.64 paths a second: the way down takes its time |
| a step against the one before, at 30 a second | at most 0.34 % of the path anywhere, 0.24 % where one repetition ends |
| past both ends | at most 0.08 % of the path: it settles, it does not bounce |
| fastest point of the skeleton | 2.1 m/s (the turning dumbbell of the seated curl) |
| equipment leaves the hands by | nothing |

The shader was translated line by line, names of the GLSL in comments (`docs/anatomy-shaders.metal` is the first draft, kept as it
was; the text that is used is in the package). Where it differs from the page: the shadow of the lamp is `lampAt` of the base
instead of three.js's filter; `smoothstep` with falling edges is written out; derivatives are taken before any branch.

## The ten pictures

`Tests/NextSetTests/AnatomyPictures` holds ten pictures of the page (780 x 920, both bodies, both pages, all four colours) and
a list of what they show. Two things draw the same and compare, as the mean of the largest difference per pixel:

- `GLM=<folder> python3 scripts/anatomy-pictures.py <build> <out>`: the real shader text as C++ on Linux. Mean 0.43 to 1.14 of 255,
  at most 0.7 % of the pixels differ by more than 24 (outlines, edges of shadows, fine fibres).
- `AnatomyPicturesTests` in the app's unit tests: Metal in the simulator. Mean 0.32 to 0.86,
  at most 0.6 % beyond 24 (simulator of Xcode 26 on GitHub's Mac).

Both fail when a picture is more than 0.1 further from the page than the list says (`near`). Tried on Linux by breaking the look: no
glow, no muscle bellies, no tension, and the helping muscles in the main colour all fail. After a wanted change of the look
or of a pose, render the page's pictures again, or write the new numbers into the list.

`AnatomyStillsTests` draws all 37 exercises with both bodies in light and dark at their telling moment (`stills-light-1.jpg` and so on, 148 pictures). On
Linux the same 148 were compared with the page itself: mean 0.35 to 1.27 of 255, at most 0.64 % beyond 24.

## What is proven

`anatomy-golden.mjs` runs the page's own JavaScript (its stage, life and view) for all 37 exercises at 5 moments and
both bodies; `AnatomyTests` holds the Swift against it.

| Compared | Largest difference |
|---|---|
| body points (every 32nd, shifting) | 0.072 mm |
| head points | 0.071 mm |
| pads | 0.053 mm |
| capsules | 0.0002 mm |
| `uMuscle`, `uEnds`, `uTense`, `uSize`, `uSides`, `uLines`, lamps, relief, fine | 4e-8 |
| breath, load, place on the path, lean | 1e-16 |
| normals (stored as a byte per axis) | 0.38 degrees |

With the same poses as the page. With MotionKit's own poses, as the app computes them, points differ by up to 1.6 mm
(leg extension), because the page reads joints from a table between 17 steps. Cut of the head, the corner tables
(one step of a byte), the fibre map's pixels and every tone and gear colour are compared too.

Not ported: the page's dragging.

In the simulator (`Body3DTrialUITests`): the trial page moves, turns and comes back, its switch outlives a restart and puts the
body into the workout, without Metal both show the flat figure; light and dark, English and Hebrew. Not proven before a real iPhone has
shown them: smoothness, time of the graphics chip, heat and battery. The simulator's numbers on the page say nothing about them.

## Small still pictures

Up to `AnatomyCrop.widestPoints` (92) a still picture moves close to the working muscle; a wider one shows the whole
lifter (`BodyFraming`). Once per exercise and body:

    let crop = AnatomyCrop(movement, body: body, drawing: file)
    let u = TellingMoment.progress(of: movement)              // also for lists, widgets, Reduce Motion at any size
    let shot = crop.still(movement, points: 48)               // AnatomyLook.angle(of:) unless yaw and pitch are given
    let eye = BodyEye(shot, yaw: angle.x, pitch: angle.y, fieldOfView: 22, aspect: 1)

and `detail(points:)` on the numbers. `near(_:yaw:pitch:points:)` is the page's `near()` alone, compared for all 37
exercises and both bodies at 48, 92 and 160 points: within 0.2 mm with MotionKit's poses
(`scripts/anatomy-crop-golden.mjs`). `still` adds the few changes of `AnatomyCrop.corrections`. `TellingMoment` does not
belong to the look. The angle is never held inside `Movement.turn`: that is the flat figure's range.
