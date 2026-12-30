# MotionKit

Exercise figures as 2D vector shapes, computed from a posed 3D skeleton. Foundation only, no artwork files, no GPU.

`Movement` (key poses + tempo + equipment) → `Pose` (solver, fixed bone lengths) → `MotionScene` → `FigureStyle` → `[Primitive]` (back to front).

```swift
let m = Movement.barbellBackSquat
let view = Projector(fitting: m, camera: Camera(yaw: 40, pitch: 8), size: V2(300, 300))   // keep m.extent while animating
let shapes = MotionRenderer.primitives(m.scene(at: phase), style: CapsuleStyle(), in: view)
```

World: +X = the lifter's left, +Y = up, +Z = the way the lifter faces, floor at y = 0, metres. Yaw 0 = from the front, 90 = the lifter's left side.

## A new look

Implement `FigureStyle` in its own file and add it to `FigureStyles.all`. `items(for:in:)` returns `DrawItem`s: one for each
thing that can be in front of or behind another thing. Everything inside an item is drawn in the given order, so shade and muscle
areas belong into the item of the limb they lie on. The engine sorts the items for any angle from their `volume`.

- Bones: `scene.pose[.elbow(.left)]`, `scene.pose[bone: .thigh(.right)]` (a `Frame`: `up` along the bone, `front`).
- Shared anatomy: `BodyForm(pose)[.thigh(.left)]` is a `Loft`: `outline(in:)`, `grown { }` (gaps, contours), `patch(area, in:, awayFrom: light)`
  (visible part of a skin area, or its shade side), `surface(t, degrees)`, `volume` (hand this to the `DrawItem`).
- Muscles: `MuscleMap.anchors(on: part)`, `anchor.path(on: body, in: view)`, `scene.role(of: group, on: side)`.
- Equipment: `EquipmentPainter().items(for:in:)`, or draw `Equipment.solid` yourself.

## A new movement

See `Movements/Library.swift`. Give the start and the turning point as `PoseSpec`; add a key in between only if a straight blend is wrong.
Check the numbers with `motion-render --only check --movement ID` (`miss` must be 0) and the picture with `--only frame`.

## Rendering

```
swift run -c release motion-render --style capsule --out DIR [--only phases|angles|small|frame|check|preview] [--movement ID]
NODE_PATH=... node scripts/svg2png.js DIR/*.svg
```
