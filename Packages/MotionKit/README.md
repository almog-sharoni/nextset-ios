# MotionKit

Exercise figures as 2D vector shapes, computed from a posed 3D skeleton. Foundation only, no artwork files, no GPU.

`Movement` (key poses + tempo + equipment) → `Pose` (solver, fixed bone lengths) → `MotionScene` → `FigureStyle` → `[Primitive]` (back to front).

```swift
let m = Movement.barbellBackSquat
let view = Projector(fitting: m, camera: m.camera(yaw: 40), size: V2(300, 300))   // yaw is held inside m.turn; below 90 pt it crops to the lifter
let shapes = MotionRenderer.primitives(m.scene(at: phase), style: EditorialStyle(), in: view)
```

World: +X = the lifter's left, +Y = up, +Z = the way the lifter faces, floor at y = 0, metres. Yaw 0 = from the front, 90 = the lifter's left side.

## A new look

Implement `FigureStyle` in its own file and add it to `FigureStyles.all`. `items(for:in:)` returns `DrawItem`s: one for each
thing that can be in front of or behind another thing. Everything inside an item is drawn in the given order, so shade and muscle
areas belong into the item of the limb they lie on. The engine sorts the items for any angle from their `volume`.

- Bones: `scene.pose[.elbow(.left)]`, `scene.pose[bone: .thigh(.right)]` (a `Frame`: `up` along the bone, `front`).
- Shared anatomy: `BodyForm(pose)[.thigh(.left)]` is a `Loft`: `outline(in:)`, `grown { }`, `rim(width) { }` (line that ends inside joints),
  `cut(range)` (clothes), `shade(...)`, `volume` (hand this to the `DrawItem`).
- Muscles: `MuscleMap.on(part)` gives `SkinRegion`s; `loft.visible(region, in: view)` is exactly the part that faces the viewer.
  `scene.role(of: muscle, on: side)` says whether it works.
- Parts that melt into each other (hip, shoulder) draw each other's visible muscles, so their order cannot hide one (`Cover`, `Pen.muscles`).
  An arm or leg names its `joint`: near it the depth comparison counts little.
- Hand weights have their own tones: `FillRole.handWeight`, `.handWeightShade`.
- Equipment: `EquipmentPainter().items(for:in:)`, or draw `Equipment.solid` yourself.

## A new movement

1. Copy the closest file in `Sources/MotionKit/Movements/` (standing: squat, pushdown; seated: chest press, pulldown; lying: DB bench;
   sled: leg press; hanging: pull-up; one side: row) and add the new value to `Movement.all` in `Library.swift`. The name must be the catalogue name.
2. Write the start `PoseSpec`: `hips` (height of the hip joints), `lean` (trunk forward; -90 = lying on the back), `spine`, `head`,
   `arms` = where the hand grips, direction of the handle, where the elbow points; `legs` = ball of the foot, `toeOut`, `kneeOut`.
   Knees on a pad: `LegSpec(.kneeling, ...)`. Hands fixed to the body: `in: .chest`. One side differs: `leftArm:`/`rightArm:`.
3. Turning point = `start.with { ... }`. Keys are `(0, start), (1, end)`; add one in between only if the way looks wrong.
   For exact paths use `adjust`: `Arc` (lever), `p.balance(bar, overZ:)` (bar over the foot), `p.aim(upperArm:, forearm:)` (free arm).
4. Equipment comes from the pose, so it cannot drift: `.barbell`, `.dumbbell`, `.bench`, `.pad`, `.beam`, `.handle`, `.cable`,
   `.hangingPulley`, `.weightStack(lift:)`. Say who touches a pad with `holds: .back / .seat / .feet`. Parts must not run through
   each other: leave 1 cm or put them end to end, otherwise there is no correct depth order.
5. `primary`/`secondary` muscles; `view` = resting angle where the working muscle is seen best; `turn` = range without a machine in the way;
   `still` = place on the path (0...1, standard 1) for thumbnails and for Reduce Motion: draw `m.scene(atProgress: m.still)`.
6. `targets`: at least three facts about good technique with numbers (joint angles, flat back, bar path). Take them from the coaching
   cue, not from what the first try gives.
7. `motion-render --style editorial --only check --movement ID` until it says `none`. It names the percent, the part and the millimetres:
   "misses its target" = arm or leg too short, move the hips or the grip; "away from pad" / "deep in pad" = move the pad;
   "goes into" = widen the machine; "swap" = two parts touch;
   "jumps" = a working muscle appears or vanishes from one degree or moment to the next: something is drawn in the wrong order. Never widen a limit or a tolerance to get `none`.
8. Look at it: `--only frame --size 460 --yaw 30,90,150 --movement ID`, then `--only small`. Hands closed? Working muscle visible and
   not hidden by a weight? Feet flat? Then run `swift test`.

## Rendering

```
swift run -c release motion-render --style editorial --out DIR [--only phases|angles|small|frame|check|steady|speed|preview] [--movement ID]
NODE_PATH=... node scripts/svg2png.js DIR/*.svg
```
