# NextSet UI design (binding for feature work)

Audience: one lifter, in the gym, one hand, between sets, sweaty thumb, often in Hebrew (RTL), often dark mode.
The measure of success: **logging a set that matches the last one takes one tap.**

## 1. Principles

1. **Numbers first.** On the logging screen weight and reps are the largest text. Numbers use rounded design with
   monospaced digits (`.fontDesign(.rounded)`, `.monospacedDigit()`).
2. **Thumb zone.** Primary actions (done, start, finish, timer controls, steppers) live in the lower two thirds.
   Destructive or rare actions live in menus at the top.
3. **No Save buttons while logging.** Every change persists immediately. Deletes show an Undo toast.
4. **Blank means unknown.** A missing value renders as "–", never 0.
5. **State is never colour-only.** Done = filled checkmark + label; open = empty circle; in progress = play icon.
   Plate colours identify workouts and always come with the workout name.
6. **System look.** Standard iOS 26 components (TabView, NavigationStack, sheets with detents, toolbars) so Liquid
   Glass, Dynamic Type, RTL and VoiceOver work by default. No custom glass, no custom tab bar.
7. **Calm.** One accent at a time (the workout's plate colour). No gradients, no decorative imagery.

## 2. Design tokens (`DesignSystem/`)

- Colours: system semantic backgrounds (`systemGroupedBackground`, `secondarySystemGroupedBackground`), labels
  (`primary`, `secondary`). `PlateColor(hex:)` gives `fill` and an accessible `onFill` (black on yellow #F4B400,
  white on red/blue/green). Semantic: `Theme.positive` (green), `Theme.warning` (orange), `Theme.negative` (red),
  each always paired with an SF Symbol.
- Muscle red (`VisualColors`) means "this muscle works" and fills only areas inside a drawn body; it is never a dot, bar,
  header or button (except the colour key inside `MusclesStrip`), and a figure never stands on a plate colour (docs/decisions/visuals-base.md). Weekly sets are teal.
- App accent: a neutral ink (label colour) for controls; the active workout tints its own screens with its plate colour.
- Spacing scale 4/8/12/16/24/32. Card radius 16 (continuous). Minimum hit target 44×44 (primary set controls 52).
- Type: Dynamic Type text styles only. `numberXL` = `.system(.largeTitle, design: .rounded, weight: .bold)` for
  weight/reps in the set editor; `numberL` = `.title2` rounded semibold for set rows; body for everything else.
- Components: `PrimaryButton` (full-width, 52 pt, prominent), `SecondaryButton`, `Card`, `StatTile` (value + caption),
  `Chip` (selectable, 44 pt high), `PlateBadge` (colour dot/bar + name), `SetTypeBadge`, `WeightText` (value + unit,
  LTR-isolated), `EmptyState` (icon, title, text, action), `UndoToast`, `SectionHeader`, `ReasonLine` (icon + one line).
- Haptics: light impact on set done, success on finish, warning on destructive confirm. Respect system settings.
- Motion: short spring on set done and timer start; with Reduce Motion use opacity only.

## 3. Navigation

Tabs (in this order; in RTL the first tab is on the right automatically):
**Today** (figure.strengthtraining.traditional) · **History** (calendar) · **Progress** (chart.line.uptrend.xyaxis) ·
**Body** (scalemass) · **More** (ellipsis.circle).

An open workout is presented as a full-screen cover over the tabs. It can be minimised; then a mini bar sits
above the tab bar on every tab (`tabViewBottomAccessory`): plate colour, workout name, elapsed time, sets done,
and the rest countdown when a timer runs. Tapping it returns to the workout. At launch, if an open workout
exists it is restored and presented immediately (crash recovery).

## 4. Screens

### 4.1 Today
- Large title: weekday + date. Trailing toolbar: nothing destructive.
- **Week strip:** one tile per plan day in week order: plate colour bar, name, short weekday, state icon + text
  (Done / Open / In progress). Tap → workout preview. Horizontally scrollable when more than four.
- **Due card** (when a workout is due today, or one is open): plate-colour header with the name; a row per exercise:
  name · last result ("40 × 12, 12, 11 · RIR 2") · suggestion ("42.5 kg × 10" with arrow.up for an increase,
  equal for hold) and the one-line reason in secondary text. Missing history → "No history yet · start light".
  Bottom-pinned `PrimaryButton`: **Start workout** / **Resume workout**.
- **Rest day:** "Rest day" + "Next: Lower A · Monday" card, a secondary "Start another workout" list, "Log cardio".
- "Not feeling well" toggle row above the start button (explains: no increases, floor exercises get alternatives).
- Quick body-weight row: "Log today's weight" when none today (opens the Body log sheet).
- Empty plan → EmptyState with "Create a plan".

### 4.2 Workout logging (the core screen)
Layout top → bottom:
1. Toolbar: minimise (chevron.down), title = workout name with plate dot, elapsed time under it, trailing **Finish**,
   and a menu (workout notes, not feeling well, add exercise, add cardio, reorder exercises, discard workout).
2. Scrollable list of **exercise cards**, in order:
   - Header: exercise name (English, 2 lines max), load-type caption ("per hand", "plates only", "assistance"),
     progress "2/3", and a ⋯ menu (Swap, Notes, Machine/seat, History, Move up/down, Remove).
   - `ReasonLine` suggestion: "↑ 42.5 kg × 10 · all sets hit 12 with RIR 2+" with **Apply** when the prefill
     does not already match; rule 6 shows a second chip for the previous weight; rule 7 shows a notice.
   - Machine/seat note inline when set ("Seat 4").
   - **Set rows** (min height 56): set badge (1, 2, 3 or W/D/F; tap cycles/chooses type) · **weight** (numberL) ·
     "×" · **reps** (numberL) · RIR chip ("RIR 2", "2–3", or "RIR –") · **done button** (52 pt circle: empty →
     filled checkmark). The row for a done set is dimmed slightly AND shows the filled checkmark.
     Tapping the done button on a prefilled set logs it: **one tap**. If weight or reps is blank the tap opens the
     set editor instead.
   - Tapping weight/reps/RIR opens the **Set editor**.
   - "+ Add set" row; swipe a row (or context menu) to delete → Undo toast.
3. **Bottom bar** (pinned, safe-area inset): when a rest timer runs: time remaining (large, monospaced), exercise
   name, **+30 s**, **Skip**. Directly above it, after a set was just marked done without RIR: "Reps in reserve?"
   chip row (0 · 1 · 2 · 3 · 4+ and a "½" toggle for half steps) → one more optional tap.
   When no timer runs the bar shows the next undone set ("Next: Lat Pulldown · set 2 · 45 kg × 12") with a done button.

**Set editor** (sheet, medium detent, everything reachable by thumb):
- Weight: big value, − step / + step buttons (the exercise's step), tap value to type on a decimal pad.
- Reps: big value, −1 / +1, tap to type.
- RIR: chips 0, 0.5 … 4+ shown as "0, 0–1, 1, 1–2, 2, 2–3, 3, 3–4, 4+" plus "–" (not recorded).
- Set type: segmented Warm-up / Working / Drop / Failure.
- Big **Done** button (marks done and closes) and "Save without marking done" by simply dismissing.
- For lb display the editor converts for display only; storage stays kg.

**Sheets:** Swap (same muscle group first, each with last result; search; "not feeling well" hides floor
exercises), Add exercise (library picker; does not change the plan), Reorder (drag list), Notes (workout /
exercise), Machine/seat (remembered for next time), Cardio (type, minutes, speed, incline), Exercise history
(last sessions' sets).

**Finish:** sheet with duration, sets done, volume, new records (trophy rows), and when applicable a warning row
(exclamationmark.triangle + text): "3 sets are not marked done and will not be saved." Buttons: **Finish workout**
(primary), **Keep logging**. After finishing: brief success state, then back to Today.

**Discard** asks for confirmation and is undoable from the toast.

### 4.3 History
- Segmented control: **List | Calendar**.
- List: grouped by month; row = plate bar, name, date, duration, sets, volume, trophy badge when it had records.
- Calendar: month grid, days with workouts show a plate-coloured dot plus the workout's first letter; tap a day →
  that day's workouts under the grid. Week starts on the configured first weekday.
- Workout detail: header stats; exercises with all sets (type, weight × reps, RIR); notes; cardio.
  Toolbar menu: **Edit** (the logging UI in edit mode, saves immediately), **Repeat**, **Delete** (Undo toast).

### 4.4 Progress
- List of exercises that have history (search, muscle-group filter), each with last top set and a small trend arrow.
- Exercise detail: metric picker (Top weight · Est. 1RM · Volume), Swift Charts line/point chart with range picker
  (3 m / 6 m / 1 y / All), **Records** card (heaviest weight, best e1RM, best reps at each weight), full set history
  grouped by session. Assistance exercises explain "less assistance is better".

### 4.5 Body
- Top: current 7-day average (numberXL) with weekly rate, needed rate and a plain-language judgement line with icon.
- Chart: weigh-ins as points (approximate ones hollow), 7-day average line, goal range band, goal date rule.
- `PrimaryButton` **Log weight** (value, date, "approximate" toggle). Entries list with edit/delete (Undo).
- Waist: latest value and change, "Due this week" hint when none in the last 7 days, log sheet.
- Goal editor: start weight, target range, target date (and R2 daily targets).

### 4.6 More
Plan · Exercise library · Settings (units kg/lb, first weekday, timer sound, haptics, language → opens the system
per-app language setting, appearance follows system) · Backup (export JSON, export CSV, restore with a summary to
confirm) · About (version, privacy statement: no analytics, no server).

**Plan editor:** workouts list (add, delete with undo, reorder) → workout: name, weekday (or "Any day"), plate colour,
exercises (add from library, reorder, remove) → item: sets stepper, rep range, rest, weight step (overrides with
"Use exercise default"). Everything saves immediately.
**Library:** search, filters (muscle group, equipment), exercise editor (name, muscle group, equipment, load type,
rep range, step, rest, floor exercise), custom exercises, archive (never delete when history exists).

### 4.7 Onboarding (first launch)
Three short steps: (1) welcome + what the app does, (2) "Start with the example Upper/Lower plan" or "Build my own
plan", (3) units (kg/lb) → done. Nothing else is asked up front. Permissions are requested only when first needed.

## 5. Localization and RTL
- English and Hebrew for every string. Exercise names are user data and stay as entered (English seed names).
- Numbers with units ("42.5 kg × 12") are always rendered left-to-right as a unit, even inside Hebrew text.
- Hebrew copy is short and natural gym Hebrew: סט, חזרות, משקל, מנוחה, סיום אימון, התחל אימון. RIR stays "RIR".
- Dates and weekdays come from the system formatters for the current locale.

## 6. Accessibility
- VoiceOver: each set row is one element with actions (Mark done, Edit, Delete); label like
  "Set 2, 45 kilograms, 12 reps, RIR 2, not done". The timer announces when it ends.
- Dynamic Type up to AX5: set rows switch to a two-line layout (`ViewThatFits`); nothing truncates the numbers.
- Sufficient contrast in light and dark; yellow plate uses dark text.
