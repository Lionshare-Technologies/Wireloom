# Wireloom: checklist

One short list. Each item is a feature to try, not a procedure: use it the way you would, and report anything that looks or behaves wrong. The earlier step-by-step version is in `FinalChecklist-Detailed.md`, for when an item needs exact steps or wording.

Before each round: `buildscripts/wireloom-pull.sh`, check `git log -1 --oneline`, run `buildscripts/wireloom-verify.sh`, then build and run from Xcode.

## Mac: done

Checked by the owner on an Intel Mac (macOS 15.8, Xcode 26.2), 5 to 7 December 2026.

| Feature | Result |
|---|---|
| App launches, signs with a free personal team, new icon | Passed |
| Introduction and the AI Summaries screen | Passed |
| Stories and Coverage Gaps lists: rows, order, images, show and hide | Passed |
| Other lists: logo slot and article image with Small thumbnails; fill behind Large thumbnails | Passed |
| Row layouts A to I by Thumbnails, Feed Icons and Feed Icon Size (table in `Shared/Timeline/TimelineRowLayout.swift`; new sizes 36, 48, 76; Thumbnails defaults to Small; stand-in logo), branch `finish/stories-list` | Not checked |
| Badge Count in Settings > General: the Dock badge counts the chosen list (Stories by default), branch `feature/badge-count` | Not checked |
| Column layout Coverage column, tooltip, VoiceOver | Passed |
| Mark All as Read in Stories and Coverage Gaps marks every source's article | Passed |
| Coverage section: choosing another source stays in Stories; toolbar follows the article shown; getting back to the row's article | Passed |
| AI Summary: the Summarize button after Reader View, the popover for an article and for a story, Settings > Stories, branch `summary/ui` | Not checked |
| Reader view on the device: normal, script-built and paywalled pages, always-on per feed, relaunch, offline, only the article's site contacted (checked with a firewall) | Passed |
| Performance with about a dozen feeds | Passed |
| Help menu | Passed |
| About Wireloom: icon, Wireloom Credits, dedication with the quote, copyright lines, Licenses link | Not checked |
| Coverage Gaps rework: locked screen and Your Feeds by Side, the rows' dots and counts, the badge and Show Coverage Gap elsewhere, the gap card and the panel, Include Closed Gaps, branch `gaps/ui` | Not checked |

Not checked on the Mac: right-to-left text in reader view; first-launch time with a large library; a refresh and a relaunch while another source is showing in Stories.

## iOS simulator: not started

The iOS app has never been launched. Run the `NetNewsWire-iOS` scheme on the iPhone 17 simulator.

1. **It launches** and shows the introduction, then the AI Summaries screen.
2. **Feeds and lists.** Add or import feeds, refresh, and look at Today, Stories and Coverage Gaps: the rows should match the Mac's.
3. **An article.** Open one from Stories: the Coverage section, choosing another source without leaving Stories, and Reader View.
4. **Feed inspector.** Long-press a feed > Get Info, and set its lean. This is the screen most likely to fail; a missing Lean row is the built-in fallback, not a crash.
5. **Settings > Stories.** The summary choice, Feed Lean Labels, and the sidebar toggles.
6. **Large text and dark mode.** One look at each.
7. **Settings > General > Badge Count.** The icon's number counts the chosen list.
8. **AI Summary.** The Summarize button after Reader View opens the sheet: an article from Today, a story from Stories.
8a. **Settings > About.** The Wireloom icon, credits, dedication and copyright.
8b. **Coverage Gaps.** With feeds on one side only it shows the locked screen; once unlocked, open a gap from the list (card, Show Details, the sheet) and one from Stories by long-pressing its row.

## iPhone: not started

9. **Install on the iPhone 17** from Xcode with the personal team.
10. **Local summaries.** Local should be preselected with no key field. Summarize a story, then again in Airplane Mode: the pages cannot load, so it should say so or use feed text, and nothing should be sent to an AI service.
11. **Top Stories widget.** Add it to the Home Screen. In a Debug build on a personal team it may show only its empty state.

## Pre-publish round, build 4: not started

