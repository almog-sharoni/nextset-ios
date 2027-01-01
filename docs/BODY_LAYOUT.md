# 3D bodies: BodyKit and the layout of its data

`Packages/MotionKit/Sources/BodyKit` moves two 3D bodies (man, woman) with MotionKit's poses on the processor:
file reader, rig (MotionKit's 19 bones to 46), joint corrections, muscle swelling, skinning, taut places, bar on
the back, normals, pads that meet the body, camera. Foundation and MotionKit only: no UIKit, no Metal, tested on
Linux. **Nothing here draws, and no app target links it yet.** The look is not decided.

## Making the files

```
cd Packages/MotionKit
swift run -c release body-pack <folder>/body-man.json Tests/BodyKitTests/Fixtures/body-man.nsbody
swift run -c release body-pack bench Tests/BodyKitTests/Fixtures/body-man.nsbody     # time per picture
node scripts/body-golden.mjs <folder of the JavaScript base> Tests/BodyKitTests/Fixtures/golden.bin
```

The JSON files and the JavaScript base are not in this repository. The golden file depends on MotionKit's poses: after a
change of a movement, export the poses again (`tools/pose-export`, `tools/pack_moves.py` of the base) and make it again,
or `livePosesGiveTheSameSkin` fails.

The two `.nsbody` files are made from MakeHuman's base mesh, targets and weights, which are released as CC0 1.0 (public
domain); none of MakeHuman's program code (AGPL) is used. The texts are in `Packages/MotionKit/LICENSES`. For now the files
live with the tests; the app gets them when a look is built.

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

**Choices for a Metal layer**

- Start without the compute step: `BodyPoser` needs about 0.4 ms per picture on a slow server processor. Copy
  `positions` and `normals` (16 bytes each, 333 KB together) into a shared buffer and draw. Move the passes to the GPU only
  if a phone shows that it saves heat.
- `position` and `normal` are read by the picture that is being drawn while the next one is computed: keep one pair per
  picture in flight (3), or one pair and a fence. `shape`, `bent`, `pulled`, `faceNormal` are needed once.
- Bind sections in the `device` address space; the offsets are multiples of 16. In the `constant` address space the
  simulator wants multiples of 256.
- Shaders use fast math by default: in pass 8 test the length before dividing, `normalize` of zero is not zero.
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
threads in a mixed order, and gets the points of `BodyPoser`. No shader has run yet.

A file with every point (`node scripts/body-golden.mjs <base> full.bin 1`, 35 MB, not committed) is checked with
`BODYKIT_GOLDEN=full.bin swift test --filter skinMatches`.
