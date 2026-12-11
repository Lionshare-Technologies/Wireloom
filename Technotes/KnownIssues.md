# Known issues

What is unfinished, unverified or limited in Wireloom, gathered from the plan and the code. Update it as items are fixed.

## Not yet verified

- **The iOS app has never been launched**, on a device or the simulator. It builds and passes its unit tests. The iOS lean picker and the iOS Feed Lean Labels screen still await the owner's review.
- **Clustering quality on real feeds has not been measured.** The thresholds (join 0.25, merge 0.20, embedding weight 0.9) were tuned against a test set of invented headlines (precision 0.95, recall 0.84 to 0.86 there). With 10 real feeds, the pipeline formed stories as expected, but whether those stories are right was only looked at by eye.
- **Performance on large libraries is unmeasured.** The changes in `StoryPipelinePerformance.md` were reasoned from the code, not timed.
- **AI summaries with Claude** have been compiled and unit-tested with a fake client only. No request has been made to Anthropic's API from the app, so the request format, error handling and summary quality are untested against the real service.
- **Local AI summaries** (Apple's on-device model, through the Foundation Models framework) were written against Apple's documentation and have never been compiled or run. They cannot run on the development Mac (Intel, macOS 15) or in the iOS simulator on it, so they can be tested only on an iPhone that supports Apple Intelligence. Unknown until then: the quality of the summaries from the shorter on-device prompt, whether the limits (6 sources, 400 characters of each excerpt) leave enough room in the model's 4,096-token context window for languages other than English, how long a summary takes, and which errors the system reports on the installed iOS version. The code was written for the iOS 26.2 SDK; a newer SDK marks the error type it uses as deprecated, which is an error in this project's builds until the code is updated.
- **The AI Summary panel and its entry points** (the Summarize button, the Article menu commands, the row menus, the Coverage link, the new Stories settings and both introduction screens) were written from the design in `AISummaryDesign.md` without a compiler and have never been built or run. Most likely to need a fix at the first build: the glass button style on the 26 systems, the symbol effects on the iOS bar button, and the popover's height following its content.
- **Private Cloud Compute** is designed and its wording is in place, but it is not built. Its row does not appear in Settings or the introduction.

## Interface

- **Mac column layout.** The multi-column article list shows story coverage in its own "Coverage" column, which is always present and does not sort.
- **Row layouts follow three Timeline settings**: Thumbnails, Feed Icons and Feed Icon Size (see the user guide). What may surprise:
  - Feed Icon Size now means 36, 48 and 76 points (it was 24, 36 and 48), so a stored choice shows larger logos than before. Thumbnails defaults to Small on a new install; a choice already made is kept.
  - With Feed Icons on Automatic, a logo shows at the top left only when Thumbnails is None; with Small or Large it needs Always. A single feed's list follows the same rule as any other. The note in the Mac's Timeline settings ("Automatic shows icons for folders, smart feeds, and authors with avatars") does not say so.
  - With Thumbnails on Small, a row with no picture shows its feed's logo in the picture's place (unless Feed Icons is Never), in a single feed's list too. Many feeds only offer a small logo, and logos stored before they were kept at 76 points stay small until fetched again; those sit centred on the slot's faint background.
  - With Thumbnails on Small and Feed Icons on Never, a row with no picture starts its text further left than rows with one. The same is true of story rows whose story has no picture.
  - The logo's top is now level with the top of the first line of text. NetNewsWire sets it 4 points lower.
  - With Thumbnails on Small and Feed Icons on Always, the picture at the right stays directly under the date when the row has a coverage line, and the coverage line ends before it.
  - The row previews in the iOS Timeline settings show the picture at the left when there is no logo, but still offer a "feed icon and thumbnail" preview under Automatic, which no list shows.
  - At accessibility text sizes on iOS the stacked row is as it always was: Automatic shows logos there even with small thumbnails, and there is no stand-in logo.
- **Stories and Coverage Gaps.** The Mac column layout's Feed column is empty in these two lists; sorting them by Feed still sorts by the feed name that is not shown. The Feed Icons setting does nothing in them. The row's context menu still names the feed (Go to Feed and, on iOS, Mark All as Read in the feed).
- **Large thumbnails have a faint fill behind them**, in every list, as wide as the thumbnail area.
- **A story row's image can come from another source** than the article the row lists, when that article has none. When a newer article becomes the story's listed article, the image can change with it.
- **Another source in the article pane.** In Stories and Coverage Gaps, after you choose another source in the Coverage section, the article pane and the selected row show different articles. The toolbar's read and star buttons, and the menu commands, describe the article in the pane; the row's unread dot and star describe the row's article. Commands on the row itself (its context menu, swipe actions, Edit > Copy with the list focused, and double-click on the Mac) act on the row's article. AppleScript's current article is the one in the pane.
- **Relaunch after reading another source.** The row's own article comes back, not the other source. On iOS it can open at the other article's scroll position, or in reader view if the other article was, because the article view saves those for whatever it shows.
- **Stories list.** Each story is listed by its most recent article. When another source covers the story, the row changes to that newer article, so a story you have read shows as unread again.
- **Mark All as Read** in Stories and Coverage Gaps marks every source's unread article in the listed stories, not only the listed article. Marking one article as read marks only that article.
- **The introduction** can be reopened on iOS from Settings > Stories > How Stories Work. On the Mac it can only be reopened from the Debug menu. Both include the AI summaries screen.
- **Local summaries on a device that cannot use them.** The Local choice stays in the list, dimmed, with the reason in place of its subtitle. In the Mac Stories settings it is a dimmed item in the Summaries pop-up button, and the reason is its tooltip.
- **The Mac Stories settings pane changes height** when the summary choice changes, because the rows for the key, the models and the Reading Limits show only when they apply. The pane is wider than before: the automatic-start checkbox's label is on one line. The Mac introduction's summary sheet keeps one size and leaves empty space when Local or Disabled is chosen. Its choices are drawn as rows with a radio mark, not as system radio buttons, so that each can carry its subtitle.
- **A summary's source can differ from the current choice.** A summary written by Claude stays, with its attribution saying so, after you switch to Local, until you choose Summarize Again; and the other way round.
- **The on-device model can decline a story in its own words.** When it does, its reply is shown as the summary, because the system gives no way to tell the two apart.
- **AI Summary panel: known differences from the design.**
  - While a summary is written, the moving ellipsis sits on its own line under the text, not after the last word.
  - Command-C with nothing selected copies the summary on the Mac only. On iPad, use Copy Summary in the More menu.
  - The Summarize button's accent tint, which marks a stored summary, cannot be told from the normal tint on iOS 18, where every bar button is in the accent colour.
  - On iPhone the sheet at medium height covers the bottom toolbar. While it is open, Share and the other commands that present something wait until it is closed.
  - With summaries Disabled on iPhone and iPad, Command-Y and Shift-Command-Y still appear in the keyboard shortcut list; they do nothing.
  - On the Mac, a toolbar arrangement saved before this version gets the Summarize item added after Reader View once. If Reader View is not in the toolbar, add Summarize from Customize Toolbar. When the item is not in the toolbar, the popover opens from the top of the article pane.
  - A summary stored by an earlier version shows no "written by" line, only its notice and its date, because it was not written from reader text.
- **Lean colour contrast.** Three light-mode lean colours (Lean Left, Center, Lean Right) have less than 3:1 contrast against white. No text is drawn in those colours, and the coverage is always available in words.
- The Mac Advanced settings still show NetNewsWire's update controls (release or test builds, check automatically). They do nothing, because updates are off.
- Wireloom Help opens Wireloom's user guide on GitHub, which links to NetNewsWire's help for the shared features. The help buttons in a few secondary windows (activity log, error log, account statistics) still open NetNewsWire's help pages. The Help menu still has two upstream items: "How to Support NetNewsWire" and "Add NetNewsWire News Feed". The forum item was removed, because the repository has no Discussions; add it back if Discussions is turned on.
- The first launch subscribes to the NetNewsWire Blog, as the only default feed.

## Reader view

- **Not yet verified.** The on-device reader view (Mozilla Readability 0.6.0 in a hidden web view, branch `finish/reader-view`) has not been compiled or run. See its checks in `FinalChecklist.md`.
- **Sites that build their text with JavaScript** give no reader view: the page is read as the server sends it, and the site's scripts are never run. The Reader View button shows the failure and the feed's version of the article stays.
- **Paywalls and sign-ins.** The page is downloaded without cookies, so a paywalled site gives only what a visitor who is not signed in sees, often a teaser.
- **Limits:** pages over 8 MB, pages that are not HTML (such as PDFs), and extractions over 45 seconds (30 seconds without data from the server) fail.
- **Multi-page articles** show only the first page. Readability does not follow "next page" links.
- Readability's choice of text is heuristic: it can leave out part of an article, such as a photo gallery or an embedded table, or keep a caption or a related-articles box.
- A page that is not an article (a home page, a search page) either fails or shows its longest block of text.
- Pages with less than 140 characters of text are treated as having no article, so very short posts fail.

## Stories and coverage

- Grouping can join two different events whose headlines share many words and names, and can keep one event apart when outlets word it differently. Two articles from the same feed are never compared directly.
- Articles in different languages are never grouped together. Short articles whose language cannot be told are compared with all languages.
- Coverage Gaps only reflect the feeds you follow and have labelled, and stays locked until 2 sides each have 2 labelled feeds. Unlabelled feeds are listed but not counted. A source may have covered a story in an article grouped as another story; Search for This Story is there to check.
- Coverage Gaps: the Coverage Gap popover on iPad and the Mac is anchored to the link's rectangle as the page reports it; on iPad with the bars hidden or the page zoomed it may point a little off the link.
- The Apple sentence embedder (hidden default `StoryEmbedder`, see `HiddenPrefs.md`) is off: its thresholds are untuned, and it turns off most of the faster candidate search.
- On first launch, only articles already inside the grouping window are grouped, and at most the newest 20,000 of them.
- Changing the grouping window restarts the story pipeline. A longer window also groups recent articles that were too old for the previous one; a shorter one archives stories that no longer fit.

## Lean labels

- **Labels are not synced between devices**, or to sync services or iCloud. Only OPML export and import carry them. If a sync service removes a feed and adds it back, its label is lost.
- The starter list is an editorial compilation of about 85 outlets, approved by the owner. It is US-centred, uses one left-right axis, and needs reviewing at least once a year. See `SourceLeanSuggestions.md`.
- Feeds hosted on a third-party domain (FeedBurner, Substack, a CDN) only get a suggestion through their home page's domain.

## Builds and distribution

- **Free personal team limits**: no iCloud sync, push or iCloud key-value storage; Feedbin, Feedly and Inoreader hidden; profiles expire after 7 days; 10 App IDs per 7 days; 3 apps per iOS device. Debug builds skip the shared app group, so the share extensions, Safari extension and iOS widget get no data from the app in Debug. See `WireloomLocalBuild.md`.
- No update feed, no crash report server, no distribution channel chosen. See `Releasing.md`.
- The version and build numbers are still NetNewsWire's (7.4b1 / 7.4, build 7245).
- The Xcode project, schemes, test plans and some file names keep their NetNewsWire names, to keep merges from upstream simple.
- CI (`.github/workflows/ci.yml`) is kept working but has not run on the fork: GitHub Actions must be enabled for the repository, and it assumes upstream's runner image (`macos-26`) and Xcode 26.6.

## Performance and memory

- A story row whose own article has no image looks the story's other articles up in the articles database, on the main thread, the first time the row is measured or shown with thumbnails on. The result is kept until the story's articles change. On the Mac with large thumbnails every row is measured, so a long Stories list with many image-less articles does many small lookups. Not timed.

See `StoryPipelinePerformance.md` for detail. In short:

- Stories from the last 30 days, with each article's title and up to 400 characters of text, are kept in memory.
- Once an hour, maintenance loads every tracked article (up to 30 days of them) from the articles databases to check it still exists.
- The Stories and Coverage Gaps unread counts load the listed article of every story, for each account, whenever stories change.