Everything here was written on 14 December 2026 and has never been compiled. Update with `buildscripts/wireloom-pull.sh`, run `buildscripts/wireloom-verify.sh`, paste `verify-report.txt` if it fails. Then try each item the way you would use it and report anything that looks or behaves wrong. Designs: `PrePublishDesign.md`; mock-ups: https://claude.ai/artifact/9bvsgiCSEgmFTii5ABEUQj.

Mac:

1. **Sidebar.** Stories, Coverage Gaps, Starred, then Subscriptions; Today and All Unread are hidden until switched on in Settings > Appearance. A new install opens on Stories. Go menu: ⌘1 to ⌘6.
2. **Subscriptions.** Select it in the sidebar: the health table, filters, sorting, the context menu, Delete then Undo, and going back to a feed (the split positions should return).
3. **Choosing sources.** Debug > Show Introduction ends with Choose Your Sources; Add Feed opens on Browse Sources. Try the Side and Feed Text filters, watch the status symbol go from red to yellow to green, and subscribe to a few.
4. **AI Summary on feed text.** Summarize a story: the Limited source text warning, its X (both choices), Use Reader View Text… and the disclaimer, then Update. Settings > Stories has the two new switches.

iPhone and iPad:

5. **Tabs.** Stories, Coverage Gaps, Feeds, Search. Open Settings from the gear at the top left of the Feeds tab (Done closes it). Open an article (the tab bar should hide and come back), switch tabs and return, use Search, open the app from a widget and from a notification.
6. **Feeds tab.** Feeds that are not healthy show a symbol by their count; the filter button; Get Info has a Health section; the + menu.
7. **Choosing sources and the warning.** As items 3 and 4.
8. **iPad.** Turn the tab bar into a sidebar and use its Feeds section (Starred, a folder, an account); a narrow Slide Over window; ⌘1 to ⌘6 on a keyboard.
9. **iPhone: tab bar while reading.** Opening an article or a story slides the tab bar away with the page; Back brings it back the same way. A feed's article list keeps the tab bar.

Worth exact steps, because ordinary use will not find them:

- **If the tab layout is unusable**, add the launch argument `-WireloomClassicLayout YES` to the scheme: the app should be exactly as it was in build 3.
- **Launch the iPhone app cold three or four times.** Watch for an empty Stories list, or a bottom toolbar above the tab bar. These are the two failures judged most likely.

## Onboarding round, build 7: not started

Written on 15 December 2026 on top of build 6; not compiled when written. Designs: `PrePublishDesign.md` section 6.

1. **Introduction.** Mac: Debug > Show Introduction. iPhone: Settings > How Stories Work. Four pages in order: Welcome (Stories, Coverage Gaps, Feeds), AI Summaries (the first choice is Apple Intelligence (Local)), Sync with iCloud, Choose Your Sources.
2. **iCloud page.** On a device with no iCloud account in Wireloom: the four lines under What to know, the Turn Off switch (on when the local account is empty, off when it has feeds), Use iCloud, and that a feed added afterwards goes to iCloud. Signed out of iCloud: it should say so.
3. **A new install** has no feeds until you choose some.
4. **Mark as read.** Rest on a list: unread dots fade after about a second. Flick quickly: those rows stay unread. Settings > General > Mark as Read reads "When opened or shown in the Timeline".
5. **iPhone, tab bar while reading.** Open a story or an article: the tab bar should slide away with the page, with no button in its place, and come back with Back. A feed's article list in the Feeds tab keeps the tab bar.
6. **Stories with fewer than two feeds.** With no feeds, or one, Stories shows "Stories Needs at Least Two Sources" and Browse Sources opens the source picker; adding a second feed takes the screen away.
7. **Stories with no stories.** With two or more feeds and no shared event, Stories shows "No Stories", the way Coverage Gaps shows "No Coverage Gaps".
8. **iPhone, tab bar motion (build 9).** No longer applies: since build 16 the tab bar stays on screen (Navigation restructure, below).

