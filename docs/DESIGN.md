# NextSet design contract

This file is binding for every screen. The drawings it was made with are the target; where a drawing and this text differ, this text wins. Numbers in brackets, such as [11] or [11b], are the numbers of the drawings. The drawings are not part of the repository; the shared parts are shown by the design gallery (`-uiTestingDesign <page>`, `DesignGalleryUITests`).

Order of authority: `docs/SPEC.md`, then this file, then `docs/DECISIONS.md` for behaviour this file does not mention. Section 12 lists the built decisions that change.

**Not verified yet:** the Hebrew needs one read by a native speaker. The drawings use Open Runde and Rubik in place of the system fonts.

## 1. Principles

1. **Light.** The page is white (almost black in dark). No coloured washes, no nested cards, no borders around content. Space separates things.
2. **A person welcomes you.** Today, the workout, the end, one exercise and the plan show a person or the body. No screen is only a table, except Settings and lists.
3. **Colour means "this workout".** Its colour appears on the plate behind the person, the main button, the current set and text links. Nowhere else. Where no workout is meant (Progress, library, settings, first start, rest day) the controls are black (white in dark) and muscles are green.
4. **One thing at a time.** One exercise on the workout screen. One main button per screen. Everything else is text, or behind "…".
5. **One tap repeats the last set.** The numbers shown are what you did last time, or the recommended increase.
6. **Nothing moves under the thumb.** Numbers, plus and minus, the big button, Undo: always in the same place.
7. **Nothing is lost.** A question waits. Every logged set, every answer and every delete has Undo. Ending with open sets asks first.
8. **Few words, everyday words.** No "RIR", "1RM", "volume" or "suggestion" on a screen. A sentence says why and what now.
9. **Never colour alone.** Every state also has a tick, a number or a word.
10. **System parts stay system parts** (section 4.1).

Never suggested, drawn or listed: deadlifts, and the hip abduction and adduction machines.

## 2. Tokens

The palette is "Fresh Plates", chosen by the owner on 1 Jan 2027 (D-620). The numbers are in `App/Shared/Design/Neutrals.swift` and `WorkoutColors.swift`; SwiftUI names in `Theme`. `Assets.xcassets` has only the accent (`ink`) and the colour of the launch screen (`page`). Every value below is light / dark.

### 2.1 Neutral colours

Contrast is given on `page`.

| Token | Light | Dark | Used for | Contrast |
|---|---|---|---|---|
| `page` | #FFFFFF | #0B0D11 | background of every screen |  |
| `surface` | #F4F6F8 | #181C22 | forms, menus, messages in a form; grouped rows, so that they keep an edge on white |  |
| `sheet` | #FFFFFF | #14171C | sheets |  |
| `soft` | #EEF1F4 | #21262E | fill of everything you can tap that is not the main button |  |
| `soft2` | #DEE3E9 | #323944 | empty progress, switch off |  |
| `line` | #E5E9EE | #272D36 | 1 pt line between rows |  |
| `chosenSegment` | #FFFFFF | #454E5B | chosen part of a segmented control |  |
| `ink` | #0D1117 | #F4F7FA | text, icons, numbers | 18.9 / 18.1 |
| `sub` | #57606C | #A8B1BE | second line, units, reasons | 6.4 / 9.0 |
| `faint` | #A7B0BC | #66707E | chevrons, order handles, the outline of a waiting set. Never on a number, a "–" or a starting value; those are `sub` | 2.2 / 3.9 |
| `destructive` | #C4003A | #FF8AA0 | delete, discard; always with an icon and a word | 6.2 / 8.7 |

A message that floats over the page (Undo) is `sheet` in light and `soft` in dark. The launch screen is `page`, and so are Home Screen widgets in light; in dark they are the dark `surface`. The Live Activity is the dark `page`.

### 2.2 Workout colours

