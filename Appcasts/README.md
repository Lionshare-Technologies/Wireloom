# Appcasts

The XML files here are NetNewsWire’s Sparkle update feeds, kept only so that merges from upstream stay clean. Wireloom does not use them.

Wireloom has no update feed. `SUFeedURL` and `FeedURLForTestBuilds` in `Mac/Resources/Info.plist` are empty, automatic checks are off, and the Mac app does not start Sparkle while `SUFeedURL` is empty. See `Technotes/Releasing.md` for what setting up Wireloom’s own updates would involve.
