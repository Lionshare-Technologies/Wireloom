# Releasing Wireloom

This note lays out the ways Wireloom could be distributed and what each one needs.

**Decided (2026-12-14):** iPhone and iPad through the App Store, and the Mac through the Mac App Store, in one App Store Connect app (Universal Purchase, bundle ID `io.lionsharetech.Wireloom`). The owner does not want to distribute the Mac app directly, so the direct-download section below is for reference only.

Nothing in the repository signs, notarises, uploads or publishes a build. CI runs lint and tests on unsigned builds only.

## What every channel needs

- **A paid Apple Developer Program membership.** Every channel below needs one. A free personal team can only run builds on the owner's own devices from Xcode, with profiles that expire after 7 days (see `WireloomLocalBuild.md`). The owner does not have a paid membership yet.
- **The team's identifiers.** `ORGANIZATION_IDENTIFIER` (currently `io.lionsharetech.apps`) and `DEVELOPMENT_TEAM` in `SharedXcodeSettings/DeveloperSettings.xcconfig`. App groups, the keychain group and the iCloud container are built from `ORGANIZATION_IDENTIFIER`; bundle IDs from `BUNDLE_ID_PREFIX` (`io.lionsharetech`), so both apps are `io.lionsharetech.Wireloom`. `CloudKitAccountDelegate.swift` reads the organisation identifier from Info.plist to name the iCloud container.
- **Release entitlements.** Leave `DEVELOPER_ENTITLEMENTS` empty, so the apps use `NetNewsWire.entitlements` (iCloud, push, app groups and, on the Mac, the App Sandbox) instead of `NetNewsWire-dev.entitlements`.
- **A version number.** `MARKETING_VERSION` (in `xcconfig/common/`) is 1.0 on both platforms and the build number (`NetNewsWire_version.xcconfig`) started at 1 for the first TestFlight build. Build numbers must only go up within each App Store Connect app.
- **The privacy policy** at a public URL. `HelpURL.privacyPolicy` points at `Technotes/privacypolicy.markdown` in the repository, which only works if the repository is public. Check the AI summaries section against the final code first.
- **Release notes.** A first draft is in `ReleaseNotes-Wireloom.md`.
- **The repository's visibility.** The Help menu, the user agent and the About screens link to `github.com/Lionshare-Technologies/Wireloom`. If the repository stays private, those links fail for everyone else.

## The channels

### Mac: direct download (Developer ID, notarised)

Users download the app from a website and open it like any other app. This is how NetNewsWire ships on the Mac.

Needs:

- A Developer ID Application certificate.
- Notarisation: upload each build to Apple's notary service and staple the ticket. Xcode's Organizer can do this (Distribute App > Direct Distribution). `buildscripts/build-local-test-release-config.sh` archives and exports with Developer ID but does not notarise; it is for testing on other Macs.
- A place to host the download, such as GitHub Releases.
- Updates: either users download new versions by hand, or Sparkle is turned back on (see below).

Feature notes: iCloud sync and push work with a Developer ID build when the App ID has the iCloud and push capabilities.

### Mac App Store

Needs:

- An App Store Connect app record, App Store distribution certificate and profile, screenshots, a description, age rating and the App Privacy answers (which should match the privacy policy: no data collected, plus what the AI summaries send if on).
- App Review. Apple reviews each version.
- **No Sparkle.** The App Store does not allow apps to update themselves. Done 2026-12-14: the Mac target no longer links Sparkle (the package is removed from the project), `Mac/AppDelegate.swift` builds its Sparkle code only `#if canImport(Sparkle)`, Check for Updates is hidden, the Sparkle keys are gone from `Mac/Resources/Info.plist`, and Settings has no Advanced pane (it held only update and crash-log controls; the privacy policy is in the Help menu). The crash reporter stays linked but never shows or sends a report, because `crashReportURL` is nil.
- The App Sandbox is required. The release Mac entitlements already turn it on; developer builds run without it, so test a sandboxed build before submitting.

### iOS: TestFlight

TestFlight is Apple's beta testing service. It is the usual first step before the App Store, and is needed to install on devices other than the developer's own for more than 7 days.

