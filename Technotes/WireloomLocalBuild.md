# Building Wireloom locally with a free Apple account

Wireloom can be built and run with a free personal team: an Apple Account signed in to Xcode, with no paid Apple Developer Program membership. A personal team cannot sign iCloud (CloudKit), push notifications or iCloud key-value storage. NetNewsWire already has a developer setting for this case, and Wireloom uses it.

## One-time setup

1. In Xcode, open Settings > Accounts, add your Apple Account and note your personal team. Its Team ID is also shown in Keychain Access (see `FindingYourDevelopmentTeamID.md`).
2. Create the folder `SharedXcodeSettings` next to the repository folder (not inside it). If the repository is at `~/Developer/Wireloom`, the folder is `~/Developer/SharedXcodeSettings`.
3. In that folder, create `DeveloperSettings.xcconfig` with:

```
CODE_SIGN_IDENTITY[sdk=macosx*] = Apple Development
CODE_SIGN_IDENTITY[sdk=iphoneos*] = Apple Development
CODE_SIGN_IDENTITY[sdk=iphonesimulator*] = Apple Development
CODE_SIGN_STYLE = Automatic
DEVELOPMENT_TEAM = <your personal Team ID>
ORGANIZATION_IDENTIFIER = io.lionsharetech.apps
DEVELOPER_ENTITLEMENTS = -dev
PROVISIONING_PROFILE_SPECIFIER =
```

The file must be plain text. TextEdit saves rich text by default, which Xcode cannot read: the build then fails with "unexpected character" errors from the file and with an iCloud and Push Notifications signing error. Create it in a code editor, or in TextEdit choose Format > Make Plain Text before saving. Do not set the team or bundle identifier in Xcode's Signing tab; that edits the project file and bypasses this file.

`setup.sh` writes the same file, but it appends to an existing one, so delete the old file before running it again.

`DEVELOPER_ENTITLEMENTS = -dev` makes the Mac and iOS apps use `NetNewsWire-dev.entitlements`, which has no iCloud or push entitlements. The Mac app also runs without the App Sandbox in this mode.

Bundle identifiers are built from `ORGANIZATION_IDENTIFIER` and must be unique to your team. If Xcode says one is already taken, change `ORGANIZATION_IDENTIFIER` here, for example to `io.lionsharetech.apps.<yourname>`. Bundle IDs are built from `BUNDLE_ID_PREFIX` (`io.lionsharetech`, in `NetNewsWire_codesigning_common.xcconfig`): the iOS and Mac apps are both `io.lionsharetech.Wireloom`, so they share one App Store listing. App groups, the keychain group and the iCloud container are built from `ORGANIZATION_IDENTIFIER` (`io.lionsharetech.apps`).

## What a developer build leaves out

When `DEVELOPER_ENTITLEMENTS` is `-dev`, the app treats itself as a developer build and hides:

- the iCloud account,
- Feedbin, Feedly and Inoreader accounts.

Feedly and Inoreader are also hidden in any build made without their API keys, because they rely on keys that NetNewsWire does not publish.

The reader view works in every build, including developer builds and builds without keys: it finds the article on the device and needs no service.

The Mac app also never starts Sparkle and does not send crash logs, because Wireloom has no update feed or crash report server yet.

## Supplying API keys (optional)

`buildscripts/updateSecrets.sh` runs before each build from the Mac and iOS schemes. It reads these environment variables, and the scheme passes build settings to it, so they can also go in `DeveloperSettings.xcconfig`:

```
FEEDLY_CLIENT_ID = ...
FEEDLY_CLIENT_SECRET = ...
INOREADER_APP_ID = ...
INOREADER_APP_KEY = ...
MERCURY_CLIENT_ID = ...
MERCURY_CLIENT_SECRET = ...
```

Wireloom does not use the `MERCURY_*` keys: its reader view runs on the device. `updateSecrets.sh` still accepts them, unchanged from NetNewsWire.

These must be your own keys, issued to you by each service. Developer builds still hide these services even when keys are present.

## Limits of a personal team

- Provisioning profiles expire after 7 days. Run the app from Xcode again to renew them.
- A personal team can register 10 App IDs per 7 days. Debug and Release builds use different bundle identifiers (Debug adds `.Debug`), and each app has extensions, so build one configuration only. Debug uses 6 App IDs across Mac and iOS.
- iOS allows 3 apps from a personal team on a device at a time.
- Debug builds skip the shared app group container (`SKIP_APP_GROUP_ACCESS` in `xcconfig/NetNewsWire_project_debug.xcconfig`), so the share extensions, the Safari extension and the iOS widget do not get data from the app in Debug.

## Where data is stored

Wireloom does not share data with an installed copy of NetNewsWire. A developer build on the Mac stores its data in `~/Library/Application Support/Wireloom` and its preferences under `io.lionsharetech.Wireloom.Debug` (inside `~/Library/Containers/io.lionsharetech.Wireloom.Debug` when the build is sandboxed, that is, without `DEVELOPER_ENTITLEMENTS = -dev`). The app group is `group.io.lionsharetech.apps.Wireloom` on the Mac and `group.io.lionsharetech.apps.Wireloom.iOS` on iOS, each with `-DEBUG` added in Debug builds.

## Updating the checkout

Run `buildscripts/wireloom-pull.sh` instead of `git pull`. Xcode rewrites the string catalogs (`*.xcstrings`) on every build, to match the text in the code, and re-saves `Info.plist` files with their keys sorted. Those changes are Xcode's own output, but they make `git pull` refuse to run. The script discards local changes to those files only, then pulls. If any other file has local changes, it stops and lists them without touching anything.
