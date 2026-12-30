# Decisions: backup (LiftCore Backup module, CSV export, docs/IMPORT_FORMAT.md)

### Own JSON writer instead of JSONEncoder
**Question:** The export must be byte-identical for the same records, on Linux (tests) and on Apple
platforms (the app). Can `JSONEncoder` with `.sortedKeys` and `.prettyPrinted` give that?
**Choice:** No. The file is written by a small encoder of our own (`BackupJSON.swift`) with fixed rules: keys
sorted by UTF-8 bytes, two spaces, `"key": value`, `[]` and `{}` for empty, one line feed at the end, only
`"`, `\` and control characters escaped (Hebrew and `/` are written as they are), whole numbers in decimal,
other numbers in the shortest text that reads back to the same double (`40.0`, `42.5`). A number that is
not finite cannot be written (`BackupError.unencodable`). Reading uses `JSONDecoder`.
**Why:** Foundation's output differs between platforms and versions (white space around `:`, escaping of
`/`, number text). A golden-file test (`smallDocumentIsWrittenExactlyLikeThis`) pins the bytes.

### Dates keep more than milliseconds
**Question:** The task asks for a round trip that is lossless to the millisecond. `updatedAt` decides
merges, and `Date()` has sub-millisecond digits. Is a millisecond enough?
**Choice:** Dates are written in UTC with at least three fractional digits, and up to nine when that is
needed to read back exactly the same `Date`. Formatting and parsing use integer arithmetic only (no
`DateFormatter`, no `Calendar`). The reader also accepts offsets (`+03:00`), no fraction and no seconds; it
refuses text without a zone. Years 0000 to 9999; no leap seconds.
**Why:** With only milliseconds, an exported record would no longer equal the stored one, "restore the same
file twice" would report every record as changed (the stored `updatedAt` would be a fraction newer), and
export → restore → export would not be byte-identical. Known limit: within about 100 days of 2001-01-01 a
`Date` is finer than nine digits; there the round trip is exact to the nanosecond only.

### One type for "the file" and "the store"
**Question:** `MergePlan` compares a document with the records in the store, "passed in as arrays or
dictionaries". Which shape?
**Choice:** `BackupContents` (all record arrays plus the settings). A `BackupDocument` is a header plus
`contents`; the store side passes a `BackupContents` built from its database. The JSON stays flat.
**Why:** One shape, one normal form, and "restore into an empty store reproduces the document" becomes a
plain equality.

### Normal form: order, duplicates, cardio
**Question:** Arrays come out of a database in any order, CloudKit can produce the same UUID twice, and a
cardio entry can be written inside a workout or at the top level with a `workoutID`. What is written?
**Choice:** `canonicalized()`: one record per kind and UUID (newest `updatedAt`; equal: first read), and the
children follow the newer occurrence of their parent as in a merge: when a parent occurs twice and one
occurrence is strictly newer, its list of children stands and a child only the older occurrence lists is
dropped; with equal times the children of both are kept (changed after review: a set deleted in the newer
copy of a workout exercise came back from the older copy). Cardio inside a workout carries that workout's id, a top-level entry that names a workout of the same contents
moves into it, any other top-level entry has no `workoutID`; fixed sort order (names by UTF-8 bytes,
workouts by `startedAt`, and so on, ties by UUID). `BackupCoder.encode` always writes the normal form;
`decode` returns the file as written. Law: `decode(encode(d)) == d.canonicalized()`.
**Why:** Stable bytes need a fixed order that does not depend on a locale. Duplicates are merged instead of
refused because refusing a backup is worse than keeping the newer copy.

### Children with the same order value keep their array order
**Question:** How are sets (exercises, days, items) with equal `order` sorted in the normal form?
**Choice:** By `order`, then by their position in the array, then by UUID. When two children of one parent
have the same `order` / `sortOrder`, all children of that parent are then numbered 0, 1, 2, … in that order;
`updatedAt` is not touched. Lists without a tie are written as stored, gaps included. (Changed after review:
tied values were written as stored, so a file without `order` keys was restored with every child at 0 and
the sequence lived only in an array order that a database does not keep.)
**Why:** It is what `orderedSets` and `orderedExercises` already do, so the file shows the order the app
shows, and after one pass through the normal form the order is in the records. The app should still keep
`order` unique within a parent: the first export of tied children depends on the order the store returns
them in.

### Merge rule: every record on its own, children follow the newer parent
**Question:** The task says compare by UUID and `updatedAt`, nested children too, and "children removed in
a newer parent are deleted with the parent update (document the rule)". What exactly is the rule?
**Choice:** (documented on `MergePlan` and in docs/IMPORT_FORMAT.md section 6)
1. Every record at any depth is matched by kind and UUID; only `updatedAt` is compared. Strictly newer
   incoming wins (*updated*), equal is *unchanged*, newer local stays (*skipped*).
2. The parent a record belongs to is part of its version, so a moved record follows its newer version and
   a UUID never exists twice.
3. Incoming parent newer: local children the backup does not list are deleted, with everything below
   them (*removed*). Local parent newer: children only the backup has are not added (*skipped*). Parents
   with equal times: union, nothing deleted.
4. If the winning version's parent is not in the result, the other version is used when its parent is;
   otherwise the record is gone.
5. Top-level records are never deleted by a restore (there are no tombstones). A workout deleted after the
   backup comes back as *new*, visible in the summary before saving.
**Why:** Per-record comparison keeps an edit of one set on the phone from being lost when an older
workout is restored, and the other way round. Following the newer parent is the only way to tell "deleted
on purpose" from "not there yet" without tombstones.
**Requires from the app:** `updatedAt` must be set on a record when its own fields change, on a parent when
a child is added or removed, and on a child that is moved. LiftData's `touch()` has to do the parent part.

### One active plan and one open workout after a merge
**Question:** Two plans with different UUIDs can both be active after a merge (the plan made on a new
install and the backup's), and so can two open workouts. Who resolves that?
**Choice:** The merge does (added after review; details in `corefix.md` and on `MergePlan`). At most one plan
stays active: the one with the newest `updatedAt`; ties: the one active in the store, then the smaller UUID.
At most one workout stays open: the one open in the store, else the one started last; the others become done
with `endedAt` = the time of their last done set, or their start. The changed records are among the upserts
and are named in `MergePlan.deactivatedPlanIDs` / `closedWorkoutIDs`. `updatedAt` is not touched. A plan
whose only change is the switch counts as *updated* in the summary.
**Why:** Today, the widget and crash recovery each read "the" active plan and "the" open workout; a store
with two of either shows whichever the fetch returns first.

### Records are matched by UUID only
**Question:** Should two nutrition days with the same `dayKey`, or two goals, be merged?
**Choice:** No. Different UUIDs are different records.
**Why:** The task says UUID. Merging by natural key belongs to whoever creates the records (create-or-fetch
by `dayKey`); a restore that silently fused records would be hard to explain in the summary.

### Settings merge without time stamps
**Question:** Settings are a `[String: String]` snapshot without `updatedAt`. What does a restore do?
**Choice:** A value in the backup replaces a different value in the store (*updated*), a key only the backup
has is added (*new*), a key only the store has is left alone.
**Why:** Simplest rule that makes a restore on a new phone bring the settings back and stays idempotent.

### What the counts mean for parents
**Question:** If only one set of a workout changes, is the workout "updated" or "unchanged"?
**Choice:** A parent counts as *updated* when anything below it is added, updated, removed or moved, and as
*skipped because local is newer* when nothing changes but something below it was skipped. A local parent
that is not in the backup and loses a child to a move counts as *updated* too. `removed` is a fifth count
next to the four the task names. For every top-level kind `new + updated` equals the number of records in
`upserts`.
**Why:** The summary answers "how many workouts will this touch". "1 workout updated, 1 set updated" reads
correctly; "0 workouts, 1 set" does not.

### Upserts are whole top-level records
**Question:** What are "the concrete upsert lists"?
**Choice:** `MergePlan.upserts` is a `BackupContents` holding every top-level record that differs after the
merge, complete with all the children it has afterwards (the store's own children included). To apply it
the store makes each stored record equal to the one given: insert or update by UUID, insert or update the
listed children, delete the children not listed. `deletedStandaloneCardioIDs` names stand-alone cardio
that the backup moved into a workout. `updatedAt` is written as given, never "now".
`MergePlan.applying(to:)` does this on values and is the reference the store can be tested against.
**Why:** One simple contract for LiftData ("make it look like this") instead of separate insert, update,
delete and move lists per depth.

### CSV: fixed English header, caller may replace it
**Question:** The app is English and Hebrew. Which language are the column titles?
**Choice:** `SetsCSV.defaultHeader` is English; `text`/`data` take a `header:` argument (translated titles, or
`nil` for none).
**Why:** LiftCore has no localization. A fixed default keeps the export stable for scripts.

### CSV: what the cells hold
**Question:** Several details the task leaves open.
**Choice:**
- Dates are local wall-clock time, `2026-05-28T20:26:40`, without an offset, in the time zone of the
  `calendar` passed in, always in the Gregorian calendar.
- "Set" is the place of the set within its exercise counted from 1 (not the stored `order`).
- Weight is always kg (the column title says so). Numbers use a point, no grouping, no trailing `.0`.
- RIR is the stored number: `2.5`, not "2–3".
- A value that was not recorded is an empty cell, never `0`.
- Every stored set is exported, also one not marked done in an open workout (empty "Completed at").
- An exercise that is not in the library passed in has an empty name.
- Cardio is not part of this export.
**Why:** A spreadsheet reads `2026-05-28T20:26:40` as a date-time and `2.5` as a number; "2–3" would be
text (or a date in some locales).

### CSV: quoting, line ends, byte order mark
**Question:** RFC 4180 leaves some choices.
**Choice:** A field is quoted when it has a comma, a quote, CR or LF, or starts or ends with a space or tab.
Lines end with CRLF by default (`lineEnding: .lf` available). `data(...)` starts with the UTF-8 byte order
mark by default (`includeByteOrderMark: false` available); `text(...)` never has one.
**Why:** CRLF is what the RFC asks for; Excel needs the mark to read UTF-8, and with it Hebrew.

### CSV: no protection against spreadsheet formulas
**Question:** A note that starts with `=`, `+`, `-` or `@` is read as a formula by Excel. Prefix it with `'`?
**Choice:** No. Cells are written exactly as stored.
**Why:** The data is the user's own notes, exported for the user; changing it breaks "notes as they are"
and negative numbers. Known limitation, noted on `CSVWriter`.