Needs:

- An App Store Connect app record and an App Store distribution profile.
- An archive uploaded from Xcode (Organizer > Distribute App > App Store Connect).
- For testers outside the team, a short Beta App Review.

### iOS: App Store

Needs everything TestFlight needs, plus screenshots, a description, an age rating, the App Privacy answers, and full App Review.

**The iOS app has never been launched**, on a device or the simulator. It has passed its unit tests only. Run it, and walk through the features, before any iOS distribution.

## What is switched off now, and turning it back on

These are off so that Wireloom builds with a free personal team, or because Wireloom has no servers.

| Feature | Why it is off | Turning it back on |
|---|---|---|
| **iCloud sync** | A personal team cannot sign the iCloud entitlement. Developer builds (`DEVELOPER_ENTITLEMENTS = -dev`) hide the iCloud account. | Paid team; enable iCloud with a CloudKit container `iCloud.<ORGANIZATION_IDENTIFIER>.Wireloom` on the App IDs; build with release entitlements. Test with a fresh container: Wireloom's container is new and empty, and its CloudKit schema must be deployed to production in the CloudKit console before release. |
| **Push notifications** | A personal team cannot sign the push entitlement. Push only carries silent CloudKit change notices. | Comes with iCloud: enable Push Notifications on the App IDs and use release entitlements. |
| **iCloud key-value storage** | Same as iCloud. | Same as iCloud. |
| **Sparkle updates (Mac)** | Wireloom has no update feed. `SUFeedURL` and `FeedURLForTestBuilds` in `Mac/Resources/Info.plist` are empty, and the app does not start Sparkle while `SUFeedURL` is empty. The Check for Updates menu item is disabled. | Only for direct download. Generate an EdDSA key pair with Sparkle's tools and add `SUPublicEDKey` to Info.plist (there is none now); host an appcast over HTTPS; set `SUFeedURL`; sign each release archive and add it to the appcast. `Technotes/HowToDoMacSparkleRelease.markdown` describes NetNewsWire's process. The files in `Appcasts/` are NetNewsWire's and must not be used. Update the privacy policy: update checks contact the appcast host. |
| **Crash reporting (Mac)** | Wireloom has no server to receive crash logs. `CrashReporter.crashReportURL` is nil, so pending crash reports are neither shown nor sent. | Needs a server that accepts the POST NetNewsWire's code sends, a URL in `CrashReporter.swift`, and a privacy policy change. App Store and TestFlight builds get Apple's crash reports without this, from users who opt in. |
| **Feedbin** | Developer builds hide it, as NetNewsWire's do. | Shown in builds with release entitlements. Needs no keys. |
| **Feedly and Inoreader** | They need OAuth client keys issued by each service; NetNewsWire's are not published. Hidden when keys are missing, and in developer builds. | Apply to each service for Wireloom's own client ID and secret. Supply them as `FEEDLY_CLIENT_ID` / `FEEDLY_CLIENT_SECRET` and `INOREADER_APP_ID` / `INOREADER_APP_KEY` (see `WireloomLocalBuild.md`); `buildscripts/updateSecrets.sh` writes them into the build. Never commit them. |
| **Share extensions, Safari extension, iOS widget data (Debug)** | Debug builds skip the shared app group (`SKIP_APP_GROUP_ACCESS`). | Release builds use the app group; a paid team registers it. |

## Before any release

- Run `buildscripts/wireloom-verify.sh` on the release commit.
- Launch both apps from a clean install, with release entitlements, and walk through the end-to-end checks in `WireloomPlan.md`.
- Check `KnownIssues.md`.
- Confirm the privacy policy matches the code, especially AI summaries.
- Decide what to do with upstream's Help links (NetNewsWire's help pages, themes gallery, "How to Support NetNewsWire", "Add NetNewsWire News Feed").

## Each new year

The About screen works out its copyright years from the date. Three files cannot: update the year in `NSHumanReadableCopyright` in `Mac/Resources/Info.plist`, `Mac/SafariExtension/Info.plist` and `Mac/ShareExtension/Info.plist` (for example "Copyright © 2026–2027 Lionshare Technologies LLC.").
