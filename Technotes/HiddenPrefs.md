# Hidden Preferences

See AppDefaults.swift for the app’s preference keys, including hidden prefs.

Hidden preferences tend to be named for a person:

1. To distinguish them from regular, un-hidden preferences, and
2. So we can remember who asked for them.

#### Main window titles

The main window doesn’t display its title, partly because it looks cooler that way and partly because it’s redundant information.

The downside to this is that title-less windows do not allow the toolbar to show button names on macOS Catalina. (This is an AppKit thing.)

To turn window titles on, set `KafasisTitleMode` to true.

#### Show separators between articles in the timeline

Set `CorreiaSeparators` to true.

#### Double-click a feed in the sidebar to mark it as read

Set `GruberFeedDoubleClickMarkAsRead` to true.

#### Suppress the automatic sync on launch

Set `DevroeSuppressSyncOnLaunch` to true.

#### Wireloom: choose the text embedder for story clustering

Set the string `StoryEmbedder` to `sentence` to group articles with Apple’s on-device sentence embeddings (NaturalLanguage), falling back to TF-IDF for languages without a sentence model. Any other value, or no value, uses TF-IDF, the default.

On the Mac, quit Wireloom first, then for a Debug build:

    defaults write io.lionsharetech.Wireloom.Debug StoryEmbedder sentence

(Use your own `BUNDLE_ID_PREFIX` in place of `io.lionsharetech`; Release builds have no `.Debug`. A sandboxed build reads these from its container, so run `defaults` while it is not running.) `defaults delete io.lionsharetech.Wireloom.Debug StoryEmbedder` goes back to TF-IDF.

The setting is read when the story pipeline starts, at launch or when the clustering window changes. Stories already formed are kept; features for articles still in the window are recomputed with the new embedder.

This is for testing only. The sentence embedder’s thresholds (`ClusteringConfiguration.sentenceEmbedding`) have not been tuned against the fixtures, so it may group unrelated articles or miss related ones. Dense vectors also turn off most of StoryKit’s faster candidate search, so clustering is slower on large libraries (see `StoryPipelinePerformance.md`).
