# The Anatomy look in Swift

Look 1, "Anatomy", is the look of the 3D body (owner, 1 Jan 2027). This is everything of it that is not a shader:
the files, the reader, what moves, and what the shader gets. The shaders stand as a draft in
[anatomy-shaders.metal](anatomy-shaders.metal). The base (poses, skin, equipment) is [BODY_LAYOUT.md](BODY_LAYOUT.md).

Nothing here draws, and the app does not use it yet.

## Making the files again

The designer's folder (`src/`, `data/`) is the source. When it changes:

    cd Packages/MotionKit
    scripts/anatomy.sh <folder of the look>      # writes Tests/BodyKitTests/Fixtures
    swift test --filter BodyKitTests

It needs python3 with numpy and Pillow, node with the look's `node_modules`, and swift (or docker, `swift:6.2`).
The tool stops on a table or a muscle value it does not know. It does **not** see changes of the shaders: compare
`anatomy.js`, `head.js`, `studio.js`, `stage.js` and `life.js` with the draft and the Swift by hand. The committed files
are from the look after its last round through all exercises (1 Jan 2027), with the poses of feat/hands 3102251.

## Files

Per body (`man`, `woman`):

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

    var life = AnatomyLife(movement)                 // once per exercise; life.step(dt) every frame
    let moment = life.moment { BodySkeleton(movement.pose(atProgress: $0)) }
    table.effort(short: life.short, tense: life.load)
    poser.shapes = [(bulge, AnatomyShapes.bulgeValue(short: life.short)), (ribs, Float(life.chest))]
    var inputs = body.inputs(moment.skeleton, hands: BodyHands(movement), bar: bar)
    inputs.restSwelling(of: AnatomyShapes.resting(main: main, helping: helping), in: body)
    poser.pose(inputs)                               // or the same inputs in a compute pass
    let numbers = table.numbers(night: theme.night, bodyCorners: drawing.corners.count)
    let rods = AnatomyCapsule.all(moment.skeleton, body: body, hands: hands)

- **Life** (`life.js`): breathing, the load at the turning point, the eased movement, and a small lean (`moment.lean`)
  that the equipment in the hands must follow. `rightProgress` differs where the two arms do not move together.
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

## Joining with `BodyLook` (feat/body-metal)

| `BodyLook` | Anatomy |
|---|---|
| `shader`, `vertex`, `shadow`, `fragment` | the draft: `anatomyVertex`, `anatomyShadow`, `anatomyBody` |
| `light(dark:)` | `AnatomyTheme`: `key`, `sky`, `ground`, `rim` through `linear(_:)`, `shine`, `edge`, `shade`, floor |
| `parts` | triangles = `drawing.triangles`; tables = corners, head corners (`knotUp:` from `lyingMovements`); pictures = relief x3, fibres, head map; growth = ribs, bulge |
| `moment` | growth = (chest, chest), (bulge, bulge); `restSwelling`; numbers |

Missing in the protocol as it stood, to be decided by whoever joins them:

1. **The body file.** The look needs `anatomy-*.nsbody`, not the base's body; there is no place to say so yet.
2. **Pads** are computed by the base without the bellies (see above).
3. **Life**: `moment` gets a place on the path; Anatomy's place, lean and breath come from `AnatomyLife`, which keeps
   its own time.
4. The files move from the test fixtures to resources of the library.

## The Metal draft

Translated line by line, names of the GLSL in comments. Where it differs from the page: the shadow of the lamp is `lampAt`
of the base (soft 6 mm) instead of three.js's filter; `smoothstep` with falling edges is written out; derivatives are
taken before any branch; equipment and floor are given as functions in case the base's should be replaced.

It **ran on a processor**, compiled as C++ on top of `BodyShaders.common` of feat/body-metal (the way of that branch's
`scripts/body-shader-check.sh`, with pictures, smaller copies and derivatives added), with the files and the Swift of this
branch. Ten pictures at 780 x 920, both bodies, both pages, all four colours, against the page: eye within 0.1 mm, mean
difference 0.4 to 1.2 of 255, at most 0.7 % of the pixels differ by more than 24 (outlines, edges of shadows, fine fibres).
It was **not** compiled by Apple's compiler and never ran on a phone.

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
