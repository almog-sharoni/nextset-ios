# Install on your iPhone

> These steps were written without access to a Mac or an iPhone: the simulator build is proven by CI, the
> device steps are the standard Xcode procedure and have not been run for this project yet.

NextSet has no App Store build. You install it from this repository with Xcode, signed with your own Apple ID.
A **free** Apple ID is enough for everything in Release 1.

## What you need

- A Mac with **Xcode 26** (the app needs iOS 26). Only Xcode 26 was tested (CI builds with 26.6); a newer Xcode should work
  but may show new warnings or errors.
- An iPhone on **iOS 26** or newer, and its cable for the first install.
- An Apple ID. Free is fine; see "Free and paid accounts" below for the differences.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`. The Xcode project is generated from
  `project.yml` and is not stored in git.

## Steps

1. **Get the code.** In Terminal, in the folder where the project should live:

   ```
   git clone https://github.com/almog-sharoni/nextset-ios.git
   cd nextset-ios
   ```

   Later, `git pull` in this folder brings the newest version.

2. **Choose your identifiers.** In that folder create the file `Config/Local.xcconfig` (git ignores it, so your
   team id never ends up in the repository):

   ```
   BUNDLE_ID_PREFIX = com.yourname
   DEVELOPMENT_TEAM = AB12CD34EF
   ```

   - `BUNDLE_ID_PREFIX` must be yours alone: bundle ids are unique world-wide, so do not keep the placeholder
     `com.example`. Any reverse-DNS text works, for example `io.github.yourname`. Letters, digits, dots and
     hyphens only.
   - `DEVELOPMENT_TEAM` is your 10-character team id. If you do not know it, leave the line out for now and see
     step 5.

3. **Generate and open the project.**

   ```
   xcodegen generate
   open NextSet.xcodeproj
   ```

   Run `xcodegen generate` again whenever you pull new code or change a file in `Config/`.

4. **Sign in.** Xcode ▸ Settings ▸ Accounts ▸ **+** ▸ Apple Account. A free Apple ID gets a team called
   "Your Name (Personal Team)".

5. **Find your team id** (only if you left it out in step 2). Either:
   - In Xcode select the project ▸ target **NextSet** ▸ *Signing & Capabilities* ▸ choose your team, and do the same
     for the target **NextSetWidgets**. This works at once, but it is forgotten the next time the project is
     generated.
   - To make it permanent, put the id into `Config/Local.xcconfig` and run `xcodegen generate` again. After Xcode
     has created your signing certificate (it does so the first time you choose the team), this Terminal command
     prints it as the `OU=` value:

     ```
     security find-certificate -a -c "Apple Development" -p | openssl x509 -noout -subject
     ```

6. **Prepare the phone.** Connect it, unlock it and tap *Trust*. Turn on Developer Mode: Settings ▸ Privacy &
   Security ▸ Developer Mode (the switch appears after the phone has been connected to Xcode once), then restart
   the phone when asked.

7. **Run.** Choose the scheme **NextSet** and your iPhone as the destination, then press Run (⌘R). Xcode registers
   the bundle ids and the App Group with your team and installs the app.

8. **Trust yourself, first time only.** On the phone: Settings ▸ General ▸ VPN & Device Management ▸ your Apple ID
   ▸ Trust. Start the app again.

## What the build settings mean

All of them live in `Config/Shared.xcconfig`; override them in `Config/Local.xcconfig`.

| Setting | Default | Meaning |
|---|---|---|
| `BUNDLE_ID_PREFIX` | `com.example` | App id is `<prefix>.nextset`, widget extension `<prefix>.nextset.widgets`, App Group `group.<prefix>.nextset`, iCloud container `iCloud.<prefix>.nextset`. |
| `DEVELOPMENT_TEAM` | empty | Your team id. Empty works for the simulator only. |
| `ICLOUD_ENABLED` | `NO` | `YES` switches on iCloud sync and needs a paid team (below). |
| `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` | `1.0.0`, `1` | Version and build number of the app and its extension. |

## Free and paid accounts

| | Free Apple ID (Personal Team) | Apple Developer Program (paid) |
|---|---|---|
| App runs for | **7 days**, then press Run in Xcode again. Your data stays on the phone. | 1 year |
| App Group (widgets and Live Activity share the app's data) | yes | yes |
| HealthKit (Release 2) | yes | yes |
| iCloud sync (Release 2) | **no** – keep `ICLOUD_ENABLED = NO` | yes – set `ICLOUD_ENABLED = YES` |
| Limits | 3 sideloaded apps per phone; 10 new app ids per 7 days | none of these |

Re-installing over the existing app keeps its data. Deleting the app deletes its data: export a backup first
(the gear on Today ▸ Backup and restore).

### Switching on iCloud (paid team only)

Set `ICLOUD_ENABLED = YES` in `Config/Local.xcconfig` and run `xcodegen generate`. The app is then signed with
`Config/NextSet-iCloud.entitlements` instead of `Config/NextSet.entitlements`. That file adds the CloudKit container
`iCloud.<prefix>.nextset` and the push entitlement that CloudKit uses to announce changes. Xcode creates the
container the first time you build for a device. With a free team this build fails to sign; that is expected.

### HealthKit (Release 2)

HealthKit is **not** in the entitlements yet. When Release 2 adds Apple Health, the key
`com.apple.developer.healthkit` goes into `Config/NextSet.entitlements` **and** `Config/NextSet-iCloud.entitlements`,
and the usage texts `NSHealthShareUsageDescription` / `NSHealthUpdateUsageDescription` go into
`Config/NextSet-Info.plist` (localized in `App/NextSet/Resources/InfoPlist.xcstrings`). A free team can use HealthKit.

## Simulator only

No Apple ID is needed:

```
xcodegen generate
open NextSet.xcodeproj      # choose an iPhone simulator, press Run
```

## If something goes wrong

The messages are quoted from memory of Xcode's wording; yours may differ slightly.

| Message | Fix |
|---|---|
| "Signing for NextSet requires a development team" | Set `DEVELOPMENT_TEAM` (step 2 or 5) for both targets. |
| "Failed to register bundle identifier" / "not available" | Someone else owns that id. Choose another `BUNDLE_ID_PREFIX`, run `xcodegen generate`. |
| "Personal development teams do not support the iCloud capability" | `ICLOUD_ENABLED` must be `NO` with a free Apple ID. |
| "Unable to install", "integrity could not be verified" or the app closes at once | Do step 8. After 7 days with a free account: run from Xcode again. |
| "Maximum number of apps for free development profiles has been reached" | Delete another app that you installed from Xcode. |
| Widgets show nothing or the app cannot share data with them | The App Group was not registered: check that both targets have the same team, then build again. |
| My change to `Config/…` has no effect | Run `xcodegen generate` again; the project is generated. |
