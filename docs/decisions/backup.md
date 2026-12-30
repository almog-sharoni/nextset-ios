### No "Erase all data" in this release
**Question:** The brief asks for a danger zone only if the store layer can erase safely.
**Choice:** Left out. To start over, the app is deleted and installed again, then a backup is restored.
**Why:** `BackupStore` has no erase, features must not use `RecordStore.deleteAll` (D-269), and a safe erase also has to handle iCloud propagation, the open workout, the rest timer, settings, undo and reseeding.

### Share uses the system share sheet, not `ShareLink`
**Question:** When is a backup "exported"?
**Choice:** When the Files exporter succeeds or the share sheet reports completion. `UIActivityViewController` is wrapped for that.
**Why:** `ShareLink` does not report completion, so the date would be set by a cancelled share.

### Only the JSON export counts as a backup
**Question:** Does a CSV export reset the reminder?
**Choice:** No. The date (stored per device in the settings defaults, not in the backup) is set by JSON exports only. It is old after more than 30 calendar days.
**Why:** A CSV file cannot be restored.

### The CSV keeps English column titles and kg
**Question:** Should the CSV follow the app language and unit?
**Choice:** No: LiftCore's default header, weights in kg. The screen says the weights are in kg.
**Why:** A stable file for spreadsheets and scripts.

### The restore plan is made again when the user confirms
**Question:** The store can change while the summary is on screen.
**Choice:** Confirm calls `BackupStore.restore`, and the result screen shows the counts of what was actually applied.
**Why:** Applying a stale plan could overwrite newer records.
