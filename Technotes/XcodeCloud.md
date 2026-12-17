# Branches, Xcode Cloud and releases

Set by the owner on 16 December 2026.

## Branches

| Branch | Purpose | Who changes it |
|---|---|---|
| `wireloom-alpha` | Day-to-day work. The owner pulls it to verify and test locally. | Pushed to freely. |
| `wireloom-beta` | What TestFlight gets. An Xcode Cloud workflow builds every change. | Only by merging `wireloom-alpha` into it, on the owner's go-ahead. |
| `wireloom` | Production: what the App Store gets, once the production workflow exists. | Only by merging `wireloom-beta` into it, on the owner's request. |

`main` remains a mirror of NetNewsWire.

Each promotion is a pull request merged with a merge commit, not a squash, so the branches never drift apart and nothing has to be merged back. `git log --first-parent wireloom-beta` shows one entry per TestFlight release.

## Numbers

- **Build number.** Xcode Cloud assigns it. `CURRENT_PROJECT_VERSION` in `xcconfig/common/NetNewsWire_version.xcconfig` is used only by local builds and is no longer raised by hand. In App Store Connect, under Xcode Cloud > Settings > Build Number, Next Build Number was set above every build uploaded before Xcode Cloud (the repository's number reached 18, so 19 or higher). Mac build numbers must keep increasing across versions.
- **Version number.** `MARKETING_VERSION` (in `NetNewsWire_ios_target_common.xcconfig` and `NetNewsWire_mac_target_common.xcconfig`, kept equal) is raised at the first merge from alpha to beta after a release, so TestFlight builds carry the version that will ship. It is not raised when beta is merged to production.

## What an Xcode Cloud workflow needs

- **`ci_scripts/ci_post_clone.sh`** runs after the clone. It generates `SecretKey.swift` from its template (local builds do this in a scheme pre-action, which Xcode Cloud did not run before compiling) and writes the signing settings.
- **Environment variable** `WIRELOOM_DEVELOPMENT_TEAM`, marked Secret: the Apple Developer Team ID. `ci_scripts/ci_post_clone.sh` writes it into the signing settings file that local builds keep outside the repository. It is never printed or committed.
- **Start condition:** changes to the workflow's branch (`wireloom-beta` for TestFlight).
- **Xcode version:** the one the owner tests with locally, if Xcode Cloud offers it; otherwise note the difference, because a newer SDK can change behaviour that was only tested with the older one.
- **Actions:** archive the iOS scheme (`NetNewsWire-iOS`) and the Mac scheme (`NetNewsWire`); one workflow can do both.
- A commit whose message contains `[ci skip]` does not start a build.