10. **Tapping the current tab.** Scrolled down in Stories, Coverage Gaps or the feeds list, tap that tab again: it should scroll to the top. In Feeds with a feed's articles showing, tapping Feeds should go back to the feeds list.

Worth exact steps:

- **Existing install:** at the next launch you should be shown the iCloud page once (only if Wireloom has no iCloud account) and nothing else.

## Navigation restructure, build 16: not started

Written on 16 December 2026 (`iOSNavigation.md`). The tabs, stacks and cover were checked on an iPhone; launch, links and the keyboard were changed afterwards and not compiled or run when written. It replaces the tab bar hiding and motion of builds 9 to 15 and the classic layout: the earlier items about the tab bar sliding away, `-WireloomClassicLayout` and `-WireloomNativeTabBarHiding` no longer apply. There are no `NAV` console lines any more.

Since build 18 an article opens as a full-screen cover (`PrePublishDesign.md` 7.1); the items about the article are for the cover.

1. **Launch.** Quit with a feed and an article open, then launch (iPhone and iPad): Stories, no article, and the Feeds tab on its list with folders expanded as left.
2. **Tab bar.** It stays on screen in every list; on iOS 26 it shrinks when a list is scrolled down.
3. **Feeds tab.** Tap a feed: its articles slide in; Back and a swipe back return to the feeds list with nothing selected.
4. **Opening an article.** From Stories, Coverage Gaps, Search and a feed: it grows out of the row over everything, with a close button at the top left and the same bottom bar as before.
5. **Closing an article.** By the close button, by dragging it down and by swiping from the left edge: it shrinks back into its row, and the row is no longer selected; a drag let go leaves it open.
6. **Moving while open.** Next and Previous, and Next Unread through the end of a feed to the next feed's unread article, change the article without closing it; closing then shrinks into the new article's row.
7. **From the article.** The AI Summary panel and Share open over the article and close back to it.
8. **Tapping the current tab.** Deep in a tab it goes back to the first screen; on the first screen it scrolls to the top.
9. **Sheets.** Settings (the gear and ⌘,), Add Feed, Get Info, Current Activity, the AI Summary panel's settings: each opens once, over whatever is showing, and closes.
10. **Links.** A widget, a notification, Handoff, a quick action and a `feed:` link, from a cold start and with the app running, open the right tab and screen at once; with an article open, a widget or a notification for another article replaces it, in the same or another tab.
11. **iPad.** The article covers the whole window, sidebar included; the sidebar's Feeds rows (Starred, a folder, an account) open in the Feeds tab with Back to the list.
12. **Keyboard.** In a list, Up and Down move the selection and Right Arrow or Return opens the row; Left Arrow goes back from a feed's articles to the feeds list and closes an article, as Escape does. Also ⌘1 to ⌘6 (from an article too: it closes first), Next Unread (⌘/), Mark All as Read (⌘K).

iPad (the centred column, `iOSNavigation.md` "The iPad column"; not compiled or run when written):

- **Full width.** In the feeds list, Stories, Coverage Gaps, Search results and a feed's articles, the rows sit in a centred column about 700 pt wide, with headers, the "Show All" line, the Coverage Gaps tip and the Next button in it; large titles and bar buttons stay at the window's edges.
- **Sidebar open.** The column narrows or re-centres in the room that is left, in each list.
- **Split View and Slide Over.** Narrow windows look as on iPhone; dragging the divider moves the column without a jump.
- **Rotation.** Portrait and landscape, in each list, with a list scrolled part-way down.
- **Swipe actions.** On a feed and on an article, both directions: the buttons appear inside the column, not at the window's edge.
- **Large text.** At the largest accessibility size the column is still about 700 pt wide and rows grow taller.
- **Feeds list look.** The same grouped cards as on iPhone; a pressed or selected row is grey on both; a hardware keyboard's focus ring and the pointer behave as in Settings.

## Wireloom 1.2: not started

On `wireloom-alpha`. Written without a compiler for the app; the design is in `Wireloom12Design.md`. On iPhone, iPad and Mac unless it says otherwise:

