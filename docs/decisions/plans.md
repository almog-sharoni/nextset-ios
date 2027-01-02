### D-800 The identities of the six example plans
**Question:** How are five new plans told apart for good, so that backup and sync never double them?
**Choice:** Hard-coded numbers in the existing scheme: plans 02 (2 days, new), 03 (2, lifted), 04 (3, new), 05 (3, lifted), 06 (4, new) in `…-4002-…`; day `…-4003-…PP0d`, item `…-4004-…PPddpp`. (4, lifted) is plan 01, the "Upper/Lower" example, with its identifiers and content as they were.
**Why:** The same choice on two devices or in a backup is the same records. Items are numbered by position, so a shipped plan gets new exercises appended, never reordered.

### D-801 Names
**Question:** What are the new plans and their days called, and are the names translated?
**Choice:** Day names as proposed ("Full Body A", "Upper", "Lower", "Upper A" …). Plans: "Full Body", "Upper/Lower/Full Body" (3 days, lifted) and "Upper/Lower". In English, as data, like today's.
**Why:** The app never translates plan, day or exercise names.

### D-802 Weekdays and the start of the week
**Question:** Which weekdays, when the week does not start on Sunday?
**Choice:** The days keep their distance from the first day of the week: offsets 0,3 / 0,2,4 / 0,1,3,4. That gives Sunday and Monday starts as proposed, and a Saturday start the same rhythm.
**Why:** One rule, the same rest days for everybody.

### D-803 The caller that does not ask yet
**Question:** The welcome page has no questions. What does it get, also where the week starts on Monday?
**Choice:** Without an answer `OnboardingSetup` gives the 4-day plan on Sunday, Monday, Wednesday, Thursday, as before. With an answer the days follow the user's week, the 4-day plan too. Skipped questions will mean 3 days, new to it: `SeedData.ExampleChoice.whenSkipped`.
**Why:** Nothing changes for users until the introduction does (the skip answer is the lead's decision).

### D-804 What counts as untouched
**Question:** Which plan may a changed choice remove?
**Choice:** Only an example whose name, days, items and time stamps are exactly the seeded ones (on any week start), and only while there is no workout at all. Being switched off does not count as a change. "Build my own" removes it too.
**Why:** In doubt it is the user's own. An example nobody touched can be had again with one tap.

### D-805 Setting up a store that is not empty
**Question:** What does a choice do after a restored backup, or when run again later?
**Choice:** Nothing changes when the plan in use has workout days and is not an untouched example, or has workout days and anything was ever logged. Otherwise the chosen plan becomes the only one in use; a plan already there under its identifier is not added twice, and what the user changed in it stays.
**Why:** What the user brought matters more than a question asked again.

### D-806 A restore over another example
**Question:** A new phone picks one example, then restores a backup that trained on another, neither ever edited. Both carry the same time stamp: which stays in use?
**Choice:** At equal times the plan that has workouts wins, before "the one in use in the store". The picked example stays in the list, not in use.
**Why:** With one example this could not happen; with six the restored history would sit behind a plan picked a minute ago.