Every plan day has one of the 10 plate colours. **The stored hex (#C8202F, #1550C0, #F4B400, #0B7A3E, #6F42C1, #E8590C, #0E8C8C, #D6336C, #495057, #8B5E34) is only the identity of a plate.** What is drawn is the set below, so old plans, workouts, backups and widgets have the new colours without any change to the data. Where no workout is meant the set is *plain*: the controls are black (white in dark) and the muscles of a person green. The names are those of the palette, except `bright` and `deep` (there `blockBright`, `blockDeep`).

| Role | red (Upper A) | blue (Lower A) | yellow (Upper B) | green (Lower B) | plain (no workout) |
|---|---|---|---|---|---|
| `disc`: plate behind the person | #FFEAE9 / #26161A | #E2EBFF / #11182B | #FFFAE0 / #1E1B0D | #E8F8EE / #13211E | #EEF1F4 / #1A1F26 |
| `rim`: ring of that plate | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #FFD91F / #FFDC33 | #14C27C / #1FC985 | #CBD2DA / #3E4753 |
| `waiting`: plates of the bar still to do, the empty part of a progress ring | #FFBEBC / #68272E | #A6C2FF / #1F326A | #FFF1BB / #655B2B | #B6E8CA / #1F543E | #939599 / #616468 |
| `tint`: fill of the current set and row | #FFEFEE / #34242A | #E9F0FF / #1C263B | #FFFCEE / #31322B | #EDF9F2 / #1F302E | #EEF1F4 / #21262E |
| `bright`: the part of the block that fills up in the rest | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #FFD91F / #FFDC33 | #14C27C / #1FC985 | #0D1117 / #F4F7FA |
| `onBright`: text on it | #1E0006 / #1E0006 | #FFFFFF / #FFFFFF | #1F1800 / #1F1800 | #00170D / #00170D | #FFFFFF / #0D1117 |
| `deep`: the colour block when the rest starts | #5C0822 / #4A0719 | #0B2272 / #12235F | #16140C / #1D1A0C | #05482D / #083F2A | #000000 / #2A313B |
| `onDeep`: text on it | #FFE9EC / #FFE9EC | #EAF0FF / #EAF0FF | #FFD91F / #FFDC33 | #E2FBEF / #E2FBEF | #FFFFFF / #F4F7FA |
| `plate`: small full marks: done workout, switch on, dot, app icon | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #FFD91F / #FFDC33 | #14C27C / #1FC985 | #0D1117 / #F4F7FA |
| `onPlate`: tick on it | #1E0006 / #1E0006 | #FFFFFF / #FFFFFF | #1F1800 / #1F1800 | #00170D / #00170D | #FFFFFF / #0D1117 |
| `lift`: the colour block while lifting | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #FFD91F / #FFDC33 | #14C27C / #1FC985 | #0D1117 / #F4F7FA |
| `onLift`: text on it | #1E0006 / #1E0006 | #FFFFFF / #FFFFFF | #1F1800 / #1F1800 | #00170D / #00170D | #FFFFFF / #0D1117 |
| `button`: main button, chosen answer | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #FFD91F / #FFDC33 | #14C27C / #1FC985 | #0D1117 / #F4F7FA |
| `onButton`: text on it | #1E0006 / #1E0006 | #FFFFFF / #FFFFFF | #1F1800 / #1F1800 | #00170D / #00170D | #FFFFFF / #0D1117 |
| `text`: links, ticks, small words in colour | #D02340 / #FE5767 | #2456FF / #628BFE | #0D1117 / #FFDC33 | #0B7C4F / #1FC985 | #0D1117 / #F4F7FA |
| `edge`: chart line, rings, cursor, outline | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #B58900 / #FFDC33 | #109E65 / #1FC985 | #0D1117 / #F4F7FA |
| `printed`: the very large number on the page | #FF2E4C / #FF3D58 | #2456FF / #3D68FF | #0D1117 / #FFDC33 | #11A56A / #1FC985 | #0D1117 / #F4F7FA |
| `mark`: highlighter behind the lower half of that number | – | – | #FFD91F / none | – | – |
| `plateEdge`: 1.5 pt line around a small plate | – | – | #D9A900 / none | – | – |
| `muscle`: working muscle | #FF2E4C / #FF3D58 | #2456FF / #4D78FF | #DD6B00 / #E98A00 | #00945A / #00A366 | #00945A / #00A366 |
| `helper`: helping muscle | #FEB5B4 / #F6A4A7 | #9BBBFE / #99B6F7 | #FFC46B / #EFC079 | #A1CFB2 / #92C7AD | #A1CFB2 / #92C7AD |
| `machine`: machine on the disc | #9DA5B0 / #7E8997 | #9DA5B0 / #7E8997 | #A6AEB9 / #7E8997 | #A1AAB4 / #7E8997 | #A1AAB4 / #7E8997 |
| `machineDark`: its dark parts | #6D747E / #63646E | #6D747E / #5A6475 | #737A83 / #5F656A | #707780 / #5B6870 | #707780 / #5E6773 |

Contrast:

| | red | blue | yellow | green | plain | At least |
|---|---|---|---|---|---|---|
| `onPlate`, `onButton`, `onLift`, `onBright` on their fill | 5.4 / 5.7 | 5.5 / 4.5 | 12.8 / 13.1 | 8.0 / 8.6 | 18.9 / 17.6 | 4.5 |
| `onDeep` on `deep` | 12.0 / 13.6 | 12.4 / 12.9 | 13.3 / 12.9 | 9.8 / 11.0 | 21.0 / 12.2 | 4.5 |
| `text` on `page` | 5.3 / 6.3 | 5.5 / 6.2 | 18.9 / 14.4 | 5.2 / 9.0 | 18.9 / 18.1 | 4.5 |
| `text` on `tint` | 4.7 / 4.7 | 4.8 / 4.8 | 18.4 / 9.6 | 4.8 / 6.4 | 16.7 / 14.1 | 4.5 |
| `edge` on `page` | 3.7 / 5.6 | 5.5 / 4.3 | 3.2 / 14.4 | 3.4 / 9.0 | 18.9 / 18.1 | 3 |
| `machine` on `disc` | 2.2 / 4.9 | 2.1 / 5.0 | 2.1 / 4.9 | 2.1 / 4.7 | 2.1 / 4.7 | 2 |

`printed` on `page` reaches 3 : 1; for yellow it is `ink`, over a yellow highlighter. The yellow button and plates have only 1.4 : 1 against the white page: their dark label carries the button, and a small plate gets the `plateEdge`. Never draw a thin yellow line in light; use `edge`.

**With Increase Contrast** `text`, `edge` and `printed` go a third of the way to black (dark: to white), `rim` takes the value of `edge`, and `muscle` goes a third of the way to black in both appearances.

**A chosen chip** is `tint` with `text`; without a workout, where `tint` is the fill of everything that can be tapped, it is `button` with `onButton`. **A switch** that is on has its track in `plate`; in the plain set in dark the knob is `onPlate`.

**The six other plate colours** are made by the rule below from a light and a dark base:

| Role | purple | orange | teal | pink | slate | brown |
|---|---|---|---|---|---|---|
| `disc` | #EFE4F5 / #1E192B | #FFEFE0 / #261B13 | #E0F6FA / #0E2128 | #FDE6F7 / #261525 | #ECEEF2 / #181C23 | #F5EDE6 / #1A1614 |
| `rim` | #7A1FA8 / #B57BFF | #FF7A00 / #FF8A1F | #00B8D9 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `waiting` | #D2B3E1 / #4C376B | #FFD2A8 / #683D16 | #A8E7F2 / #145462 | #FAB9E9 / #682757 | #C9CFDA / #394150 | #E1CBB8 / #402D1C |
| `tint` | #F3EBF7 / #2A213C | #FFF3E8 / #372414 | #E8F9FC / #0F2E37 | #FEEDF9 / #371932 | #F1F2F5 / #21262F | #F7F1EC / #241C16 |
| `bright` | #7A1FA8 / #B57BFF | #FF7A00 / #FF8A1F | #00B8D9 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `onBright` | #FFFFFF / #160F1F | #1F0F00 / #1F1104 | #00161A / #04181C | #1D0617 / #1F0A18 | #FFFFFF / #101216 | #FFFFFF / #FFFFFF |
| `deep` | #2E0C40 / #36254D | #612E00 / #4D2909 | #004652 / #0A3C45 | #5B1348 / #4D193C | #242B37 / #282D37 | #402612 / #2D1D0E |
| `onDeep` | #F2E9F6 / #F8F2FF | #FFF2E6 / #FFF3E9 | #E6F8FB / #E9F9FD | #FEEBF9 / #FFEEFA | #EFF1F4 / #F3F5F8 | #F6F0EA / #F5EFEA |
| `plate` | #7A1FA8 / #B57BFF | #FF7A00 / #FF8A1F | #00B8D9 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `onPlate` | #FFFFFF / #160F1F | #1F0F00 / #1F1104 | #00161A / #04181C | #1D0617 / #1F0A18 | #FFFFFF / #101216 | #FFFFFF / #FFFFFF |
| `lift` | #7A1FA8 / #B57BFF | #FF7A00 / #FF8A1F | #00B8D9 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `onLift` | #FFFFFF / #160F1F | #1F0F00 / #1F1104 | #00161A / #04181C | #1D0617 / #1F0A18 | #FFFFFF / #101216 | #FFFFFF / #FFFFFF |
| `button` | #7A1FA8 / #B57BFF | #FF7A00 / #FF8A1F | #00B8D9 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `onButton` | #FFFFFF / #160F1F | #1F0F00 / #1F1104 | #00161A / #04181C | #1D0617 / #1F0A18 | #FFFFFF / #101216 | #FFFFFF / #FFFFFF |
| `text` | #7A1FA8 / #B57BFF | #AD5300 / #FF8A1F | #00768B / #22C7E6 | #C02898 / #FF52C8 | #5B6D8B / #8496B8 | #9B5D2B / #AB8059 |
| `edge` | #7A1FA8 / #B57BFF | #E06B00 / #FF8A1F | #009BB6 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `printed` | #7A1FA8 / #B57BFF | #E06B00 / #FF8A1F | #009BB6 / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `mark` | – | – | – | – | – | – |
| `plateEdge` | – | – | – | – | – | – |
| `muscle` | #7A1FA8 / #B57BFF | #EB7000 / #FF8A1F | #00A2BF / #22C7E6 | #F032BE / #FF52C8 | #5F7291 / #8496B8 | #A8652F / #96602F |
| `helper` | #C7A1DA / #C5ABE7 | #FFC794 / #E7B382 | #94E1EF / #84CEDC | #F9A9E4 / #E799CF | #BCC4D1 / #B0B8C8 | #DABEA8 / #B8A08A |
| `machine` | #979EA9 / #7E8997 | #9DA5B0 / #7E8997 | #9DA5B0 / #7E8997 | #9DA5B0 / #7E8997 | #9DA5B0 / #7E8997 | #9DA5B0 / #7E8997 |
| `machineDark` | #6A6F76 / #5E6773 | #6E747B / #5E6773 | #6E747B / #5E6773 | #6E747B / #5E6773 | #6E747B / #5E6773 | #6E747B / #5E6773 |

**A colour the user picks.** The colour itself is `rim`, `bright`, `plate`, `lift` and `button` (darkened until 1.3 : 1 on the light page, lightened until 3 : 1 on the dark one), with white words if they reach 4.5 : 1 and nearly black ones otherwise. Steps are 4 %, towards black (light) or white (dark). `text` reaches 5.2 : 1 on `page` and 4.6 : 1 on `tint` (dark: 4.6 on `tint`), `edge` 3.2 : 1 (dark: the fill), `muscle` 3 : 1 against white (dark: the fill). Light: `disc` 88 % white, `tint` 91 %, `waiting` 66 %, `helper` 58 %, `deep` 62 % black, `onDeep` 90 % white. Dark: `disc` 89 % of the dark page, `tint` 82 %, `waiting` 62 %, `deep` 70 % black. A very light colour (luminance above 0.55, like a yellow) writes `text` and `printed` in `ink`, has a highlighter in light, an `edge` of 4.3 : 1 and `deep` 90 % black (dark 88 %).

### 2.3 Person, machine and body map

| Part | Light | Dark |
|---|---|---|
| skin / shade | #FFFFFF / #DFE5EB | #DDE3E9 / #AEB8C3 |
| outline | #0D1117 | #0B0D11 |
| clothes, shoes, hair | #2A323D | #525D6B |
| machine / dark parts, on the page | #AFB8C3 / #8A95A3 | #7E8997 / #5B6573 |
| weight in the hand / light part | #3A434F / #7B8695 | #B4BECA / #8792A0 |
| body map: body / untrained muscle / hair | #EBEFF3 / #D3DAE2 / #4A5563 | #262C35 / #3A434F / #6B7685 |
| body map, sets in 7 days: 1–4 / 5–7 / 8–10 / 11 and more | #40C989 / #0DA569 / #058553 / #00663E | #0E6F49 / #159663 / #1EC381 / #5CF2B5 |

A machine on a disc has the `machine` colours of that set (2.2). Neighbouring steps of the map differ by at least 1.35 : 1, so numbers always stand beside it. No plate or tint behind a body map: it stands on `page`. In dark the map gets lighter with more sets. That is why the legend says "stronger colour", not "darker".

### 2.4 Type

One family: `.system(size:weight:design: .rounded)`. If the rounded cut has no Hebrew glyphs on the device, the system falls back by itself; do not add a font. Sizes grow with Dynamic Type through `@ScaledMetric(relativeTo:)`, or use the text style where the size is the same. Tight letter spacing only in Latin text.

| Name | Size / line | Weight | Grows with | Tracking | Used for |
|---|---|---|---|---|---|
| `setNumber` | 104 / 104; 94 for 3 digits ("42.5"), 74 for 4 ("102.5"); reps with 3 digits 84. Both numbers take the smaller size. `minimumScaleFactor(0.7)` [10b] | regular | fixed; see 9 | −5 % | weight and reps |
| `bigNumber` | 80 / 84 (104 in the weigh-in sheet) | regular | fixed | −5 % | 81.4 kg, goal, minutes |
| `title` | 40 / 46 (36 / 41 on Progress, 34 / 40 on second-level screens) | medium | `.largeTitle` | −3.5 % | the headline of a screen |
| `sheetTitle` | 28 / 33, 26 / 31 in sheets | medium | `.title` | −2.8 % | sheet titles |
| `exerciseName` | 26 / 31 | medium | `.title2` | −2.8 % | name on the workout screen, see 5.0 |
| `timer` | 48 / 50 | regular | `.largeTitle` | −3 % | rest; from 10:00 it shrinks to fit (114 wide on 402, 100 on 375) |
| `heading` | 22 / 27 | medium | `.title2` | −2 % | small headings |
| `largeSentence` | 19 / 26 | regular | `.title3` | 0 | the sentence under "Good work" and "End here?" |
| `rowTitle` | 19 / 25 | medium | `.title3` | −1.5 % | important rows |
| `button` | 19 / 24 | semibold | `.title3` | −1 % | main button |
| `body` | 17 / 22 | medium; regular for sentences | `.body` | −1 % | everything else |
| `reason` | 16 / 21 | regular | `.callout` | −1 % | the sentence under the name, the line under the stage |
| `second` | 15 / 20 | regular | `.subheadline` | 0 | second line of a row |
| `small` | 13 / 18 | regular | `.footnote` | 0 | day under a plate, legend, footers |

Letter spacing in this table is that of the drawings' font; the system font needs none. Numbers are set like text; only running times (rest, clock, Live Activity), the field being typed in and the days of the calendar use `.monospacedDigit()`. Numbers with a unit are one left-to-right piece, also in Hebrew. Balance two-line sentences so that no single word is left alone.

### 2.5 Space, shape, shadow

- Side margin 20; the bar at the top 16. Steps: 4, 8, 12, 16, 20, 28, 44.
- Every target at least 44 × 44; steppers 52 high; main button 60 high.
- Radii, all continuous: capsule for buttons, chips and fields of one line; 26 forms; 20 text fields; 38 sheets (system); 32 menus (system); 30 the field being typed in; circle for pictures in lists.
- Shadows only on things that float: buttons in the top bar and the tab bar (Liquid Glass, system), messages (`0 10 36`, #32201C at 18 %). In dark a 0.75 pt white line at 10 % instead.
- No shadow and no line around the person, the numbers or the rows.

## 3. Navigation

- `TabView` with three tabs: **Today** / היום (circle in a circle), **Plan** / תוכנית (list), **Progress** / התקדמות (rising line). In Hebrew Today is on the right. The selected tab is `ink` on grey, not coloured.
- **Settings**: gear at the top of Today. **Backup** is in Settings.
- **An open workout** is a full-screen cover. The chevron or a swipe down puts it aside. On Today the button then says **Continue**. On Plan and Progress a bar sits above the tabs (`tabViewBottomAccessory`): picture, "Upper A", "4 of 17 sets", rest time. Tap: back to the workout. Not on Today, because Today has Continue. [75] The system decides the height of the bar. If a picture of 42 does not fit, leave the picture out: name, sets and time in one line. Hiding it on Today uses `isEnabled` (iOS 26.1); on 26.0 use the workaround of D-261.
- After a crash or restart an open workout opens by itself, at the same exercise, with the same question and the same rest.
- Deep links stay as built.

## 4. Components

### 4.1 System parts, used as they are

Tab bar (with our three drawn symbols, the same in both languages, never mirrored), navigation bar and its glass buttons, back button and back swipe, sheets with detents and grabber, menus, alerts, confirmation dialogs, `Form`, `Toggle`, segmented `Picker`, `DatePicker`, share sheet, file picker, decimal keyboard, search field, swipe actions, `.onMove`. In a `List` a row is held and dragged, swiped or tapped; handles appear only in the separate mode "Change the order" [51c], because the system switches swiping off there. Tint them with the role colours; change nothing else. The pictures draw them by hand and may differ by a point or two. The keypad in [19] stands for the system decimal pad.

### 4.2 Own parts

| Part | Look | States and rules |
|---|---|---|
| **MainButton** | capsule, 60, `plate`, `onPlate`, `button` type | pressed: 97 %. Disabled: `soft` fill, `sub` text; only while a required field is empty. One per screen |
| **QuietButton** | capsule, 60 (56 in sheets), `soft`, `ink` | second choice |
| **TextButton** | no fill, 44 high. A link: its symbol in `text`, its words in `ink` (without a symbol the words are in `text`); neutral ones (Swap, +30 s, Skip rest) `ink` with a `sub` symbol; delete and discard `destructive` | pressed: 50 % |
| **PlateStage** | circle `disc`, ring `rim` 5.5 % of the radius, thin inner ring at 70 % | the person stands in front, feet near the lower edge. Machines may cross the edge |
| **Person** | the 37 drawn movements | moves: down 1.1 s, hold 0.4 s, back 1.7 s, pause 0.4 s. Stops when the app is in the background, in Low Power Mode and with Reduce Motion (step 6 of 0–11). An exercise without a movement shows the body with its muscle |
| **PlateButton** | circle 98 in `plate`, tick 31, label `second` semibold; ring 120, 6 wide | ready: empty ring `soft`. Resting: ring `edge` runs down. Rest over: full ring. No weight: pencil and "Weight?". No reps: pencil and "Reps?". Both missing: "Weight?" first. Warm-up: "Log it" / "חימום בוצע". Exercise done: "Next". All done: "Finish". Change a set: "Save". Never pale, never disabled |
| **Steppers** | capsule 52, `soft`, minus, line, plus | minus is on the leading side, mirrored in Hebrew. Hold: repeats after 0.42 s, 8 per second, then 16. Weight moves by the step of the exercise (lb: pound pairs as built), reps by 1 |
| **StepperRow** | label, then a capsule 44 with minus, value, plus | one part for sets, fewest reps, most reps, rest and step, in [52], [54] and [55]. Tap the value to type |
| **SetChip** | circle 44; the current one a capsule 60 with a small chevron | waiting: outline `faint`, number. Current: `tint`, outline `edge` 2 pt, semibold; tap opens its menu [28]. Done: `soft`, tick in `text`; without an answer also a small "?" at the top corner. Warm-up before it is done: "W" / "ח"; drop set "D" / "ד"; to failure "F" / "כ". Warm-ups are not counted: the normal sets stay 1, 2, 3. More than 6 sets: the row scrolls, the current one stays visible. Last: plus, a menu [29] |
| **Answers** | five capsules 48: None, 1, 2, 3, 4+; then a cross | tap answers. In "change a set" there is no cross: a tap chooses, a tap on the chosen one clears it, and the tick "Between 1 and 2" below gives the half |
| **SetLine** | one line, 44, trailing action | see 5.4 |
| **WeekPlate** | circle 26 with name and day | today: thick ring. Waiting: `tint` with outline and dot. A pale plate has a `plateEdge`. Done: full with tick, also in the lists of past workouts, so ring and dot always mean "not done". Open: thick ring and "Open" |
| **Barbell** | one plate per workout of the week, biggest inside | done: `plate` colour. Waiting: `waiting` colour. More than 6 workouts: narrower plates |
| **ExerciseRow** | circle picture 54, name, second line, trailing item; 72 high | current: row on `tint`, radius 26 |
| **BodyMap** | front and back, fills by role | never the only information: numbers or names stand beside it |
| **Message** | capsule 56 at the bottom, text and Undo (`ink`; after a set line Undo is `sub` with an arrow, in every workout) | 6 s, 20 s with VoiceOver. Above the tab bar or the lowest button, never over a control |
| **EmptyHint** | a sentence and one button | no icon alone |

Haptics (only if Vibration is on): set logged `.impact(.medium)`; plus and minus `.selection`; answer `.selection`; rest over `.notification(.warning)` twice; workout finished `.success`; error `.error`; delete `.impact(.light)`.

## 5. The workout screen

[10] to [29]. One exercise.

### 5.0 Places and heights

Positions for 402 × 874 (safe area top 62). They stay the same in every state.

| y | Height | What |
|---|---|---|
| 58 | 44 | chevron, "☰ Upper A 2 of 7", "…" |
| 110 | 4 | one bar per exercise: done grey, current filled as far as its sets, in the workout colour |
| 124–360 | | name (width 170) and reason (158) on the leading side, plate 252 with its centre at x 308, person 216 high |
| 272 | 44 | only if there is an offer: "Go up to 18 kg", "Too heavy? 14 kg", "Back to 16 kg × 15" |
| 316 | 44 | Swap, and beside it seat or pin in `sub` (at most 96 wide, tap opens note and seat). No Swap when everything is done |
| 366 | 44 | SetLine |
| 412 | 48 | set chips or answers |
| 466 | 104 | weight and reps |
| 568 | 22 | units |
| 604 | 52 | steppers, 1.32 : 1 wide |
| 698 | 120 | rest time, PlateButton, "+30 s" and "Skip rest" |

**Name.** Try 26 / 31 in two lines, then 22 / 26 in two, then 22 / 26 in three, then cut with "…". Never break by hand. [10b] [87b]

**Other phones.** All positions move with the safe area at the top. The bottom of the dock stays 8 above the safe area at the bottom. What gives way, in this order:

1. The gap above the dock, from 42 down to 18.
2. The stage: plate and person shrink together. Offer, Swap and everything below move up by the same amount.
3. Below 700 of height, the compact table. The reason goes as soon as it would touch the offer.

| | 402 × 874 | 390 × 844 [11b], 393 × 852 | 375 × 812 [11c] | 375 × 667 [11d] |
|---|---|---|---|---|
| step used | none | 1 | 1 and 2 | 3 |
| bar / progress / name at y | 58 / 110 / 130 | moved with the safe area | moved with the safe area | 22 / 70 / 80 |
| name, reason | 26, 16 | same | same | 22, 15 |
| offer / Swap / SetLine | 272 / 316 / 366 | same | 6 higher | 168 / 210 / 254 |
| chips or answers / numbers | 412 / 466 | same | 6 higher | 298 / 348 |
| numbers | 104 | same | same | × 0.8, box 84 |
| gap above the dock | 42 | 41, 37 | 18 | dock at 528 |
| plate / person | 252 / 216 | same | 238 / 210 | 184 / 158 |

Never smaller: every target 44, steppers 52, answers 48, main button 98. On narrower phones the leading edge of the plate stays at x 182, so its trailing part is cut a little more. On larger phones the extra height goes to the stage, plate up to 300.

### 5.1 What the numbers show

- Set *n* shows what set *n* was last time. If one of the two recommended increases applies, all sets show the new weight and the lowest reps of the range (D-136, D-137). A third increase is only offered as text (D-197) [27].
- Weight changed before logging: the open normal sets of this exercise take it too. Reps change only this set.
- First time: weight "–", reps the lowest of the range, button **Weight?**, which opens the keypad on the weight [14]. If only the reps are missing the button says **Reps?** / **חזרות?** and opens the keypad there. With both missing, weight comes first. Once both are in, the button logs.
- Blank is "–", in `sub`, never 0.
- Exercises with equipment "body weight" [10c]: instead of a number stands "No weight" / "בלי משקל". The button logs at once and saves 0 as a known value (D-335), so nothing counts as missing. Plus adds weight; minus is off at "No weight". The line says "Set 1: 12 reps".

### 5.2 Logging

1. Tap the PlateButton. The set is saved at once. The chip gets its tick, rest starts, the question appears.
2. **Lock:** for 0.8 s after a set is logged the PlateButton ignores taps. If the next exercise slides in by itself, the 0.8 s start at the end of the slide (0.4 s wait, 0.38 s slide, 0.8 s: about 1.6 s in all). A swipe by hand locks only during the slide. The first 0.25 s also ignore taps on answers. It does not change its look.
3. The numbers of the next set are already there.
4. **After the last set of an exercise** the next one slides in after 0.4 s: the first exercise from the top that is not finished, in a superset first its other exercises. So a skipped one always comes back. It does not slide while a sheet, the keypad or "change a set" is open.
5. **The order follows what is logged.** The first logged set of an exercise, a warm-up too, moves it in front of the exercises nobody has started: directly after the last started one before it. The skipped ones keep their order and come next. A superset moves as a whole. Looking at an exercise moves nothing, a started one never moves by itself, and no weight, reps or reason changes. The bars, "2 of 7" and the list show the new order at once, without a question. Only today's workout changes, never the plan.
6. After the last set of all: "All 17 sets done", button **Finish** [16]. Finish works with a question open; that set then counts as unanswered.
7. **Taking turns.** After sets of A, B, A the app goes on A, B, A, B by itself, only today, each with its own rest. A set of a third exercise, or two in a row of the same one, ends it; so does Undo of the set that caused it. A superset keeps its own order. The model has the values (`newTurns`, `turns`, `stopTurns()`); how the screen says it is still open.
8. To test: two taps 0.85 s apart on the last set of an exercise. One set is logged, the next exercise has none, the question still stands.

### 5.3 The question

"How many more reps could you do?" stays until it is answered, dismissed with the cross, or the next set is logged. It survives plus and minus, the end of the rest, swiping, putting the workout aside, and a restart. On another exercise it names its own: "Wide Grip Lat Pulldown: how many more reps?" [15]. Not asked after warm-ups.

**Sets without an answer** hold the weight back next time, so they are visible: a "?" on the chip, and on the finish screen the row "3 sets without an answer" [26b]. It opens them all, with the same five answers [26c]. The row goes when none is left. Anyone may leave without answering. An answer can also be given from the chip.

### 5.4 The line above the chips

| State | Leading | Trailing |
|---|---|---|
| nothing logged since the exercise opened | Set 1 of 3 | last time 40 kg × 12 |
| question open | How many more reps could you do? | Undo |
| answered or dismissed [12] | ✓ Set 1: 45 kg × 11, 2 more possible | Undo |
| that set belongs to another exercise | ✓ Chest Press, set 3: 42.5 kg × 10, 2 more possible | Undo |
| a set was deleted | Set 1 deleted / סט 1 נמחק | Undo |
| a set was reopened | Set 1 is open again / סט 1 שוב פתוח | Undo |

| Answer | English | Hebrew |
|---|---|---|
| None | no more possible | בלי חזרה נוספת |
| 1 | 1 more possible | הייתה עוד חזרה אחת |
| 2, 3 | 2 more possible | היו עוד 2 חזרות |
| 4+ | 4+ more possible | היו עוד 4+ חזרות |
| half | 1 or 2 more possible | היו עוד 1 או 2 חזרות |
| none given | nothing after the numbers | |

**Undo** goes back one step at a time, up to 10 steps, saved with the open workout:

1. Last thing was an answer or the cross: the question returns. The set stays.
2. Then the set itself: it is open again with its numbers, its exercise comes back, the rest of its exercise before this set goes on if it is still running. If this set had moved its exercise ahead (5.2), it goes back to its old place, unless the order was changed by hand since. A question that was open before it returns too.
3. Save, Delete and Not done in "change a set" are steps as well.

VoiceOver says which: "Undo the answer", "Undo set 1".

### 5.5 Rest

- **Each exercise has its own rest**, from the end of its last set. Logging another exercise does not touch it; coming back shows what is really left. One rest sounds and is on the Lock Screen: that of the exercise that is next. After the last set of an exercise its rest is shown on the next one.
- Two sets logged within a few seconds are one rest, from the last one. A set that was probably done earlier than it was logged can be corrected for 10 s, and its rest with it (`lateLog`; exact conditions in `docs/DECISIONS.md`, D-543). Not on the screen yet, like the window for the length of the rest (`restSetting`, `setRest`) and the set that waits (`waitingSet`).
- Dock: time on the leading side, ring around the button, +30 s and Skip rest.
- "+30 s" adds 30 seconds; after the rest it starts 30 seconds. "Skip rest" ends it.
- Over: "Rest over", full ring, 8 s (20 s with VoiceOver) [13]. Then "Then rest 2:30". Sound (6.4), vibration, notification and alarm (D-300 to D-321).
- No rest time set: the leading side stays empty.

### 5.6 Reasons, offers and other exercises

The first matching row is shown. `n` = top of the range, `w` = weight.

| Engine | English | Hebrew |
|---|---|---|
| increase | You did n in every set. Today a bit heavier. | בפעם הקודמת n בכל הסטים. היום קצת יותר. |
| increase, assistance | You did n in every set. Today a bit less help. | בפעם הקודמת n בכל הסטים. היום קצת פחות עזרה. |
| third increase | n in every set. A third step up today is a lot. Offer: **Go up to w kg** | n בכל הסטים. עלייה שלישית היום זה הרבה. **לעלות ל-w ק״ג** |
| no further step | n in every set. That is as far as this one goes. | n בכל הסטים. יותר מזה אין כאן. |
| repsBelowTop | Do n in every set, then add weight. | כשיהיו n בכל הסטים, מוסיפים משקל. |
| repsBelowTop, assistance | Do n in every set, then take less help. | כשיהיו n בכל הסטים, מורידים עזרה. |
| lowRIR | Close to your limit last time. Same weight. | בפעם הקודמת היה קרוב לקצה. אותו משקל. |
| missingRIR | n sets have no answer. Same weight. (1: One set has …) | n סטים בלי תשובה. אותו משקל. (1: סט אחד בלי תשובה.) |
| missingSets | You did 2 of 3 sets. Same weight. | בוצעו 2 מתוך 3 סטים. אותו משקל. |
| missingWeight, missingReps | A number is missing from last time. Same weight. | חסר מספר מהפעם הקודמת. אותו משקל. |
| increaseTooHard | You moved up and it was hard. Stay here. Offer: **Too heavy? w kg** | עלית במשקל והיה קשה. נשארים. **כבד מדי? w ק״ג** |
| noHistory | First time: start light, aim for 10–12. | פעם ראשונה: מתחילים קל, 10–12 חזרות. |
| notFeelingWell | Taking it easy. Same as last time, no more. | היום לוקחים בקלות. כמו בפעם הקודמת, לא יותר. |
| deloadWeek | A lighter week, on purpose. | שבוע קל יותר, בכוונה. |
| compared with another workout | add: Last time in Upper B. | להוסיף: בפעם הקודמת ב-Upper B. |

Taking an offer changes weight and reps. In the same place then stands **Back to 16 kg × 15** / **חזרה ל-16 ק״ג × 15**, which restores both [27b]. Offer and way back disappear when a set of the exercise is logged.

Moving between exercises: swipe the stage (in Hebrew the other way), or tap "☰ Upper A 2 of 7".

### 5.7 What each control does

| Control | Result |
|---|---|
| chevron, swipe down | workout aside; nothing stops |
| ☰ Upper A 2 of 7 | **All exercises** [17] [17b]: tap goes there; hold and drag, or VoiceOver "Move up / down", reorders, which is never needed: logging does it (5.2); swipe takes out, with Undo message [70]. No handles. The hint "Hold a row to move it. Swipe to take it out." goes after the first time. **Add exercise** opens the library with "Add" |
| Swap | [20] same muscle first with last result, then **All exercises**. Title "Machine taken?"; for dumbbells, barbell and body weight "Something else today?" / "משהו אחר היום?". Tap swaps at once. If sets were done, the old exercise stays with them and the new one comes after it. The plan never changes |
| set chip, done | **Change a set** [18] |
| set chip, open | that set becomes the current one |
| the current chip, or hold any chip | menu [28]: "Set 3 is" Warm-up, Normal, Drop set, To failure; Delete set; for a done set also Not done. If the deleted set was the last open one, the button says **Next** |
| plus chip | menu [29]: **Another set** (the last numbers) and **Warm-up first**, which is there until a normal set of the exercise is done |
| weight or reps | keypad [19]: the first digit replaces the number; **Reps** / **Weight** changes the field. **Done** keeps the numbers, the cross puts the old ones back. The keypad never logs; the PlateButton does. The same in "change a set" [19b] |
| "…" | [21] How to do it, past results · Note and seat · Leave it out today · Add a walk or run · Take it easy today / Back to normal · End workout · Discard workout |
| hold the picture | the same "how to do it" screen |

**Warm-up first.** The new set stands after existing warm-ups and before the first normal set, and becomes the current one. Its numbers are those of the last warm-up of this exercise; without one, weight "–" and the lowest reps of the range. Its weight never spreads to other sets, it gets no question and does not count for progress or for "17 sets".

**Change a set** [18]. Same places for numbers, steppers and button. Type of set, the answer, both numbers. "Was 45 kg × 11" shows the old value. If the weight changed: "Sets 2 and 3 change to 50 kg too." with **Only this one**. **Save** writes everything; the cross writes nothing. **Not done** opens the set again and keeps it planned; **Delete set** removes it. The rest goes on.

**Note and seat** [22]: three fields, saved while typing; **Done** is the only button and closes; there is no cross, because nothing can be thrown away. The seat is kept for this exercise in every later workout ("Seat 4" stays visible beside Swap).

**Walk or run** [23]: minutes start at the last value for that type (first time 20). Speed and incline start at "–", which is saved as unknown, never as 0; incline only for Walk, Run and Treadmill. Outside a workout the sheet also asks **When** (not in the future) and the line "Saved with this workout." goes. Speed is always km/h. In the workout the entry appears at the end of the ☰ list; tap to change, swipe to delete [17b].

**Easy day** [24]: the reason starts with a leaf and "Taking it easy". A floor exercise already in the workout shows the offer **Swap for one off the floor** / החלפה לתרגיל לא על הרצפה. The swap list says "Floor exercises are hidden today." / "תרגילי רצפה מוסתרים היום." It ends with the workout or at midnight.

**End workout** with open sets [25]: **Keep going** is the main button. Without any logged set: "No set is ticked yet. There is nothing to save." with **Keep going** and **End without saving** / "עוד לא סומן אף סט. אין מה לשמור." · "סיום בלי לשמור". With all sets done: directly to the end. **Discard** asks "Discard this workout? 4 sets will be deleted." / "למחוק את האימון הזה? 4 סטים יימחקו." and still gives an Undo message.

**The end** [26]: sets, minutes and total lifted, then the first true sentence of: more than last time in *k* of *n* exercises (k > 0); "The same as last time." / "כמו בפעם הקודמת." (every number equal); "Every set counts." / "כל סט נחשב." More than last time means a heavier top weight, or the same top weight and more reps in total; for assistance less help. The first sentence also has the total: "17 sets in 48 minutes, 6,123 kg lifted." The total leaves out warm-ups and assistance, and counts both hands. The map gives every main muscle of a done set the full colour; the pale colour is only for muscles that merely helped. No plate behind it. One record at most, the most important: heaviest, then most reps at a weight, then best single rep; "+2 more" / "ועוד 2" opens the workout. No records: the row is left out.

Edit a past workout: section 6.3.

## 6. The other screens

Every root screen scrolls under the tab bar with a soft fade of 130. Text fields save while typing; only the sheets with a **Save** or **Add** button wait for it.

### 6.1 Start and Today

**First start** [01]. One page. Under the headline: "The example: four workouts a week, two for the upper body, two for the legs. Change anything, any time." / "הדוגמה: ארבעה אימונים בשבוע, שניים לפלג הגוף העליון ושניים לרגליים. אפשר לשנות הכול, מתי שרוצים." `kg` or `lb` is preset from the region. **Start with the example** adds the example plan and opens Today. **Build my own** opens an empty plan [58]. **I have a backup** opens the file picker, then [63]. No permission is asked here.

**Today**, one layout, eight states. Order: date, headline, sentence, stage (plate of 290, centre y 346), one line of news, main button at y 594, the week at y 684.

| State | Headline and sentence | Stage | News line | Button |
|---|---|---|---|---|
| workout due [02] | Upper A · "7 exercises, about 50 minutes ›" | first exercise | the first recommended increase; else "Same weights as last time." / "אותם משקלים כמו בפעם הקודמת." | **Start** and "…" |
| no history [06]: no workout finished and none open, on any weekday | the next workout of the plan (the first with exercises) | same | "Your first workout: start light" | Start |
| easy day on | same | same | leaf: "Taking it easy: no added weight" / "היום לוקחים בקלות: בלי להוסיף משקל" | Start |
| workout open [04] | "5 of 17 sets, 14 minutes in ›" | current exercise, ring = sets done | next set and rest | **Continue** |
| rest day [03], after the first finished workout | Rest day · "Two workouts done, two to go."; with none done "Four workouts this week." / "ארבעה אימונים השבוע." | Barbell | "Upper B tomorrow" with "Do it today" / "לעשות היום" in the workout's colour, tap: its list (at the accessibility sizes a chevron instead) | Walk or run · Weigh in |
| done today [07] | Done for today · "Upper A, 17 sets in 48 minutes ›" opens that workout | Barbell | next workout | Walk or run · Weigh in |
| no plan, none active, or an empty one [05] | What are we training? | person | "A plan tells you every day what is next…"; with other plans the button is **Choose a plan** / בחירת תוכנית | **Start with the example** · Build my own · Train without a plan |
| all workouts of the week done [07b] | Week done / השבוע הושלם · "Four workouts. Well earned rest." / "ארבעה אימונים. מגיעה מנוחה." | full Barbell | next workout | Walk or run · Weigh in |

- Minutes = median of the last 5 workouts of that day once there are 3; before that an estimate from sets and rests, rounded to 5. The same number on Today and Plan (`UsualDuration`).
- The sentence with "›" opens the list of the workout [09] with **Start** and a pencil (opens the plan day). Each exercise shows today's numbers and last time's: "Today 42.5 kg × 10" over "Last time 40 kg × 12", with "↑ 2.5 kg" at the end. If they are equal, one line: "45 kg × 11, as last time".
- A plate in the week opens the list of that workout. Any workout can be started on any day. While one is open, its list shows "Another workout is open." / "אימון אחר כבר פתוח." and **Continue**.
- With a workout due, a line under the headline says what it trains, in the order of its exercises: "Chest, back, shoulders and arms", "Legs and abs"; two or more of thighs, back thighs and calves are "Legs" / "רגליים", and legs with chest and back are "Whole body" / "כל הגוף". The stage gives up the height. The same line stands under a workout in Your week; not in widgets or notifications.
- A row of the list opens that exercise (6.3) inside the sheet, with a back button.
- The dot on the gear is black (white in dark): a copy that is due is not an error.
- A missed day says "Not done yet" / "עוד לא בוצע" under its plate, only from the day of the first finished workout on; days before it show their weekday. The widgets do the same, and before the first workout they show the workout too, never a rest day. A plate for "any day" says "Any day" / "בכל יום". More than four plates scroll sideways.
- "…" beside Start [08]: Take it easy today · Add a walk or run · Weigh in. **Weigh in** leaves the menu and the rest day once a weight of today exists.
- Walks and runs of today appear above the week as one row: "Walk, 30 minutes"; tap to change or delete.
- "Train without a plan" starts an empty workout and opens the library at once.
- A planned exercise that no longer exists is left out; the list says "1 exercise is no longer there." / "תרגיל אחד כבר לא קיים."

### 6.2 Plan

**Your week** [50]: a plate per workout with its first exercise, two per row, in plan order, with the name, what it trains (up to two lines) and the weekday. A workout without exercises shows a plus and "No exercises yet" / "עוד אין תרגילים", and under the grid the main button **Add exercises to …** leads to the first one. The sentence gives the name of the plan, workouts and free days: "Upper/Lower. Four workouts, three days off." Below: **Add a workout** (takes the next colour, opens it, name selected) and **All exercises**. "…" [57]: Rename plan · Change the order (also "Sort by day" / "סידור לפי ימים") · Copy this plan · My other plans · Delete plan.

**One workout** [51]: name (tap to rename), day (menu: any day, or a weekday), sets and minutes, exercises. Tap a row: it opens in place [52]; one row at a time. Hold and drag to reorder; swipe to take out. **Add exercise** at the end (several can be chosen); the list has enough space below it to clear the tab bar. "…": Rename · Colour [51b] (10 plates, or **Another colour** with the system picker) · Change the order [51c] (handles, **Done**; no swiping there) · Start this workout · Copy this workout · Delete this workout. English/Hebrew: Colour / צבע · Start this workout / להתחיל את האימון הזה · Copy this workout / העתקת האימון · Delete this workout / מחיקת האימון מהתוכנית.

**One exercise in the workout** [52]: five StepperRows: Sets, Fewest reps, Most reps, Rest, Go up by. Fewest and Most push each other, so they never cross. Ranges: sets 1–20, reps 1–100, rest 0–15:00 in steps of 15 s. A value that differs from the exercise shows "Only in this workout. **Back to 12–15**" / "רק באימון הזה. **חזרה ל-12–15**". The picture, with a small play mark, opens how to do it (6.3); the one-line cue stands under the name; the name with its arrow closes the card. Under the numbers one sentence says when the weight goes up: "When you do 12 in every set with 2 to spare, the app adds 2.5 kg and starts again from 10." / "כשמגיעים ל-12 בכל הסטים ונשאר כוח לעוד 2, האפליקציה מוסיפה 2.5 ק״ג וחוזרים ל-10." With one rep number it ends after the weight; with help from the machine the app takes help away; without a step there is no sentence. **Swap** replaces the exercise in the plan. **Take out** / הסרה מהאימון has Undo. The footer says once: "Changes start with the next workout." / "השינויים מתחילים מהאימון הבא."

**Own plan** [58]: choose days, one workout per day appears; names can be changed. Empty workouts that still have an automatic name are numbered and coloured in week order; given names stay. The button names the next step.

**All plans** [59]: each plan with the small plates of its workouts. Tick = in use. Tap a name opens that plan. **Use this** switches. Swipe deletes. If the plan in use is deleted, none is in use.

**All exercises** [53]: search by name, muscle or equipment in both languages; filter by eight everyday names (chest, back, shoulders, arms, front thighs, back thighs, calves, belly; the search also knows the exact ones); two pictures per row. Tap opens **One exercise** (6.3). Plus: own exercise. A tile without history says its body part and equipment ("Chest · Dumbbell"). Opened to choose: same screen as a sheet, "Recently done" / "לאחרונה" on top. **Add** in the plan: a tap marks a tile with its number (1, 2, 3), another tap takes it away, and a button at the bottom, "Add 3" / "הוספת 3", adds them in that order; the cross adds nothing. **Swap** in the plan: "Instead of …" / "במקום …", the part of the body is chosen, the same muscle stands first, no "Recently done", one tap swaps. The workout screen's picker takes one with a tap. Filter menu at the end of the chips: Equipment, and "Put away" / "בארכיון". No hit: "Nothing found. Add it as your own?" / "לא נמצא. להוסיף כתרגיל משלך?" with **Add "name"** / הוספת "שם".

**Exercise settings** [54]: from "…" of an exercise. The same StepperRows. **Weight means**: All of it · In each hand · On each leg · Plates only · Help from the machine / סך הכול · בכל יד · בכל רגל · רק הפלטות · עזרה מהמכשיר, each with one line of explanation. "…": Change name, muscle, equipment · Put away · Delete (only without history). Put away exercises show **Bring back** / החזרה.

**Own exercise** [55]: name, picture, muscle, equipment; weight means, reps, step, rest, seat and floor behind **More settings** / "הגדרות נוספות". **Add exercise** stays at the bottom, above the keyboard. The name and the muscle are required: muscle and equipment start as "Choose" / "בחירה" (a filter chip that stands for one muscle fills it in), equipment not chosen is stored as Other, and the picture is neutral until there is a muscle. The floor switch says **Done on the floor** / "תרגיל על הרצפה" with "On easy days another exercise is offered instead." / "בימים קלים יוצע תרגיל אחר במקומו.", here and in exercise settings. Start values: 10–12, 2.5 kg, 2:00, all of it. A name that exists: "You already have this one. Add a seat or pin to keep two apart." / "התרגיל הזה כבר קיים. מושב או פין יבדילו ביניהם." The app never suggests an exercise from the excluded list, but someone may create their own; it then shows no picture.

**Movement picker** [56]: filtered to the chosen muscle; Thighs and Back thighs are separate. All 37 movements. Below: **No picture, only the muscle**.

### 6.3 Progress

**Overview** [30]. Headline, body map with sets per muscle in the last 7 days, four rows.

- *Headline.* Look at the workouts of the last 8 weeks, leaving out lighter weeks and days of "not feeling well". With 4 or more of an exercise, "up" = the better of the last two beats the better of the first two; with 2 or 3, the last beats the first, and only when both are of the same day of the plan or both of none (else the exercise is not counted). Better = heavier (for assistance less help), then more repetitions in the best set, then more in total. More than half up: "You're getting stronger". At least one: "Some lifts are going up" / "חלק מהתרגילים עולים". None: "You're holding steady" / "הכוח נשמר". Sentence: "12 of 20 exercises went up in 8 weeks."
- *Thin data* [31]: fewer than 4 workouts. "A good start", with what is still missing; the map has its numbers here too. No workout yet: "It starts with one workout" / "הכול מתחיל באימון אחד", button **Go to Today** / למסך היום.
- *Map.* Above it "Your sets in the last 7 days" / "הסטים שלך ב-7 הימים האחרונים". Counts done normal, drop and failure sets for the main muscle. While the data is thin, parts without a set have no label or line. Names: Shoulders (shoulders, side, rear), Chest, Arms (biceps, triceps, forearms), Abs, Back, Thighs, Back thighs, Calves; buttocks are coloured with Thighs' and Back thighs' helpers, not counted. Tap the map: a list of the same numbers.
- *Rows.* Workouts of the last 4 weeks against the plan → past workouts. The exercise that grew most in 8 weeks → that exercise [32]. Weight → body weight: "Weight 83.1 kg, on track" / "משקל גוף …, בקצב הנכון", below it "7-day average. Down 0.2 kg a week." (a value of one weigh-in is not called an average); without a weight: button **Weigh in**. All exercises → [34]. No small charts.
- Plus [44]: Weigh in · Measure waist · Add a walk or run.

**All exercises with results** [34]: sorted by last done; search. Second line: change against the time before of the same day of the plan, not a lighter week ("Up 2.5 kg today", "2 reps more than last time", "Same as last time"). After a lighter week or with nothing fair to compare: only when ("Done on Thursday"). Under the weight, in small grey, how it is counted: per hand, per leg or plates only; the same under the big number of the results, on the exercise page and under the name in a past workout.

**One exercise** [32]: the same screen from everywhere (library, plan, workout, finish, progress), always plain (no workout). Person with pause button; name; one line on how to do it; what has changed; chart (its line on a pale area, D-628); last results. Tap the chart: a point shows its value. **All results** / כל התוצאות → [33]. "…": Exercise settings · Watch the video · Add to a workout. Under the name, if set: seat or pin. If not done yet [32b]: no chart, "Not done yet. Start light." / "עוד לא בוצע. מתחילים קל." and **Add to a workout**. Sets with different weights: "25, 27.5 kg" and "8, 10", in the order of the sets.

**Results** [33]: Heaviest · One rep / חזרה אחת (an estimate; the tab says "Calculated from your sets, not lifted.", and it is not among "Your best") · Total lifted; the titles keep their size and stand below each other at accessibility sizes. Under the big number what it is: "kg, your best", "kg, estimated", "kg, least help", "kg, most in one workout". Heaviest and One rep draw one point per seven days (the best), counted back from the newest workout; a lighter week only when its seven days have nothing else. Total lifted and "Every workout" keep everything. Period menu 3 months, 6 months, 1 year, all; your best (the row "Most reps at 40 kg" opens all weights); every workout, tap opens it. For assistance [33b] the line goes down, a sentence says that this is good, the first is "Least help" / "הכי מעט עזרה" and the others are hidden. A set of more than 15 reps gives no estimate.

**Past workouts** [35] [36]: list by month or calendar; the choice is remembered. Finished means a full plate with a tick. In the calendar the day is the full plate with the initials of the workout below it ("UA"), a walk has its icon, and a line at the bottom explains the initials. Two workouts with the same initials: first two letters. Walks and runs without a workout are in the list. The newest workout with a new heaviest weight says "Heaviest yet" under its date. Warm-ups are not counted. A day with several entries shows their number. Months swipe; time goes forward in reading direction.

**One past workout** [37]: numbers, then the sets with what was still possible, notes, walks. Neighbouring sets with the same weight, kind and answer share a line ("35 kg × 15, 15, 15"), and the answer stands once at its end: "could do 2 more" / "נשאר כוח לעוד 2" (no more, 1 more, 4+ more, 1 or 2 more). An unanswered set shows only its numbers. A tap on the sets opens "Change this workout" at that exercise; the name opens the exercise. "…" [38]: Change this workout · Do it again · Add a note · Delete workout.

- *Change this workout* [37b]: the page switches to edit mode. Date and time on top. Each set row opens "change a set"; each exercise gets **Add set**, Swap and Take out; at the end **Add exercise**. At the top **Save** / שמירה keeps everything, the cross nothing (asks once if something changed). Open sets: "2 sets are not ticked and will go." / "2 סטים לא סומנו ויימחקו.", with **Save without these sets** / שמירה בלי הסטים האלה. No timer, no question. "Change a set" shows weight and repetitions first; the kind, the question and half steps are in the closed row **More about this set** / עוד על הסט, which names the kind and the answer. Under the kind one line only for a drop set ("Less weight, no pause") and to failure ("No further rep was possible").
- *Do it again*: starts a workout with the same exercises and numbers. If one is open: alert "Another workout is open" with **Go there** / מעבר אליו and **Not now**.

**Body weight** [39]: the 7-day average with "7-day average" / "ממוצע של 7 ימים" in small grey under it (not for one weigh-in), one sentence ("Down 0.23 kg a week. Your goal needs 0.21."), chart (points = weigh-ins, hollow = not exact, line = average, band = goal with its date as text; one true time axis that ends today), **Weigh in**, the last two weigh-ins, waist. All weigh-ins [39b]: "All" / הכול at the end of the list. Tap one to change or delete it. "…": Your goal · Chart period (3 months, 6 months, 1 year, all) / תקופה בתרשים. Tap the chart: day, weigh-in, average.

| Judgement | Headline | Hebrew |
|---|---|---|
| on track | On track | בקצב הנכון |
| faster | Faster than you need | מהר ממה שצריך |
| slower | Slower than you need | לאט ממה שצריך |
| in range | You're there | הגעת ליעד |
| no goal | Set a goal to see if you are on track. | יעד יראה אם הקצב נכון. |
| too few | Weigh in on 2 more days to see the trend. | עוד שקילות ב-2 ימים, ורואים מגמה. |
| none lately | Last weigh-in on March 2. | השקילה האחרונה הייתה ב-2 במרץ. |
| date passed | The goal date has passed. **New date** | תאריך היעד עבר. **תאריך חדש** |

**Weigh in** [40]: starts with the last value, and **Save** works at once and names what it stores ("Save 81.5 kg" / "שמירת 81.5 ק״ג", the name changes with the number). Without an earlier value Save waits for a number and says only "Save". Changing a stored entry: "Save". ±0.1 (hold for fast), tap to type. Date and time not in the future. **Waist** [41] [42]: same, ±0.5 cm. **Goal** [43]: from, to, date (optional), start. Lowest above highest: "The first number must be the smaller one." / "המספר הראשון צריך להיות הקטן."

### 6.4 Settings and backup

**Settings** [60] [61]: a backup that is due stands first, with a dot ("Save a copy of your log" / "כדאי לשמור גיבוי של היומן"), else it is near the bottom, never both; units, first day of the week, sound, vibration, alarm, backup, about; Language is chosen in the app: Automatic (as the iPhone) / אוטומטי (כמו ב־iPhone), English, עברית, each language in its own name, and it changes at once, words and direction; while the app is shown in another language than it started in, one line below says "Some iPhone screens change at the next start." / "חלק ממסכי ה־iPhone יתחלפו בפתיחה הבאה."; the appearance follows the iPhone. The warning row appears only when notifications (or, with the alarm on, alarms) are not allowed.

**Sound** (row under "When the rest is over", its value is the chosen name) opens a list: No sound, Iron, Ring bell, Three beeps, Chime (standard), Deep, Click-click. A tap chooses and plays at once, also in silent mode (music turned down for the length of the sound; a new tap cuts off the one before); a tick shows the choice. Under the list, two short sentences about silent mode. The same sound in the open app and the notification; the alarm of "Ring like an alarm" has the iPhone's alarm sound (D-571). At the end of a rest in the open app: headphones, car and "Ring like an alarm" are heard in silent mode and turn other audio down for the length of the sound; the speaker follows silent mode.

**Reminders** (its own group after "When the rest is over"; value Off / כבויות or On / פועלות) opens a page with two switches, both off: **Training days** / ימי אימון (time, the next reminder with the workout's mark; "Only on the days of your plan. Never after you have started.") and **Weigh-in** / שקילה (time, seven day circles like set chips, at the accessibility sizes seven rows with ticks; "Two mornings a week are enough to see the trend."). iOS is asked at the first switch. When it says no the switch stays on and one row below it says "Notifications are off", "Reminders wait until you allow them.", **Turn on in iPhone Settings**. The notifications: "Upper B today" with "7 exercises, about 45 minutes" (", a lighter week" in one), and "Weigh-in" with "Before breakfast is easiest to compare."; a tap opens Today, or Today with the weigh-in sheet. Never "you missed".

**Backup** [62]: age of the last copy in words ("No copy yet" / "עוד אין גיבוי"); the Hebrew word for a copy of the data is גיבוי everywhere. First sentence: "Everything is on this iPhone only. A copy holds your workouts, plans, own exercises and weight." (other wording with iCloud). Order: the main button, send, restore, and last "For a computer" / למחשב with the spreadsheet and "File format" / מבנה הקובץ. After 30 days without a copy the line on Today's gear gets a dot and the headline here says "Time for a new copy" / "הגיע הזמן לגיבוי חדש". **Save a copy to Files** is the JSON file. Restore: choose, check [63], done [64]. Nothing changes: "Everything in this copy is already here." / "כל מה שבגיבוי כבר נמצא כאן." with **OK**. Not possible:

| Case | English | Hebrew |
|---|---|---|
| not our file | This is not a NextSet copy. | זה לא גיבוי של NextSet. |
| damaged | This copy is damaged and can't be used. | הגיבוי פגום ואי אפשר להשתמש בו. |
| newer app | This copy is from a newer NextSet. Update the app first. | הגיבוי מגרסה חדשה יותר. קודם צריך לעדכן את האפליקציה. |
| failed | Restoring didn't work. Nothing was changed. | השחזור לא הצליח. שום דבר לא השתנה. |

**About** [65]: version and three promises. If iCloud sync is on, the first one is "Everything stays on this iPhone and in your iCloud." / "הכול נשאר ב-iPhone הזה וב-iCloud שלך."

### 6.5 Messages

- **Undo message** [70] for every delete outside the SetLine. Words: "*Name* left out", "Set 2 deleted", "Workout deleted", "Walk deleted", "*Name* taken out of the plan", "Plan deleted", "*Name* put away", "Weigh-in deleted".
- **Error** [71]: a system alert with what was not saved, that the rest is safe, **Try again** and **Not now**. The numbers stay on the screen.
- **Undo failed**: "That could not be brought back." / "לא הצלחנו להחזיר את זה."
- **Data does not open** [72]: nothing else is reachable. Technical details opens the error text with Copy.

### 6.6 Lock Screen and Dynamic Island

[73] [74]. Dark in both modes; workout colour in its dark values. Picture, next set, time as the largest thing, bar, "+30 s", "Skip". `Text(timerInterval:)` and `ProgressView(timerInterval:)` so that it runs without the app. Over: "Rest over" and only **OK** / **סגירה**, through the stale date. It closes the message and logs nothing, so it is never called "Done". Text grows up to accessibility 1. The picture is a rendered image; it does not move. Compact: ring and time. Next to another app: ring only.

## 7. Movement

| What | How | Reduce Motion |
|---|---|---|
| workout opens, closes | system cover; the plate grows from Today with `matchedTransitionSource` | fade |
| set logged | button to 94 % and back, spring 0.34 s; chip tick pops from 70 %; question slides up 8 pt, 0.28 s | fade 0.12 s |
| exercise change | stage and numbers slide 70 pt and fade, 0.38 s, dock stands still | fade |
| number change | none: the digits change at once. Rolling digits were cut on a real iPhone (31 Dec), so large numbers use neither `.numericText()` nor `minimumScaleFactor` | none |
| rest ring | runs evenly | jumps every 5 s |
| Undo | reverse of logging | fade |
| rest over | ring closes, one soft pulse of 4 % | none |
| finish | muscles fill one after the other, 0.6 s in total; the plate slides on the bar when Today comes back, 0.8 s | shown at once |
| person | see Person in 4.2 | still picture |

Nothing else moves. No confetti.

## 8. VoiceOver

- Order on the workout screen: exercise, reason, seat, set line, Undo, chips or answers, weight, reps, main button, rest, +30, skip, swap, list, menu. Focus goes to the question after logging.
- The person and the plate are hidden; the name carries them.

| Element | Label, value | Actions |
|---|---|---|
| ☰ pill | "Upper A, exercise 2 of 7. All exercises" | |
| progress bar | hidden | |
| weight | "Weight, 45 kilograms in each hand" | adjustable: up and down one step; double tap: type |
| reps | "Repetitions, 11" | adjustable |
| PlateButton | "Log set 2, 45 kilograms, 11 repetitions" | hint "Starts the rest" |
| chip, done | "Set 1, done, 45 kilograms, 11 repetitions, 2 more possible", or "no answer yet" | Change, Not done, Delete |
| chip, current | "Set 2, current", hint "Opens the menu" | Warm-up, Drop set, To failure, Delete |
| answers | "None", "1 more" … "4 or more", "Skip the question" | |
| rest | "Rest, 1 minute 42", updates only on focus | |
| exercise in the list | "One-Arm DB Row, 3 sets, not started" | Go there, Move up, Move down, Take out |
| week plate | "Upper B, Wednesday, not done" | |
| body map | "Sets in the last 7 days: back 11, thighs 14, …" | |
| charts | `AXChart` with title, axes and points | |

Announced: "Set 1 saved", "Rest over", every Undo message, the next exercise after it slides in. With VoiceOver on, the next exercise slides in only after the question is answered or skipped.

Hebrew labels use the visible words; units are spoken in full ("קילוגרם", "חזרות").

## 9. Large text

From `accessibility1` the layouts change (`dynamicTypeSize.isAccessibilitySize`). Nothing is cut off; everything scrolls except the workout screen.

| Screen | Change |
|---|---|
| Today [90] | "…" and gear on top, headline, sentence, person, Start pinned above the tab bar. News line and week follow below when scrolling; the week becomes a list |
| Workout [91] | no person, reason, offer or Swap in the first view; they are the first entries of "…". Pill shows only "2 of 7". Short question "How many more reps?" above five answers 62 high with "0" for None. Weight and reps as two rows with round buttons of 68. The button becomes a full capsule of 92, the ring a bar under it, then time, +30 s, Skip |
| Menu of the workout [91d] | Too heavy? 14 kg or Go up to 18 kg (if there is an offer) · Swap · Pin 9 (opens note and seat) · Why this weight (shows the reason) — How to do it, past results · Note and seat · Leave it out today — Add a walk or run · Take it easy today — End workout · Discard workout. It scrolls |
| Workout, no question | the chips take the place of the answers |
| Change a set | scrolls; button pinned |
| Progress [92] | headline, sentence, map, then a list "Back 11 sets"; rows below |
| Rows everywhere | picture above the text, value below it; handles become Move up / Move down |
| Plan | one plate per row |
| Calendar, tab bar, Live Activity | stop growing at accessibility 1 |

The set numbers do not grow: at 104 they are already larger than the largest text style. In [91], [91b] and [91c] they are 100, 78, 62 for 2, 3, 4 digits.

Between `large` and `xxxLarge` the text grows and the stage gives way: first the reason goes to one line, then the person shrinks to 160.

## 10. Hebrew

Pictures: dark [80] to [86], [88], [88b], [89b], [90b]; light [87], [87b], [88c], [89], [89c], [91e].

- Full mirror: weight is on the right, reps on the left, timer on the right, person at the left edge. Minus is on the right.
- A weight with its unit and reps runs from the right: "45 ק״ג × 11", the 45 at the right end.
- Not mirrored: times, the person, charts (time runs left to right), plates.
- Exercise and plan names stay as entered, each in its own left-to-right piece, aligned to the right.
- No masculine commands: nouns ("הוספת תרגיל") or plural ("מתחילים"). "ק״ג", "ליב׳", "ס״מ", with the Hebrew mark ״.
- Undo is "ביטול"; a dialog never uses "ביטול" for Cancel, it uses "לא עכשיו" or "סגירה".

## 11. Exact words

Numbers and names are sample values. Every string goes into the string catalog in both languages with plural forms; Hebrew has "one", "two" and "other" ("סט אחד", "שני סטים", "3 סטים"). A wording that appears on several screens stands at the first one. Words that are not in a picture stand in sections 5 to 9.

**01-first-start.png**

| English | Hebrew |
|---|---|
| Always know your next set | תמיד יודעים מה הסט הבא |
| The example: four workouts a week, two for the upper body, two for the legs. Change anything, any time. | הדוגמה: ארבעה אימונים בשבוע, שניים לפלג הגוף העליון ושניים לרגליים. אפשר לשנות הכול, מתי שרוצים. |
| Weights in | יחידת משקל |
| Start with the example | מתחילים עם הדוגמה |
| Build my own | תוכנית משלי |
| I have a backup | יש לי גיבוי |

**02-today.png**

| English | Hebrew |
|---|---|
| 7 exercises, about 50 minutes | 7 תרגילים, בערך 50 דקות |
| Chest Press goes up to 42.5 kg | Chest Press עולה ל-42.5 ק״ג |
| 12 in every set last time, with reps to spare. | בפעם הקודמת 12 בכל הסטים, ונשאר עוד כוח. |
| Start | מתחילים |

**03-today-rest-day.png**

| English | Hebrew |
|---|---|
| Tuesday, March 17 | יום שלישי, 17 במרץ |
| Rest day | יום מנוחה |
| Two workouts done, two to go. | שני אימונים בוצעו, עוד שניים. |
| tomorrow | מחר |
| 7 exercises, about 45 minutes | 7 תרגילים, בערך 45 דקות |
| Walk or run | הליכה או ריצה |
| Weigh in | שקילה |
| Done | בוצע |

**04-today-workout-open.png**

| English | Hebrew |
|---|---|
| 5 of 17 sets, 14 minutes in | 5 מתוך 17 סטים, כבר 14 דקות |
| Next: | הבא: |
| Set 3, 45 kg × 10. Rest 1:12 | סט 3, 45 ק״ג × 10. מנוחה 1:12 |
| Continue | ממשיכים |
| Open | פתוח |

**05-today-no-plan.png**

| English | Hebrew |
|---|---|
| What are we training? | מה מתאמנים היום? |
| A plan tells you every day what is next. Start with ours or put your own together. | תוכנית אומרת בכל יום מה הבא בתור. אפשר להתחיל משלנו או לבנות משלך. |
| Train without a plan | אימון בלי תוכנית |

**06-today-no-history.png**

| English | Hebrew |
|---|---|
| Your first workout: start light | אימון ראשון: מתחילים קל |
| Next time the app knows your weights. | בפעם הבאה המשקלים כבר יחכו כאן. |

**07-today-done.png**

| English | Hebrew |
|---|---|
| Done for today | זהו להיום |
| Upper A, 17 sets in 48 minutes | Upper A, 17 סטים ב-48 דקות |
| 6 exercises, about 45 minutes | 6 תרגילים, בערך 45 דקות |

**08-today-menu.png**

| English | Hebrew |
|---|---|
| Take it easy today | היום לוקחים בקלות |
| No added weight, no floor exercises | בלי להוסיף משקל, בלי תרגילי רצפה |
| Add a walk or run | הוספת הליכה או ריצה |

**09-today-all-exercises.png**

| English | Hebrew |
|---|---|
| 17 sets, about 50 minutes | 17 סטים, בערך 50 דקות |
| Last time | בפעם הקודמת |
| as last time | כמו בפעם הקודמת |
| each hand | בכל יד |

**10-workout-ready.png**

| English | Hebrew |
|---|---|
| 1 of 7 | 1 מתוך 7 |
| You did 12 in every set. Today a bit heavier. | בפעם הקודמת 12 בכל הסטים. היום קצת יותר. |
| Seat 4 | מושב 4 |
| Set 1 of 3 | סט 1 מתוך 3 |
| last time 40 kg × 12 | בפעם הקודמת 40 ק״ג × 12 |
| Then rest | אחר כך |
| Log set 1 | סט 1 בוצע |

**11-workout-resting.png**

| English | Hebrew |
|---|---|
| 2 of 7 | 2 מתוך 7 |
| Do 12 in every set, then add weight. | כשיהיו 12 בכל הסטים, מוסיפים משקל. |
| Pin 9 | פין 9 |
| How many more reps could you do? | כמה חזרות עוד נשארו לך? |
| None | אף אחת |
| Log set 2 | סט 2 בוצע |
| Skip rest | דילוג על המנוחה |

**12-workout-answered.png**

| English | Hebrew |
|---|---|
| Set 1: 45 kg × 11, 2 more possible | סט 1: 45 ק״ג × 11, היו עוד 2 חזרות |

**13-workout-rest-over.png**

| English | Hebrew |
|---|---|
| Rest over | סוף המנוחה |

**14-workout-first-time.png**

| English | Hebrew |
|---|---|
| First time: start light, aim for 10–12. | פעם ראשונה: מתחילים קל, 10–12 חזרות. |
| Weight? | משקל? |

**15-workout-last-set.png**

| English | Hebrew |
|---|---|
| 3 of 7 | 3 מתוך 7 |
| how many more reps? | כמה חזרות עוד? |
| kg in each hand | ק״ג בכל יד |

**16-workout-all-done.png**

| English | Hebrew |
|---|---|
| 7 of 7 | 7 מתוך 7 |
| The last one. | התרגיל האחרון. |
| All 17 sets done | כל 17 הסטים בוצעו |
| Still feeling good? Add something. | נשאר עוד כוח? אפשר להוסיף. |
| Another set | עוד סט |
| Add exercise | הוספת תרגיל |
| Finish | סיום האימון |

**17-workout-list.png**

| English | Hebrew |
|---|---|
| 4 of 17 sets done, 10 minutes | 4 מתוך 17 סטים בוצעו, 10 דקות |
| 3 sets done | 3 סטים בוצעו |
| Now, set 2 of 3 | עכשיו, סט 2 מתוך 3 |
| , each hand | בכל יד |
| Hold a row to move it. Swipe to take it out. | לחיצה ארוכה מזיזה שורה. החלקה מוציאה אותה. |

**18-workout-change-set.png**

| English | Hebrew |
|---|---|
| Not done | לא בוצע |
| Delete set | מחיקת סט |
| Set 1 | סט 1 |
| Warm-up | חימום |
| Normal | רגיל |
| Drop set | דרופ סט |
| To failure | עד כשל |
| Between 1 and 2 | בין 1 ל-2 |
| Sets 2 and 3 change to 50 kg too. | גם סטים 2 ו-3 עוברים ל-50 ק״ג. |
| Only this one | רק הסט הזה |
| Was | היה |
| Save | שמירה |

**19-workout-typing.png**

| English | Hebrew |
|---|---|
| Set 1 of 3. Start light. | סט 1 מתוך 3. מתחילים קל. |
| Sets 2 and 3 take this weight too. | גם סטים 2 ו-3 יקבלו את המשקל הזה. |
| Reps | חזרות |

**20-workout-swap.png**

| English | Hebrew |
|---|---|
| Machine taken? | המכשיר תפוס? |
| Same muscles, just for today. | אותם שרירים, רק להיום. |
| Last time 40 kg × 14 | בפעם הקודמת 40 ק״ג × 14 |
| Last time 45 kg × 13 | בפעם הקודמת 45 ק״ג × 13 |
| Last time 25 kg of help × 8 | בפעם הקודמת 25 ק״ג עזרה × 8 |
| Not done yet | עוד לא בוצע |
| All exercises | כל התרגילים |

**21-workout-menu.png**

| English | Hebrew |
|---|---|
| How to do it, past results | איך עושים, ותוצאות קודמות |
| Note and seat | הערה ומושב |
| Leave it out today | בלי התרגיל הזה היום |
| No added weight | בלי להוסיף משקל על המכשירים |
| End workout | סיום האימון |
| Discard workout | מחיקת האימון |

**22-workout-note-seat.png**

| English | Hebrew |
|---|---|
| Seat or pin | מושב או פין |
| Shown every time you do this exercise. | יופיע בכל פעם שעושים את התרגיל. |
| Note for this exercise | הערה לתרגיל |
| Elbows down, not back. | מרפקים למטה, לא אחורה. |
| Note for the workout | הערה לאימון |
| How did it go? | איך היה? |

**23-workout-cardio.png**

| English | Hebrew |
|---|---|
| Saved with this workout. | נשמר עם האימון הזה. |
| Walk | הליכה |
| Run | ריצה |
| Treadmill | הליכון |
| Bike | אופניים |
| Rowing | חתירה |
| Elliptical | אליפטיקל |
| Stairs | מדרגות |
| Swim | שחייה |
| Other | אחר |
| minutes | דקות |
| Speed | מהירות |
| – km/h | – קמ״ש |
| Incline | שיפוע |
| Add | הוספה |

**24-workout-easy-day.png**

| English | Hebrew |
|---|---|
| Taking it easy | היום לוקחים בקלות |
| Same as last time, no more. | כמו בפעם הקודמת, לא יותר. |

**25-end-sets-not-ticked.png**

| English | Hebrew |
|---|---|
| End here? | מסיימים כאן? |
| 13 sets are not ticked. Only the 4 you ticked are saved. | 13 סטים לא סומנו. רק 4 הסטים שסומנו יישמרו. |
| Keep going | ממשיכים להתאמן |
| End and save 4 sets | סיום ושמירה של 4 סטים |

**26-finished.png**

| English | Hebrew |
|---|---|
| Good work | אימון יפה |
| 17 sets in 48 minutes, 6,123 kg lifted. | 17 סטים ב-48 דקות, 6,123 ק״ג ביחד. |
| More than last time in 4 of 7 exercises. | יותר מהפעם הקודמת ב-4 מתוך 7 תרגילים. |
| Heaviest Chest Press yet | שיא חדש ב-Chest Press |
| 42.5 kg × 10, up from 40 kg | 42.5 ק״ג × 10, לפני כן 40 ק״ג |
| Next: Lower A, tomorrow | הבא: Lower A, מחר |
| Add a note | הוספת הערה |
| See every set | כל הסטים |

**70-undo-message.png**

| English | Hebrew |
|---|---|
| Seated DB Shoulder Press left out | Seated DB Shoulder Press הוסר |

**71-error-message.png**

| English | Hebrew |
|---|---|
| Set 2 was not saved | סט 2 לא נשמר |
| Saving went wrong. Your other sets are safe. | משהו השתבש בשמירה. שאר הסטים שמורים. |
| Not now | לא עכשיו |
| Try again | לנסות שוב |

**72-data-error.png**

| English | Hebrew |
|---|---|
| Your training log won’t open right now | יומן האימונים לא נפתח כרגע |
| Nothing was deleted. Your workouts are still on this iPhone. | שום דבר לא נמחק. האימונים עדיין שמורים ב-iPhone הזה. |
| Save a copy of the data | שמירת גיבוי של הנתונים |
| Technical details | פרטים טכניים |

**73-live-activity-lock-screen.png**

| English | Hebrew |
|---|---|
| Next: set 2 | הבא: סט 2 |
| Skip | דילוג |

**74-dynamic-island.png**

| English | Hebrew |
|---|---|
| Compact | קומפקטי |
| Next to another app | ליד אפליקציה אחרת |
| Held down | לחיצה ארוכה |
| Set 2: | סט 2: |
| OK | סגירה |

**30-progress.png**

| English | Hebrew |
|---|---|
| You’re getting stronger | הכוח שלך עולה |
| 12 of 20 exercises went up in 8 weeks. | 12 מתוך 20 תרגילים עלו ב-8 שבועות. |
| Shoulders | כתפיים |
| Chest | חזה |
| Abs | בטן |
| Thighs | ירך קדמית |
| Back | גב |
| Arms | ידיים |
| Back thighs | ירך אחורית |
| Calves | תאומים |
| Sets in the last 7 days. Stronger colour, more sets. | סטים ב-7 הימים האחרונים. צבע חזק יותר, יותר סטים. |
| 15 of 16 workouts | 15 מתוך 16 אימונים |
| in the last 4 weeks | ב-4 השבועות האחרונים |
| Chest Press 42.5 kg | Chest Press 42.5 ק״ג |
| 35 kg in January | בינואר 35 ק״ג |
| 81.4 kg, on track | 81.4 ק״ג, בקצב |
| Down 0.2 kg a week | 0.2 ק״ג פחות בכל שבוע |

**31-progress-thin-data.png**

| English | Hebrew |
|---|---|
| A good start | התחלה טובה |
| 2 workouts so far. After 2 more you see here what is going up. | 2 אימונים עד עכשיו. עוד 2, ורואים כאן מה עולה. |
| 2 of 4 workouts | 2 מתוך 4 אימונים |
| this week | השבוע |
| 13 done once | 13 בוצעו פעם אחת |
| Weight | משקל גוף |
| See where it is going. | כמה שקילות, ורואים את הכיוון. |

**32-progress-one-exercise.png**

| English | Hebrew |
|---|---|
| Push until your arms are almost straight, then slowly back. | דוחפים עד שהידיים כמעט ישרות, וחוזרים לאט. |
| Up 7.5 kg since January | 7.5 ק״ג יותר מאז ינואר |

**33-progress-records.png**

| English | Hebrew |
|---|---|
| Heaviest | הכי כבד |
| One rep | חזרה אחת |
| Total lifted | המשקל כולו |
| All | הכול |
| Your best | השיאים שלך |
| Heaviest set | הסט הכי כבד |
| One rep, estimated | חזרה אחת, הערכה |
| Most reps at 40 kg | הכי הרבה חזרות ב-40 ק״ג |
| Every workout | כל האימונים |

**34-progress-all-exercises.png**

| English | Hebrew |
|---|---|
| Search | חיפוש |
| Up 2.5 kg today | 2.5 ק״ג יותר היום |
| One rep more today | חזרה אחת יותר היום |
| Same as last time | כמו בפעם הקודמת |
| Up 5 kg on Thursday | 5 ק״ג יותר ביום ה׳ |

**35-past-workouts-list.png**

| English | Hebrew |
|---|---|
| List | רשימה |
| Calendar | לוח שנה |
| 32 workouts | 32 אימונים |
| since January 18 | מאז 18 בינואר |
| March | מרץ |
| 17 sets, 48 minutes | 17 סטים, 48 דקות |
| 30 minutes, 5 km/h | 30 דקות, 5 קמ״ש |
| 16 sets, 45 minutes | 16 סטים, 45 דקות |
| 16 sets, 44 minutes | 16 סטים, 44 דקות |
| 16 sets, 46 minutes | 16 סטים, 46 דקות |
| 17 sets, 49 minutes | 17 סטים, 49 דקות |
| 16 sets, 43 minutes | 16 סטים, 43 דקות |

**36-past-workouts-calendar.png**

| English | Hebrew |
|---|---|
| March 2026 | מרץ 2026 |

**37-one-past-workout.png**

| English | Hebrew |
|---|---|
| Sunday, March 15, 9:42 to 10:30 | יום ראשון, 15 במרץ, 9:42 עד 10:30 |
| sets | סטים |
| kg in total | ק״ג סך הכול |
| 2 more possible | היו עוד 2 חזרות |
| Heaviest yet | הכי כבד עד היום |
| 1 more possible | הייתה עוד חזרה אחת |

**38-past-workout-menu.png**

| English | Hebrew |
|---|---|
| Change this workout | תיקון האימון |
| Do it again | לעשות שוב |
| Delete workout | מחיקת האימון |

**39-body-weight.png**

| English | Hebrew |
|---|---|
| On track | בקצב הנכון |
| Down 0.23 kg a week. You need 0.14. | ירידה של 0.23 ק״ג בשבוע. צריך 0.14. |
| Goal 77–79 kg by Jul 12 | היעד 77–79 ק״ג, עד 12.7 |
| Waist | מותניים |
| cm | ס״מ |
| 1.5 cm less since January | 1.5 ס״מ פחות מאז ינואר |

**40-log-weight.png**

| English | Hebrew |
|---|---|
| Your weight | המשקל שלך |
| Last time 81.5 kg, on Friday | בפעם הקודמת 81.5 ק״ג, ביום ו׳ |
| When | מתי |
| Today, 7:10 | היום, 7:10 |
| Not exact (clothes, other scale) | לא מדויק (עם בגדים או במאזניים אחרים) |

**41-waist.png**

| English | Hebrew |
|---|---|
| Once a week is enough. | פעם בשבוע זה מספיק. |
| Measure waist | מדידת מותניים |

**42-log-waist.png**

| English | Hebrew |
|---|---|
| Your waist | היקף המותניים |
| Last time 90.5 cm, a week ago | בפעם הקודמת 90.5 ס״מ, לפני שבוע |

**43-goal.png**

| English | Hebrew |
|---|---|
| Your goal | היעד שלך |
| A range, not one number. | טווח, לא מספר אחד. |
| From | מינימום |
| To | מקסימום |
| Reach it by | עד מתי |
| Jul 12, 2026 | 12.7.2026 |
| Started at | נקודת התחלה |
| That is 0.14 kg a week from now on. | כלומר 0.14 ק״ג בשבוע מעכשיו. |

**50-plan-week.png**

| English | Hebrew |
|---|---|
| Your week | השבוע שלך |
| Four workouts, three days off. | ארבעה אימונים, שלושה ימי מנוחה. |
| Add a workout | הוספת אימון |

**51-plan-one-workout.png**

| English | Hebrew |
|---|---|
| Every Wednesday | בכל יום רביעי |
| 16 sets, about 45 minutes | 16 סטים, בערך 45 דקות |
| 3 sets of 12–15 | 3 סטים של 12–15 |
| 2 sets of 12–15 | 2 סטים של 12–15 |
| 2 sets of 10–12 | 2 סטים של 10–12 |
| 2 sets of 15–18 | 2 סטים של 15–18 |

**52-plan-one-exercise.png**

| English | Hebrew |
|---|---|
| Sets | סטים |
| Fewest reps | מינימום חזרות |
| Most reps | מקסימום חזרות |
| Rest | מנוחה |
| Go up by | תוספת משקל |
| Take out | הסרה מהאימון |

**53-exercise-library.png**

| English | Hebrew |
|---|---|
| Name or muscle | שם או שריר |
| Last 40 kg × 12 | לאחרונה 40 ק״ג × 12 |
| Last 35 kg × 14 | לאחרונה 35 ק״ג × 14 |

**54-exercise-settings.png**

| English | Hebrew |
|---|---|
| Exercise settings | הגדרות התרגיל |
| Chest. Also shoulders and triceps. | חזה. וגם כתפיים ויד אחורית. |
| Weight means | איך רושמים משקל |
| All of it | המשקל כולו |
| Used in every workout, unless the workout has its own numbers. | בכל האימונים, אלא אם לאימון יש מספרים משלו. |
| In your plan | בתוכנית שלך |
| Sunday | יום ראשון |
| Notes on form | דגשים לביצוע |
| Video link | קישור לסרטון |

**55-own-exercise.png**

| English | Hebrew |
|---|---|
| Your own exercise | תרגיל משלך |
| Name | שם |
| Muscle | שריר |
| Equipment | ציוד |
| Machine | מכשיר |
| Plates only | רק הפלטות |
| Done on the floor | תרגיל על הרצפה |
| On easy days another exercise is offered instead. | בימים קלים יוצע תרגיל אחר במקומו. |

**56-movement-picker.png**

| English | Hebrew |
|---|---|
| Which looks closest? | מה הכי דומה? |
| The person shows this movement. | הדמות תראה את התנועה הזאת. |
| No picture, only the muscle | בלי תמונה, רק השריר |

**57-plan-menu.png**

| English | Hebrew |
|---|---|
| Rename plan | שינוי השם |
| Change the order | שינוי הסדר |
| Copy this plan | העתקת התוכנית |
| My other plans | התוכניות האחרות שלי |
| Delete plan | מחיקת התוכנית |

**58-plan-build-own.png**

| English | Hebrew |
|---|---|
| Which days do you train? | באילו ימים מתאמנים? |
| Workout 1 | אימון 1 |
| Sunday, no exercises yet | יום ראשון, עוד אין תרגילים |
| Workout 2 | אימון 2 |
| Wednesday, no exercises yet | יום רביעי, עוד אין תרגילים |
| Add exercises to Workout 1 | הוספת תרגילים לאימון 1 |
| Use the example instead | לקחת את הדוגמה |

**59-all-plans.png**

| English | Hebrew |
|---|---|
| Your plans | התוכניות שלך |
| Today follows the ticked one. Past workouts always stay. | המסך ״היום״ הולך לפי המסומנת. אימונים קודמים תמיד נשארים. |
| 4 workouts, the one you train with | 4 אימונים, זו התוכנית שלך עכשיו |
| Holiday, short | חופש, קצר |
| 2 workouts | 2 אימונים |
| Use this | לעבור לזו |
| New plan | תוכנית חדשה |

**75-workout-open-elsewhere.png**

| English | Hebrew |
|---|---|
| 4 of 17 sets | 4 מתוך 17 סטים |

**60-settings.png**

| English | Hebrew |
|---|---|
| Settings | הגדרות |
| Week starts on | תחילת השבוע |
| Changing the unit only changes how weights are shown. | שינוי היחידה משנה רק את התצוגה. |
| When the rest is over | כשהמנוחה נגמרת |
| Sound | צליל |
| No sound | ללא צליל |
| Iron | ברזל |
| Ring bell | גונג של זירה |
| Three beeps | שלושה צפצופים |
| Chime | פעמון רך |
| Deep | עמוק |
| Click-click | קליק־קליק |
| A tap here always plays the sound. In silent mode a rest ends without it on the speaker or a locked iPhone, unless “Ring like an alarm” is on. | הקשה כאן תמיד משמיעה את הצליל. במצב שקט הוא לא יושמע בסוף מנוחה, לא ברמקול ולא ב-iPhone נעול, אלא אם „צלצול כמו שעון מעורר” פועל. |
| Vibration | רטט |
| Ring like an alarm | צלצול כמו שעון מעורר |
| Even in silent mode, until you stop it. | גם במצב שקט, עד שעוצרים. |
| Backup and restore | גיבוי ושחזור |
| About | על האפליקציה |

**61-settings-more.png**

| English | Hebrew |
|---|---|
| Notifications are off | ההתראות כבויות |
| With the phone locked you would miss the end of a rest. | כשהטלפון נעול לא תהיה התראה בסוף מנוחה. |
| Turn on in iPhone Settings | הפעלה בהגדרות ה-iPhone |
| Language | שפה |
| English | עברית |
| Light or dark | בהיר או כהה |
| Like the iPhone | כמו ה-iPhone |

**62-backup.png**

| English | Hebrew |
|---|---|
| Backup | גיבוי |
| Your last copy is 2 weeks old | הגיבוי האחרון מלפני שבועיים |
| Everything is on this iPhone only. A copy keeps it safe if the phone is lost. | הכול נמצא רק ב-iPhone הזה. עותק שומר על הנתונים אם הטלפון הולך לאיבוד. |
| Save a copy to Files | שמירת גיבוי ב״קבצים״ |
| Send the copy | שליחת הגיבוי |
| All sets as a spreadsheet | כל הסטים כטבלה |
| The spreadsheet (CSV) is for reading. It can’t be restored. | הטבלה (CSV) מיועדת לקריאה. אי אפשר לשחזר ממנה. |
| Restore | שחזור |
| Choose a copy | בחירת גיבוי |
| You see what changes before anything is saved. | לפני שמשהו נשמר רואים מה ישתנה. |
| File format | מבנה הקובץ |

**63-restore-check.png**

| English | Hebrew |
|---|---|
| Restore this copy? | לשחזר מהגיבוי הזה? |
| From March 1, 2026. Nothing is saved yet. | מ-1 במרץ 2026. עדיין לא נשמר כלום. |
| Workouts | אימונים |
| 23 are already here | 23 כבר נמצאים כאן |
| Exercises | תרגילים |
| 1 new, 36 already here | 1 חדש, 36 כבר כאן |
| Plans | תוכניות |
| 1 changed | 1 תשתנה |
| Weight and waist | משקל והיקף |
| 4 new | 4 חדשים |
| Newer things on this iPhone stay. Your 8 workouts since March 1 are kept. | דברים חדשים יותר ב-iPhone נשארים. 8 האימונים מאז 1 במרץ נשמרים. |
| Leave everything as it is | להשאיר הכול כמו שהוא |

**64-restore-done.png**

| English | Hebrew |
|---|---|
| All back | הכול חזר |
| 1 exercise and 4 weigh-ins were added. 1 plan was updated. | נוספו תרגיל אחד ו-4 שקילות. תוכנית אחת עודכנה. |

**65-about.png**

| English | Hebrew |
|---|---|
| About | על האפליקציה |
| Version 1.0 | גרסה 1.0 |
| Everything stays on this iPhone. | הכול נשאר ב-iPhone הזה. |
| No account, no ads, no tracking. | בלי חשבון, בלי פרסומות, בלי מעקב. |
| Works without a connection. | עובד גם בלי אינטרנט. |

**91-largest-text-workout-resting.png**

| English | Hebrew |
|---|---|
| How many more reps? | כמה חזרות עוד נשארו? |

**92-largest-text-progress.png**

| English | Hebrew |
|---|---|
| 12 of 20 exercises up in 8 weeks | 12 מתוך 20 תרגילים עלו ב-8 שבועות |

**27-workout-third-increase.png**

| English | Hebrew |
|---|---|
| 4 of 6 | 4 מתוך 6 |
| 15 in every set. A third step up today is a lot. | 15 בכל הסטים. עלייה שלישית היום זה הרבה. |
| Go up to 18 kg | לעלות ל-18 ק״ג |
| Warm-up: 8 kg × 12 | חימום: 8 ק״ג × 12 |

**07b-today-week-done.png**

| English | Hebrew |
|---|---|
| Thursday, March 19 | יום חמישי, 19 במרץ |
| Week done | השבוע הושלם |
| Four workouts. Well earned rest. | ארבעה אימונים. מגיעה מנוחה. |
| on Sunday | ביום ראשון |

**10b-workout-long-name-wide-numbers.png**

| English | Hebrew |
|---|---|
| 6 of 6 | 6 מתוך 6 |
| Do 20 in every set, then add weight. | כשיהיו 20 בכל הסטים, מוסיפים משקל. |
| last time 102.5 kg × 18 | בפעם הקודמת 102.5 ק״ג × 18 |

**10c-workout-no-weight.png**

| English | Hebrew |
|---|---|
| Do 15 in every set, then add weight. | כשיהיו 15 בכל הסטים, מוסיפים משקל. |
| last time 12 reps | בפעם הקודמת 12 חזרות |
| No weight | בלי משקל |

**11b-workout-390x844.png**

| English | Hebrew |
|---|---|
| You moved up and it was hard. Stay here. | עלית במשקל והיה קשה. נשארים. |
| Too heavy? 14 kg | כבד מדי? 14 ק״ג |

**17b-workout-list-with-walk.png**

| English | Hebrew |
|---|---|
| 20 minutes | 20 דקות |

**19b-workout-typing-change-set.png**

| English | Hebrew |
|---|---|
| Set 1, it was 45 kg × 11 | סט 1, היה 45 ק״ג × 11 |

**26b-finished-unanswered.png**

| English | Hebrew |
|---|---|
| 3 sets without an answer | 3 סטים בלי תשובה |

**26c-finished-answer-now.png**

| English | Hebrew |
|---|---|
| It decides when the weight goes up. | לפי זה נקבע מתי מוסיפים משקל. |
| Set 2: 16 kg × 12 | סט 2: 16 ק״ג × 12 |
| Set 1: 12 kg × 13 | סט 1: 12 ק״ג × 13 |
| Set 2: 10 kg × 13 | סט 2: 10 ק״ג × 13 |

**27b-workout-increase-taken.png**

| English | Hebrew |
|---|---|
| Back to 16 kg × 15 | חזרה ל-16 ק״ג × 15 |

**28-workout-set-menu.png**

| English | Hebrew |
|---|---|
| Set 2: 45 kg × 11, 2 more possible | סט 2: 45 ק״ג × 11, היו עוד 2 חזרות |
| Log set 3 | סט 3 בוצע |
| Set 3 is | סט 3 הוא |

**29-workout-add-set.png**

| English | Hebrew |
|---|---|
| Warm-up first | קודם חימום |
| Comes before set 1 | לפני סט 1 |

**32b-exercise-not-done-yet.png**

| English | Hebrew |
|---|---|
| Lower to the sides of your chest, then push up. | מורידים לצדי החזה ודוחפים למעלה. |
| Not done yet. Start light. | עוד לא בוצע. מתחילים קל. |
| After the first time you see your results here. | אחרי הפעם הראשונה התוצאות יופיעו כאן. |
| Add to a workout | הוספה לאימון |

**33b-results-assistance.png**

| English | Hebrew |
|---|---|
| kg of help | ק״ג עזרה |
| Less help is better. The line goes down as you get stronger. | פחות עזרה זה טוב יותר. הקו יורד כשהכוח עולה. |
| Least help | הכי מעט עזרה |
| Most reps with 27.5 kg | הכי הרבה חזרות עם 27.5 ק״ג |

**37b-past-workout-editing.png**

| English | Hebrew |
|---|---|
| Date | תאריך |
| Time | שעה |
| to | עד |
| Add set | הוספת סט |

**39b-all-weigh-ins.png**

| English | Hebrew |
|---|---|
| All weigh-ins | כל השקילות |
| February | פברואר |
| Fri, Feb 27 | יום ו׳, 27 בפברואר |
| Tue, Feb 24 | יום ג׳, 24 בפברואר |
| 9:30, not exact | 9:30, לא מדויק |
| Fri, Feb 20 | יום ו׳, 20 בפברואר |

**51b-plan-workout-colour.png**

| English | Hebrew |
|---|---|
| Colour of Upper B | הצבע של Upper B |
| Red | אדום |
| Blue | כחול |
| Yellow | צהוב |
| Green | ירוק |
| Purple | סגול |
| Orange | כתום |
| Teal | טורקיז |
| Pink | ורוד |
| Slate | אפור |
| Brown | חום |
| Another colour | צבע אחר |

**91d-largest-text-menu.png**

| English | Hebrew |
|---|---|
| Why this weight | למה המשקל הזה |

### 11.1 How to do it

One line per movement. Shown under the name of the exercise.

| Movement | English | Hebrew |
|---|---|---|
| Chest Press Machine | Push until your arms are almost straight, then slowly back. | דוחפים עד שהידיים כמעט ישרות, וחוזרים לאט. |
| Incline Chest Press Machine | Back on the pad, push up and forward, then slowly down. | הגב צמוד, דוחפים למעלה וקדימה, ויורדים לאט. |
| Wide Grip Lat Pulldown | Pull the bar to your upper chest, elbows down. | מושכים את המוט לחזה העליון, מרפקים למטה. |
| Neutral Grip Lat Pulldown | Palms facing each other, pull to your upper chest. | כפות הידיים זו מול זו, מושכים לחזה העליון. |
| Seated Cable Row | Sit tall, pull to your belly, shoulders back. | יושבים זקוף, מושכים לבטן, כתפיים לאחור. |
| One-Arm DB Row | One hand on the bench, pull the weight to your hip. | יד אחת על הספסל, מושכים את המשקולת לכיוון הירך. |
| Chest-Supported DB Row | Chest on the pad, pull both elbows back. | החזה על הכרית, מושכים את שני המרפקים לאחור. |
| DB Bench Press | Lower to the sides of your chest, then push up. | מורידים לצדי החזה ודוחפים למעלה. |
| Incline DB Press | On a raised bench, push up above your upper chest. | על ספסל מוגבה, דוחפים מעל החזה העליון. |
| Shoulder Press Machine | Push up without locking your elbows. | דוחפים למעלה בלי לנעול את המרפקים. |
| Seated DB Shoulder Press | From ear height straight up, back on the pad. | מגובה האוזניים ישר למעלה, הגב צמוד. |
| Assisted Pull-up | Pull until your chin is over the hands, slowly down. | עולים עד שהסנטר מעל הידיים, ויורדים לאט. |
| Triceps Pushdown (bar) | Elbows at your sides, push down until straight. | מרפקים צמודים לגוף, דוחפים למטה עד ליישור. |
| Overhead DB Extension | Elbows up, lower behind your head, then straighten. | מרפקים למעלה, מורידים מאחורי הראש ומיישרים. |
| Triceps Rope Pushdown | Push down and open the rope at the end. | דוחפים למטה ופותחים את החבל בסוף. |
| DB Biceps Curl | Elbows still, curl up, slowly down. | מרפקים במקום, מכופפים למעלה ויורדים לאט. |
| Hammer Curl | Thumbs up all the way, elbows still. | אגודלים למעלה כל הדרך, מרפקים במקום. |
| Cable Curl | Stand still, curl the bar to your chest. | עומדים יציב ומכופפים את המוט לכיוון החזה. |
| Seated Curl | Sit tall, let your arms hang, then curl. | יושבים זקוף, הידיים תלויות, ומכופפים. |
| Standing Lateral Raises | Lift to the sides up to shoulder height. | מרימים לצדדים עד גובה הכתפיים. |
| Seated Lateral Raises | Seated, lift to the sides up to shoulder height. | בישיבה, מרימים לצדדים עד גובה הכתפיים. |
| Cable Lateral Raises | Lift one arm to the side, against the cable. | מרימים יד אחת לצד, נגד הכבל. |
| Total Abdominal | Curl your upper body forward, breathe out. | מקפלים את פלג הגוף העליון קדימה ונושפים. |
| Cable Crunch | On your knees, bring your ribs to your hips. | על הברכיים, מקרבים את הצלעות לאגן. |
| Reverse Crunch | On your back, lift your hips off the floor. | על הגב, מרימים את האגן מהרצפה. |
| Barbell Back Squat | Sit down between your legs, back straight, stand up. | יורדים כמו לישיבה, גב ישר, ועולים. |
| 45° Incline Leg Press | Lower until your knees bend well, push without locking. | יורדים עד כיפוף טוב בברכיים, דוחפים בלי לנעול. |
| Leg Press | Feet hip-wide, push without locking your knees. | רגליים ברוחב האגן, דוחפים בלי לנעול ברכיים. |
| Goblet Squat | Weight at your chest, sit down, stand up. | המשקולת צמודה לחזה, יורדים לישיבה ועולים. |
| Hack Squat | Back on the pad, go down slowly, push up. | הגב צמוד, יורדים לאט ודוחפים למעלה. |
| Leg Extension | Straighten your knees, hold briefly, slowly down. | מיישרים ברכיים, עוצרים רגע, ויורדים לאט. |
| Single-Leg Extension | One leg at a time, straighten, slowly down. | רגל אחת בכל פעם, מיישרים ויורדים לאט. |
| Seated Leg Curl | Pull your heels under the seat, slowly back. | מושכים את העקבים מתחת למושב וחוזרים לאט. |
| Lying Leg Curl | Hips on the bench, bring your heels up. | האגן על הספסל, מביאים את העקבים למעלה. |
| Standing Calf Raises | All the way up on your toes, slowly down. | עולים עד הסוף על קצות הרגליים ויורדים לאט. |
| Seated Calf Raises | Seated, lift your heels high, slowly down. | בישיבה, מרימים עקבים גבוה ויורדים לאט. |
| Calf Raises on the leg press | Knees almost straight, push with your toes. | ברכיים כמעט ישרות, דוחפים עם קצות הרגליים. |

**Changed by the first quality pass** (Today, Plan, Library, Progress, History, Body weight, Backup, Settings)

New and changed strings, as they stand in the string catalog; `%@` and `%lld` are filled in by the app.

| English | Hebrew |
|---|---|
| %@ this week. | %@ השבוע. |
| %@, estimated | %@, משוער |
| %@, heaviest in this time | %@, הכי כבד בתקופה הזו |
| %@, least help | %@, הכי מעט עזרה |
| %@, most in one workout | %@, הכי הרבה באימון אחד |
| %@, your best | %@, השיא שלך |
| %@. Your goal needs %@. | %1$@. ליעד צריך %2$@. |
| %lld already here | כבר כאן: %lld |
| %lld are already here | כבר כאן: %lld |
| %lld changed | עודכן: %lld |
| %lld new | חדש: %lld |
| %lld removed | יימחק: %lld |
| %lld reps fewer than last time | %lld חזרות פחות מהפעם הקודמת |
| %lld reps more than last time | %lld חזרות יותר מהפעם הקודמת |
| 1 done once | תרגיל אחד בוצע פעם אחת |
| 1 new | חדש: 1 |
| 7-day average | ממוצע של 7 ימים |
| 7-day average. | ממוצע של 7 ימים. |
| 7-day average. %@. | ממוצע של 7 ימים. %@. |
| 7-day average: %@ | ממוצע של 7 ימים: %@ |
| A copy keeps it safe if the phone is lost. | גיבוי שומר על הנתונים אם הטלפון הולך לאיבוד. |
| Add %lld | הוספת %lld |
| All of it | המשקל כולו |
| Assistance | עזרה |
| Calculated from your sets, not lifted. | מחושב מהסטים, לא הורם בפועל. |
| Choose | בחירה |
| Choose a copy | בחירת גיבוי |
| Delete | מחיקה |
| Do it today | לעשות היום |
| Done %@ | בוצע %@ |
| Done on the floor | תרגיל על הרצפה |
| Down %@ | ירידה של %@ |
| Down %@ a week | ירידה של %@ בשבוע |
| Down %@ since %@ | ירידה של %1$@ מאז %2$@ |
| Enter a full web link, such as https://example.com. | צריך קישור מלא, למשל https://example.com. |
| Enter a measurement above zero. | המדידה צריכה להיות גדולה מאפס. |
| Enter a weight above zero, or leave the field empty. | המשקל צריך להיות גדול מאפס, או שדה ריק. |
| Enter a weight above zero. | המשקל צריך להיות גדול מאפס. |
| Enter a weight step above zero. | תוספת המשקל צריכה להיות גדולה מאפס. |
| Everything in this copy is already here. | כל מה שבגיבוי כבר נמצא כאן. |
| Everything is on this iPhone only. A copy holds your workouts, plans, own exercises and weight. | הכול נמצא רק ב-iPhone הזה. הגיבוי כולל את האימונים, התוכניות, התרגילים שלך והמשקל. |
| Fewest reps | מינימום חזרות |
| File format | מבנה הקובץ |
| Finish a workout and your exercises appear here with charts and records. | אחרי האימון הראשון יופיעו כאן התרגילים, עם גרפים ושיאים. |
| Finish the open workout before you start another one. | קודם מסיימים את האימון הפתוח, ואז מתחילים אחר. |
| For a computer | למחשב |
| From | מינימום |
| Go up by | תוספת משקל |
| How to do it | איך עושים |
| Instead of %@ | במקום %@ |
| Least assistance | הכי מעט עזרה |
| Legs | רגליים |
| Less weight, no pause | פחות משקל, בלי מנוחה |
| More about this set | עוד על הסט |
| More settings | הגדרות נוספות |
| Most reps | מקסימום חזרות |
| Move %@ down | הזזת %@ למטה |
| Move %@ up | הזזת %@ למעלה |
| No copy yet | עוד אין גיבוי |
| No exercises yet | עוד אין תרגילים |
| No further rep was possible | לא הייתה אפשרות לעוד חזרה |
| Not exact (clothes, other scale) | לא מדויק (עם בגדים או במאזניים אחרים) |
| Nothing to compare yet in the last 8 weeks. | אין עדיין מה להשוות ב-8 השבועות האחרונים. |
| Off | כבויות |
| On | פועלות |
| On easy days another exercise is offered instead. | בימים קלים יוצע תרגיל אחר במקומו. |
| One rep | חזרה אחת |
| One rep fewer than last time | חזרה אחת פחות מהפעם הקודמת |
| One rep more than last time | חזרה אחת יותר מהפעם הקודמת |
| Only the plates you load, without the machine or the bar. | רק הפלטות שמעמיסים, בלי משקל המכשיר או המוט. |
| Opens this workout for changes | פתיחת האימון לתיקון |
| Pause | השהיה |
| Play | הפעלה |
| Restore this copy? | לשחזר מהגיבוי הזה? |
| Save %@ | שמירת %@ |
| Save a copy of the data | שמירת גיבוי של הנתונים |
| Save a copy of your log | כדאי לשמור גיבוי של היומן |
| Save a copy to Files | שמירת גיבוי ב״קבצים״ |
| Save without these sets | שמירה בלי הסטים האלה |
| See where it is going. | כמה שקילות, ורואים את הכיוון. |
| Send the copy | שליחת הגיבוי |
| Started at | נקודת התחלה |
| Swipe up or down to turn the figure. | החלקה למעלה או למטה מסובבת את הדמות. |
| The example: four workouts a week, two for the upper body, two for the legs. Change anything, any time. | הדוגמה: ארבעה אימונים בשבוע, שניים לפלג הגוף העליון ושניים לרגליים. אפשר לשנות הכול, מתי שרוצים. |
| The whole weight you move, as the machine or the bar shows it. | כל המשקל שמזיזים, כפי שהוא מופיע על המכשיר או על המוט. |
| This copy is damaged and can't be used. | הגיבוי פגום ואי אפשר להשתמש בו. |
| This copy is from a newer NextSet. Update the app first. | הגיבוי מגרסה חדשה יותר. קודם צריך לעדכן את האפליקציה. |
| This is not a NextSet copy. | זה לא גיבוי של NextSet. |
| Time for a new copy | הגיע הזמן לגיבוי חדש |
| To | מקסימום |
| Unlock your iPhone | צריך לפתוח את ה-iPhone |
| Up %@ | עלייה של %@ |
| Up %@ a week | עלייה של %@ בשבוע |
| Up %@ since %@ | עלייה של %1$@ מאז %2$@ |
| Week starts on | תחילת השבוע |
| Weight %@ | משקל גוף %@ |
| Weight %@, %@ | משקל גוף %1$@, %2$@ |
| Weight means | איך רושמים משקל |
| Weights in | יחידת משקל |
| When you do %@ in every set with %@ to spare, the app adds %@ and starts again from %@. | כשמגיעים ל-%1$@ בכל הסטים ונשאר כוח לעוד %2$@, האפליקציה מוסיפה %3$@ וחוזרים ל-%4$@. |
| When you do %@ in every set with %@ to spare, the app adds %@. | כשמגיעים ל-%1$@ בכל הסטים ונשאר כוח לעוד %2$@, האפליקציה מוסיפה %3$@. |
| When you do %@ in every set with %@ to spare, the app takes away %@ of help and starts again from %@. | כשמגיעים ל-%1$@ בכל הסטים ונשאר כוח לעוד %2$@, האפליקציה מורידה %3$@ של עזרה וחוזרים ל-%4$@. |
| When you do %@ in every set with %@ to spare, the app takes away %@ of help. | כשמגיעים ל-%1$@ בכל הסטים ונשאר כוח לעוד %2$@, האפליקציה מורידה %3$@ של עזרה. |
| Whole body | כל הגוף |
| Workouts you finish appear here. | אימונים שהסתיימו יופיעו כאן. |
| Your last copy is %lld days old | הגיבוי האחרון מלפני %lld ימים |
| Your last copy is %lld weeks old | הגיבוי האחרון מלפני %lld שבועות |
| Your last copy is 2 weeks old | הגיבוי האחרון מלפני שבועיים |
| Your last copy is from today | הגיבוי האחרון מהיום |
| Your last copy is from yesterday | הגיבוי האחרון מאתמול |
| Your sets in the last 7 days | הסטים שלך ב-7 הימים האחרונים |
| assistance | עזרה |
| could do %lld more | נשאר כוח לעוד %lld |
| could do %lld or %lld more | נשאר כוח לעוד %1$lld או %2$lld |
| could do 1 more | נשאר כוח לעוד אחת |
| could do 4+ more | נשאר כוח לעוד ⁦4+⁩ |
| could do no more | לא נשאר כוח לעוד |
| on track | בקצב הנכון |

## 12. What changes in the engine and in earlier decisions

| New rule | Replaces |
|---|---|
| Weight changed before logging goes to the open normal sets of the exercise | per-set editing only |
| 0.8 s lock after a logged set | second tap un-ticks (D-334); now Undo or the chip |
| The question stays until answered, skipped, or the next set is logged, and is saved with the open workout | D-338 goes away with other actions |
| Half steps only in "change a set" | "½" chip in the bar |
| Undo step by step, up to 10, saved with the open workout; the state of question and rest belongs to each step | — |
| Lock starts again when the next exercise has slid in | — |
| Sets without an answer are marked and offered on the finish screen | only the reason next time |
| Body-weight exercises log at once and save 0 as known | editor opens for a blank (D-335) |
| Warm-ups can be put before the first set; their weight stays their own | added at the end |
| `CardioType` gets `run` | walk, treadmill, bike, elliptical, stairs, rower, swim, other. The backup format must accept the new value; an older app reads it as "other" |
| The next exercise comes by itself | — |
| Three tabs; History and Body are in Progress, More becomes Settings | tab list in the old section 3 |
| "Take it easy" ends with the workout or at midnight | D-353 stays on |
| Finish: the check comes first, the summary after | one sheet for both (D-341) |
| The date is the first line and the workout the headline; no navigation title on Today | D-350 |
| A missed day says "Not done yet" | "Open" (D-351) |
| A weigh-in starts from the last value | empty field (D-414) |
| Headline of Progress, "more than last time", minutes estimate | — |

The progression rules themselves do not change.

## 13. Where every old function went

| Old place | Function | New place |
|---|---|---|
| First start | welcome, example or own plan, units | [01], one page |
| | restore on a new iPhone (was only in More) | [01] I have a backup |
| Today | date, week, state of each workout | [02], week row |
| | list with last results and suggestions | sentence with "›" → [09] |
| | preview and start of another workout | tap a plate in the week |
| | not feeling well | "…" beside Start: Take it easy today |
| | resume | Continue [04] |
| | log cardio, cardio today | rest day button, "…", row above the week |
| | log today's weight | rest day button, "…", Progress |
| | rest day, next workout, done today | [03] [07] |
| | no plan, none active, no workouts, no exercises, missing exercises | [05], 6.1 |
| Workout | log a set in one tap | PlateButton |
| | un-tick a set | Undo; chip → Not done |
| | weight, reps by step or typing | steppers, tap the number |
| | reps left, half steps | question; "change a set" |
| | set types | menu of the chip [28]; "change a set" |
| | warm-up from last time | first chip "W"; plus → Warm-up first [29] |
| | add, delete set | plus chip; menu of the chip; "change a set" |
| | reason, apply suggestion, go back a weight, more than 2 increases | reason and offer (5.6) |
| | based on another workout | reason (5.6) |
| | last result | trailing text of the SetLine |
| | swap, search, floor notice | Swap [20] |
| | add, remove, reorder exercises | ☰ list [17] |
| | exercise and workout notes, seat or pin | "…" → [22]; seat is always visible |
| | exercise history, video, details | "…" → How to do it |
| | cardio in a workout | "…" → [23]; shown in the list after the exercises |
| | elapsed time | ☰ list and [04] |
| | not feeling well during a workout | "…" |
| | next set bar | not needed: the next set is on the screen |
| | finish, sets not done, nothing to save, discard | End workout [25], 5.7 |
| | duration, sets, total lifted, records | [26]; total also in [37] and [33] |
| | minimise, mini bar | chevron, bar on Plan and Progress [75] |
| | supersets, plate calculator (engine only, no screen today) | not in this version; a later screen follows this contract |
| Rest timer | time, +30, skip, close, end | dock (5.5) |
| | Live Activity, notification, chime, alarm | 6.6, Settings |
| History | list, calendar, months, day | Progress → [35] [36] |
| | details, records, notes, cardio | [37] |
| | edit, repeat, delete | "…" [38], editing [37b] |
| | cardio without a workout: edit, delete | row in the list |
| Progress | exercises, search, muscle filter, recent records | [34]; filter as chips under the search; records in the rows |
| | chart, 3 values, period, best in range, change | [32] [33] |
| | records, reps at each weight | [33], assistance [33b] |
| | every set of every session | [33] → workout |
| | assistance explained | 6.3 |
| Body | average, rates, judgement, chart, period, tap a day | [39] |
| | log, approximate, date, edit, delete | [40], all of them [39b] |
| | waist, due this week | [41] [42]; on Progress the plus menu says "Measure waist · due" / "מדידת מותניים · הגיע הזמן" after 7 days |
| | goal range, date, start | [43] |
| Plan | create, rename, copy, delete, activate | [57] [59] |
| | workouts: add, rename, day, colour, order, sort, copy, delete | [50] [51] [51b] [51c] |
| | exercises: add, order, remove, replace | [51] [52] |
| | sets, reps, rest, step, back to default | [52] |
| | add the example later | [59] New plan → "Empty" / ריקה or "Copy of the example" / עותק של הדוגמה |
| Library | search, muscle, equipment, archived | [53] |
| | edit all fields, how weight counts, seat, form notes, video, floor | [54] |
| | new exercise, picture | [55] [56] |
| | archive, restore, delete, in your plan | [54] |
| More | settings, language, appearance, permissions | [60] [61] |
| | backup, share, CSV, restore, file format | [62] [63] [64]; "What is in the file" |
| | importing the web log (not built) | one line in "What is in the file" |
| | about, version, privacy | [65] |
| Everywhere | Undo, errors, data does not open | 6.5 |

## 14. Checklist for a pull request

1. Screenshots in English light, Hebrew dark and `accessibility5` beside the picture of this folder.
2. One main button. No text cut off. No word alone on a line.
3. Every target 44 or larger; colours only from the tokens; contrast test passes.
4. VoiceOver walk through once; Reduce Motion on once.
5. A double tap on the main button logs one set, also on the last set of an exercise (taps 0.85 s apart). Undo takes back the answer first, then the set, with the same numbers and the earlier question.
6. The workout screen at 375 × 667 and 390 × 844 with an offer and a question of another exercise; with "102.5" and 100 reps; with a long name in Hebrew.
7. No "RIR", "1RM", "volume" on a screen. No excluded exercise suggested.