1. **Updating over 1.1.** No dot on Stories or Coverage Gaps, no notification about stories that already exist, no badge.
2. **The dot.** A new story lights the tab's (the sidebar row's) dot; being at the top of the list clears it; the three choices in Settings > Stories.
3. **Rows.** No unread dot, opened stories dimmed, scrolling marks nothing, opening marks the story read. iOS: the "new since your last visit" line and the "N new stories" capsule. Mac: the leading dot on new stories.
4. **Filter.** Hide Opened and Saved with the others, the Filtered by line (a bar on the Mac), the empty screens.
5. **Save.** From the article's toolbar, a row's swipe (iOS) and context menu; the Story saved message (iOS); Notify Me of Updates; the bookmark and the Updated tag; Starred shows the saved story's article and unstarring it there unsaves.
6. **Notifications.** One per kind at once, the rest combined after the cooldown; quiet while the app is open; tapping one opens its story; the Morning Digest; a feed that always notifies.
7. **The bell.** The list (a popover on the Mac), unseen dots, a combined row opening to its stories; the app icon's badge is the unseen count.
8. **Settings > Notifications** on each platform, and with notifications turned off for Wireloom in the system.
9. **Mac from 1.1.** Settings > Topics and its editor, a topic under an article opening it, Follow Topics in the introduction.
10. **Feeds.** Unread counts, Mark All as Read and the Mark as Read setting as before, with When Opened the default.

## Wireloom 1.1: not started

On `wireloom-alpha`. Written without a compiler for the app; the design is in `Wireloom11Design.md`. On iPhone and iPad:

1. **Updating over 1.0.1.** No introduction, stories as they were, and Stories and Coverage Gaps unfiltered.
2. **Introduction** (delete the app first): five pages in one frame, no swipe to close, Back and the edge swipe go back a page, quitting halfway resumes on the same page, Skip only on Choose Your Sources and Follow Topics.
3. **Settings**: every row opens its screen and each setting still takes effect; the panels' settings links open AI Summaries and Coverage Gaps.
4. **Bars**: Settings at the top left of Stories, Coverage Gaps, Feeds and Search; Your Feeds by Lean at the top of the Coverage Gaps list.
5. **Filter** on Stories and Coverage Gaps: Today, Unread and Followed Topics in any combination, the Filtered by line and Clear, the two empty screens, the badge unchanged.
6. **Topics**: follow and unfollow, make, edit, duplicate and delete a topic, the count of matching stories while editing.
7. **Topics on an article**: the chips above Coverage, in light and dark, and a tap opens the topic.
8. **Topic sync** on two devices with the iCloud account added: follows and your own topics appear on the other device; a deleted topic stays deleted.
9. **Story grouping** over a few days of real feeds: fewer wrong groupings, and briefings no longer join unrelated stories.
10. **Mac**: launches, the introduction and Settings as before, an article shows its Topics line.

## Decisions still open

Design and behaviour:

- After a relaunch, Stories shows the row's own article, not the other source that was being read.
- Outside Stories, choosing another source in Coverage still moves to that source's feed.
- The default Claude model is Opus 5.5. Haiku 5.5 is about 40 times cheaper.
- With Claude, a refused request may be retried by the API on another model.
- The wording of the introduction, the summary notices and the error messages, and the prompt sent to the model.
- The Top Stories widget's design and ranking, and the iOS lean picker and Feed Lean Labels screen, once seen on iOS.

For the owner only:

- Distribution channel (all of them need a paid Apple Developer Program membership), and the version number, still upstream's 7.4.
- Whether the repository is moving from `friedITguy/Wireloom`. The Help links, the user agent and the privacy policy link point there.
- GitHub Discussions and GitHub Actions: on or off.
- The two upstream Help items: "How to Support NetNewsWire" and "Add NetNewsWire News Feed".
- Confirming the exact wording of the Scott Pelley quote on the About screen against its source.
- Copying the licence texts of FMDB, Sparkle, Zip, PLCrashReporter and Tidemark into `Licenses.md`.
- Reading `README.md`, `UserGuide.md`, `privacypolicy.markdown` and the release notes, which carry the project's name.

See `KnownIssues.md` for limits that are known and accepted.
