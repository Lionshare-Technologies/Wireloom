# Wireloom release notes

### 1.0.1 (draft, not released)

Changed:

- **iPad sheets.** Add Feed, Feed Lean Labels and Settings open at full height.
- **iPad panels.** The AI Summary and Coverage Gap panels are easier to read on iPad.
- **Lean, not Side.** The app says "lean" throughout for Left, Center and Right, where some places said "side": for example, Your Feeds by Lean, Headlines by Lean and the source picker's Lean filter.
- **Coverage plot.** Outlet names no longer break in the middle of a word.

### 1.0 (draft, not released)

The first version of Wireloom, a feed reader for Mac, iPhone and iPad built on NetNewsWire 7.4.

New:

- **Stories.** Articles from different feeds about the same event are grouped into a story, on your device. The Stories item in the sidebar lists each story with two or more sources once.
- **Coverage line.** In the article list, an article that belongs to a story with two or more sources shows a coverage bar, the number of sources and, when it applies, a Coverage Gap flag.
- **Coverage section.** Below such an article, a Coverage section lists the other sources by lean, with their headlines. Select one to read it.
- **Lean labels.** Give each feed a label from Left to Right in the feed inspector, or label all your feeds at once in Feed Lean Labels. Well-known outlets get a suggested label from a starter list of about 85, marked as suggested until you confirm it.
- **Coverage Gaps.** Stories covered by your labelled feeds from one lean and much less by those from another are flagged and listed in the sidebar. A sensitivity setting decides how much evidence a flag needs.
- **Stories settings.** Choose how far apart articles can be published and still be grouped (1 day to 1 week), and the Coverage Gap sensitivity.
- **OPML.** Exported OPML files carry your lean labels, and importing them brings the labels back. Other feed readers ignore them.
- **Optional AI summaries** of stories, made when you choose Summarize. Choose Local, Claude or Disabled in the Stories settings or in the introduction. Local writes the summary on your device with Apple's on-device model and sends nothing anywhere; it needs Apple Intelligence and iOS 26, iPadOS 26 or macOS 26. Claude uses Anthropic's Claude with your own API key: choosing Summarize sends that story's headlines and excerpts, with source names and lean labels, to Anthropic. Local is preselected where the on-device model is ready, and Claude elsewhere; neither sends anything until you choose Summarize, and Claude sends nothing without your key.

Changed from NetNewsWire:

- New name, icon and identifiers. Wireloom keeps its data separately and does not share it with an installed copy of NetNewsWire.
- No update checks and no crash log sending: Wireloom has no servers for them.
- Feedly, Inoreader and reader view are available only in builds made with their service keys.

Known limits: see [KnownIssues.md](KnownIssues.md). In particular, grouping can put unrelated articles together or miss related ones, and lean labels are not synced between devices except through OPML.

Thanks to Brent Simmons and everyone who has worked on NetNewsWire.
