# MotionKit

Three targets: **MotionKit** (moving exercise figures, below), **BodyMapKit** (front and back muscle map, badges, weekly
ramp; mock-ups in `Mockups/`) and **MuscleKit** (which muscles an exercise works: the one table both drawings read).
Beside them **BodyKit** moves 3D bodies with the same poses and holds their look (`docs/BODY_LAYOUT.md`, `docs/ANATOMY_LAYOUT.md`); the app draws them with Metal.
Data from others (CC0 body shapes): `LICENSES/`.
Both drawing targets have a type called `VectorPath` of their own; write `MotionKit.VectorPath` where you import both.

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

## Muscles

`MuscleKit/MuscleUse.swift` is the only place that says what works: main and helping muscles per seeded exercise ID, and a
fallback by `MuscleGroup` for custom exercises. `Movement.muscles` and `MuscleFocus.of(exerciseID:group:)` both read it.

## Looking a movement up

`Movement.for(exerciseID:)` for a seeded exercise (nil when none is drawn yet). For an own exercise let the user pick from
`Movement.all`, store `movement.id` (kebab-case catalogue name; never changes) and get it back with `Movement.withID(_:)`;
its badge is `MuscleFocus(movement.muscles)`.

## How to add a movement

1. Copy the closest file in `Sources/MotionKit/Movements/` (standing: squat, pushdown; seated: chest press, pulldown; lying: DB bench;
   sled: leg press; hanging: pull-up; one side: row). One movement per file.
2. Register it with one line in the list of your batch, not in `Library.swift`: `LibraryUpper.swift` (chest, back,
   shoulders), `LibraryArms.swift` (biceps, triceps, forearms) or `LibraryLegs.swift` (legs, glutes, trunk). People who
   work side by side each keep to their own list.
3. The name must be the catalogue name (`SeedData`), the id the same in kebab case. Muscles are not written in the
   movement: they come from `MuscleUse`, which already has every seeded exercise. Only a movement without a seeded
   exercise (like "Barbell Back Squat") needs a line in `MuscleUse.unseeded`.
4. Write the start `PoseSpec`: `hips` (height of the hip joints), `lean` (trunk forward; -90 = lying on the back), `spine`, `head`,
   `arms` = where the hand grips, direction of the handle, where the elbow points; `legs` = ball of the foot, `toeOut`, `kneeOut`.
   Knees on a pad: `LegSpec(.kneeling, ...)`. Hands fixed to the body: `in: .chest`. One side differs: `leftArm:`/`rightArm:`.
5. Turning point = `start.with { ... }`. Keys are `(0, start), (1, end)`; add one in between only if the way looks wrong.
   For exact paths use `adjust`: `Arc` (lever), `p.balance(bar, overZ:)` (bar over the foot), `p.aim(upperArm:, forearm:)` (free arm).
6. Equipment comes from the pose, so it cannot drift: `.barbell`, `.dumbbell`, `.bench`, `.pad`, `.beam`, `.handle`, `.cable`,
   `.hangingPulley`, `.weightStack(lift:)`. Say who touches a pad with `holds: .back / .seat / .feet`. Parts must not run through
   each other: leave 1 cm or put them end to end, otherwise there is no correct depth order.
7. `view` = resting angle where the working muscle is seen best; `turn` = range without a machine in the way;
   `still` = place on the path (0...1, standard 1) for thumbnails and for Reduce Motion: draw `m.scene(atProgress: m.still)`.
   `small:` = what a picture below 90 pt is fitted to: `.withPlates` (machine plates near the head), `.fromHips` (standing, weight overhead).
8. `targets`: at least three facts about good technique with numbers (joint angles, flat back, bar path). Take them from the coaching
   cue, not from what the first try gives.
9. `motion-render --style editorial --only check --movement ID` until it says `none`. It names the percent, the part and the millimetres:
   "misses its target" = arm or leg too short, move the hips or the grip; "away from pad" / "deep in pad" = move the pad;
   "goes into" = widen the machine; "swap" = two parts touch;
   "wrist bends sideways" = a fist stays square to its handle, so a slanted forearm bends it: end `adjust` with
   `p.squareWrists(to:)` (turns the handle; draw the handle along `c.pose.handle`) or move the grip, and keep it with a
   `.wrists(within:)` target (a 3D body shows what the flat drawing hides);
   "jumps" = a working muscle appears or vanishes from one degree or moment to the next: something is drawn in the wrong order. Never widen a limit or a tolerance to get `none`.
   `check` draws every degree; `swift test` scans coarse first (under a minute), so run both.
10. Overview of the whole library (thumbnails at 64 pt light and dark, start and turning point of each): `--style editorial --only catalog`; a preview of everything stays under 15 MB with `--only preview --yaws 11 --steps 11`.
11. Look at it: `--only frame --size 460 --yaw 30,90,150 --movement ID`, then `--only small`. Hands closed? Working muscle visible and
   not hidden by a weight? Feet flat? Then run `swift test`.

