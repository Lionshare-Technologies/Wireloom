<img src="Mac/Resources/Assets.xcassets/AppIcon.appiconset/Icon-MacOS-256x256@1x.png" height=128 width=128 alt="Wireloom app icon">

# Wireloom

Wireloom is a free, open-source feed reader for Mac, iPhone and iPad. You subscribe to the feeds you choose, as in any feed reader. Wireloom then shows how those feeds cover the same news.

It reads [RSS](https://cyber.harvard.edu/rss/rss.html), [Atom](https://datatracker.ietf.org/doc/html/rfc4287), [JSON Feed](https://jsonfeed.org/) and [RSS-in-JSON](https://github.com/scripting/Scripting-News/blob/master/rss-in-json/README.md).

## What it adds

- **Stories.** Articles from different feeds about the same event are grouped into one story. A Stories list in the sidebar shows each story once, and every article in a story lists the other sources that covered it.
- **Lean labels.** Each feed can carry a label on a five-point scale from Left to Right. You set the labels. A small starter list suggests labels for about 85 well-known outlets, and the app marks those as suggestions until you confirm them.
- **Coverage Gaps.** A story covered by your labelled feeds from one lean and much less by those from another is flagged as a Coverage Gap, and listed in the sidebar. How much evidence a flag needs is a setting.

All of this works on your device, from your own feeds. The [user guide](Technotes/UserGuide.md) explains each feature and its limits.

An optional feature writes a short AI summary of a story when you ask for one: on your device with Apple's on-device model, where the device has it (nothing is sent anywhere), or with Anthropic's Claude, using your own API key. You choose which, or turn summaries off, in the Stories settings.

## Based on NetNewsWire

Wireloom is a fork of [NetNewsWire](https://github.com/Ranchero-Software/NetNewsWire) by Brent Simmons and the NetNewsWire contributors. Almost everything that makes it a good feed reader is their work. The interface, accounts, sync services, themes and AppleScript support are NetNewsWire's, and NetNewsWire's [help pages](https://netnewswire.com/help/) apply to them.

Wireloom is not made or endorsed by the NetNewsWire project. Please report Wireloom problems [here](https://github.com/Lionshare-Technologies/Wireloom/issues), not to NetNewsWire.

Wireloom is released under the MIT licence, as NetNewsWire is. See [LICENSE](LICENSE).

## Building

You can build and run Wireloom with a free Apple account; no paid developer membership is needed. Some features are off in such builds (iCloud sync, some sync services).

You need a Mac with Xcode 26 and, to run the checks, SwiftLint.

1. Clone this repository.
2. Create `SharedXcodeSettings/DeveloperSettings.xcconfig` next to the repository folder, as described in [Building Wireloom locally](Technotes/WireloomLocalBuild.md).
3. Open `NetNewsWire.xcodeproj` (the project file keeps its upstream name) and run the `NetNewsWire` scheme for the Mac or `NetNewsWire-iOS` for iPhone and iPad.

`buildscripts/wireloom-verify.sh` runs SwiftLint and both test plans, as CI does.

## Privacy

Wireloom has no accounts, analytics or crash reporting, and its makers receive no data from it. Stories and coverage are worked out on your device. The app connects to your feeds' servers, to any sync service you add, and to Anthropic only if you choose Claude for summaries, enter your own API key and ask for a summary. See the [privacy policy](Technotes/privacypolicy.markdown).

## Status

Wireloom is early and has not been released.

- The Mac app builds and runs, and its features have been tried with real feeds.
- The iOS app builds and passes its tests, but has not yet been launched on a device or simulator.
- The thresholds for grouping articles were tuned on a test set of invented headlines, not measured on real feeds.
- The starter list of lean labels is an editorial compilation, reviewed and approved by the project owner. It is a starting point, not a rating.

[Known issues](Technotes/KnownIssues.md) lists what is unfinished or unverified.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Wireloom is developed with AI assistance.