### Reading a backup: what is refused
**Question:** How strict is `BackupCoder.decode`?
**Choice:** `schemaVersion` and `exportedAt` are required. A missing or `null` array is empty, missing
settings are empty, a missing `appVersion` is `""`. Unknown keys are ignored. A `schemaVersion` above 1 is
refused first, before any other key is read (`unsupportedSchemaVersion(found:supported:)`); below 1 is
`invalidSchemaVersion`; none at all is `missingSchemaVersion`; text that is not JSON is `invalidJSON`; a bad
value is `malformed(path:reason:)` with a path such as `workouts[3].exercises[0].sets[2].reps`. A UTF-8
byte order mark is skipped. One bad record refuses the whole file.
**Why:** Follows the contract engineer's rule ("a value of the wrong type still fails decoding"): importing
half a backup silently is worse than refusing it with the place of the damage.

### Web-log section of IMPORT_FORMAT.md
**Question:** The web log's data was never readable from the build session. How detailed can the
conversion guide be?
**Choice:** It states only what docs/SPEC.md says about the log (four collections, RIR halves, blank RIR,
approximate weights, notes, log still in use) and gives rules for the converter (stable UUIDs derived from
the log's own identities, `updatedAt` from the log and never the conversion time, blank stays blank). The
content of `days` and `meta` is left open on purpose.
**Why:** "Never invent data" applies to schemas too. A guessed mapping would be trusted later and be wrong.
