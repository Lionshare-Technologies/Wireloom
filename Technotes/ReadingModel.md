# The reading model: new, opened and saved stories

Wireloom 1.2 replaces unread counts in Stories and Coverage Gaps with *new* stories, marks a story read only when it is opened, and lets the reader save stories. The design is `Wireloom12Design.md`, sections 1, 3 and 5. This note is how it is built. Feeds is unchanged: unread counts, the unread dot, Mark All as Read and the Mark as Read setting all still apply there.

Status, 21 December 2026: the engine is written; the screens (dot, dimmed rows, the line, the capsule, Save) are not. StoryKit's part is unit tested on Linux. The app-side code was written without a compiler and has not been built or run.

## Where the code is

| What | Where |
|---|---|
| New stories, the line, the count, the dot's scopes (rules) | `Modules/StoryKit/Sources/StoryKit/StoryListNewness.swift` |
| Saved stories (rules and the stored records) | `Modules/StoryKit/Sources/StoryKit/SavedStoriesState.swift` |
| The Saved filter option | `Modules/StoryKit/Sources/StoryKit/StoryListFilter.swift` |
| `StoryListVisits` (main actor): entry times, markers, visits | `Shared/Stories/Reading/StoryListVisits.swift` |
| `StoryCoordinator.isOpened(_:)`, `StoryOpenedState` | `Shared/Stories/Reading/StoryOpenedState.swift` |
| `SavedStories` (main actor): saves and stars | `Shared/Stories/Reading/SavedStories.swift` |
| `StorySettings.storyDotScope`, the notifications, the dot hook, the JSON files | `Shared/Stories/Reading/StoryReadingSettings.swift` |
| Saved stories kept whatever their age | `Modules/StoriesDatabase/Sources/StoriesDatabase/StoryProcessor.swift` (retained stories) |
| Tests | `Modules/StoryKit/Tests/StoryKitTests/ReadingModelTests.swift`, `StoriesDatabaseTests/StoryProcessorTests.swift` |

## What "new" means

A story is **new for a list** when it first entered that list after the list's marker, and the reader has not opened it.

- **Entering a list.** Stories lists stories with two or more sources, so a story enters Stories when it gains its second source. A story enters Coverage Gaps when its gap is first listed. A story that is already in a list and gains another source does not enter it again, so it is not new. A story that leaves a list and comes back (a gap that closes and opens again, Coverage Gaps locked and unlocked) keeps its first time: it is not new again.
- **Merged stories.** Stories merge as they converge. A story that enters a list by taking over stories that were in it takes the earliest of their times (`StoryListEntries.record`, the predecessors are the stories its articles were in before).
- **Opened stories are never new**, even if they entered after the marker (read in Feeds, or on another device).
- **The list's filter.** The new stories a list reports (`newStoryIDs`) are those it shows with its filter (Today, Followed Topics, Saved). Hide Opened changes nothing, since opened stories are never new.

### Where entry times are stored

`StoryListEntries.json` in the data folder, next to `Stories.sqlite3`: per list (`stories`, `coverageGaps`), story ID to the date it entered (`StoryListEntriesFile`, version 1). It is per device and is not synced.

- Written by `StoryListVisits.storiesDidChange()`, which `StoryCoordinator` calls each time it posts `StoriesDidChange` (stories, labels, gap rules or a gap's hold changed), just before posting. Each call goes over both lists once: a dictionary lookup per listed story, plus, when the snapshot changed, dropping the times of stories that no longer exist. The file is saved two seconds after a change.
- Nothing reads the file per question: the answers are worked out once per change (below) and kept.

Why a file and not a column in the stories database: entry times belong to lists, not to stories (a story has one time for Stories and another for Coverage Gaps), Coverage Gaps membership is worked out on the main actor from labels and settings the database does not know, and the file is small (about 60 bytes a story, a few hundred KB at most) and is read once at launch.

### Markers and visits

Each list has a **marker** in UserDefaults (`storyListMarker.stories`, `storyListMarker.coverageGaps`), per device.

- The screens call `listDidShowTop(kind)` when the list is on screen, scrolled to its top, and `listDidLeaveTop(kind)` when the reader scrolls away or leaves. While the list is at its top and the app is active, the marker is moved to now: when it gets to the top, when stories arrive while it is there, and when the app becomes active with it there.
- A **visit** starts when the screens call `listDidAppear(kind)` (the list is shown, the tab chosen, the row selected). The marker at that moment is the visit's baseline:
  - `newStoryIDs(in:)` are the stories new since the baseline, for the whole visit, so rows keep their "new" look after the marker moves; stories that arrive during the visit join them.
  - `boundaryStoryID(in:)` is the story the "New since your last visit" line goes above. It is fixed when the visit starts: the first seen story after the last new one, so that every new story is above the line and only seen stories below it (a seen story that gained an article can sort above new ones; it stays above the line). Nil when the list then had no new story or nothing seen below them, so the line goes when the list is next opened with nothing new. If the screens show a filtered or hidden list where that story is not shown, they show no line.
  - `pendingNewCount(in:)` counts stories that arrived since the list was last at its top during the visit (or since the visit started), for the "N new stories" capsule. Zero while at the top.
- Becoming active again does not start a visit by itself: the screens decide, by calling `listDidAppear`.

### The dot

`hasNewStories(in:)` drives the tab dot (iOS) and the sidebar row dot (Mac). It uses the live marker, so it clears as soon as the reader is at the top of the list. `StorySettings.storyDotScope` (UserDefaults `storyDotScope`, one setting for both lists):

- **The Current Filter** (default): only new stories the list shows with its filter. Changing the filter, following or unfollowing a topic, saving or unsaving a story, and the day changing (Today) take effect at once.
- **Followed Topics**: new stories with a followed topic, whatever the list's filter.
- **All Stories**: every new story in the list.

The hook for the screens is `SmartFeedsController.newStoriesDot(for:)`: true or false for the two story smart feeds, nil for anything else.

`StoryListVisits` works out every answer for both lists at once, when something they depend on changed (stories, statuses, saves, filters, topics, the scope, a visit), and keeps them; questions are dictionary reads. It posts `StoryListVisitsDidChange` when an answer changed (at once for the scope and visits; coalesced for the rest). It is `@Observable`: SwiftUI views that ask it anything follow `changeCount`.

### First launch after 1.1

There is no `StoryListEntries.json`. The first time the stored stories have been restored (`StoryCoordinator.hasRestoredSnapshot`), every story then in each list is recorded as entered at `distantPast`, and there are no markers. So nothing is new, no dot and no line show, until stories arrive. On a fresh install the stored stories are empty, so the first stories found are new. If the file is lost or cannot be read (it is moved aside as `StoryListEntries-unreadable.json`), the same happens again.

## Opened

A story is **opened** when its lead article is read. The lead article is the one its row shows, `StoryFeedKind.leadMember(of:activeAccountIDs:)`: the story's newest article in an active account. So a story that gains a newer article has a new, unread lead, and is no longer opened (its row stops being dimmed) though it is not new.

`StoryCoordinator.isOpened(_:)` asks `StoryOpenedState`, which keeps each active account's unread article IDs in memory: read at start, changed article by article on `StatusesDidChange` with the read key, and read again when articles arrive, statuses are created, or accounts change. One set lookup a story, kept per story until the snapshot or the statuses change. Until the first read after launch, nothing is opened.

**Marking read.** Opening a row in Stories or Coverage Gaps marks every article of its story read (`StoryReadMarking`), whatever the Mark as Read setting, on both platforms. Being shown in the list marks nothing there, whatever the setting ("When opened or shown in the Timeline" applies only outside these lists). Mark All as Read, ⌘K and Mark All as Read and Go to Next Unread do nothing in them: the commands are declined (iOS `canPerformAction`, Mac validation) and do nothing if reached. The Mark as Read setting's default is now When Opened (`.selection`), as a registered default, so a stored choice is kept.

**Hide Opened** is the former Unread filter option: `StoryListFilter.unread`, same raw value, applied by the list's hide-read state as before. A story smart feed lists its lead articles, so hiding read rows hides opened stories.

**No unread counts.** The two story smart feeds' `fetchUnreadCount` is 0, so `SmartFeed.unreadCount`, the iOS tab badges (`SceneRouter.updateBadges` sets none), the iPad sidebar, the Mac sidebar (whose selected row took its count from the timeline: `SidebarViewController.unreadCountFor` now gives 0 for these two), the iOS timeline's "N Unread" subtitle and the Mac window subtitle show nothing. The Badge Count setting is gone (setting, AppDefaults key, notification, both settings screens); the app icon and Dock badge are no longer set from unread counts. The notifications engine sets them from `StoryNotificationCenter.shared.unseenCount` (hooks: `updateBadge()` in the iOS app delegate, `updateDockBadge()` in the Mac one).

## Saved stories

`SavedStories.shared` (main actor, `@Observable`) keeps the saves in `SavedStories.json` in the data folder (`SavedStoriesState`, version 1). A save belongs to the story, by story ID, with:

- the articles whose star stands for it (`starredArticleKeys`), and those of them starred *for* the save (`articleKeysStarredForSave`);
- Notify Me of Updates;
- the sources seen when the reader last opened it (`seenSourceIDs`), and when each source was first seen in it on this device (`sourceFirstSeenAt`);
- every article seen in it (`articleKeys`), so the save can find the story again.

### Stars

Saves reach the reader's other devices as stars, through the account; nothing uses iCloud directly.

- **Saving** stars the story's lead article (`markArticleIDs`, the normal account path, so it syncs). If that article was already starred it is recorded but not counted as starred for the save.
- **Unsaving** unstars the articles starred for the save, and no others.
- **A star arriving by sync** (`StatusesDidChange` with `isFromSyncService`) on an article of a story with two or more sources saves that story here; the star counts as made for the save, so unsaving here unstars it and the other device follows. A star whose article is in no such story yet (stars often sync before their articles arrive) waits for a week, in memory, and is matched whenever stories change.
- **Unstarring** any of a save's starred articles, anywhere (here, in Starred, or on another device), unsaves the story and unstars its other starred-for-save articles.
- Starring an article locally in Feeds saves nothing.

### When the lead article changes

The save stays with the story. Its star stays on the article that was starred; the new lead is not starred. The Starred list therefore shows the article that was the lead when the story was saved.

### When stories merge

On every change, a save whose story no longer exists moves to the story that now holds its articles; two saves that end on one story become one (the earlier save date, every star, Notify on if either had it, sources seen by both). A save whose articles are in no story is kept as it is, in case the story comes back.

### Kept whatever their age

`StoryProcessor` takes the saved story IDs (`retainedStoryIDs`, at creation and whenever saves change through `StoryCoordinator.savedStoryIDsDidChange()`). Retained stories are never deleted for age, at launch or by `prune`: they stay archived with their members and summaries. An unsaved story past 30 days goes at the next prune.

A story's members still leave it when their articles are deleted (an article dropped from its feed in a local account, a read article over 90 days old in a synced one). The starred article is kept by the account forever, so a saved story always keeps at least that.

### Lists

- `savedStories`: every saved story the database holds, newest activity first, whatever its age or number of sources.
- **Saved filter option** (`StoryListFilter.saved`, stored with Today and Followed Topics): in Stories, the saved stories passing the other options; in Coverage Gaps, the saved stories with a listed gap. Other options and lists leave out stories past the 30-day retention, which are only there because they are saved (`StoryRetention`).
- The timelines refetch on `SavedStoriesDidChange` while Saved is on (iOS `SceneCoordinator.handleSavedStoriesDidChange`, Mac `handleStoryListFilterInputsDidChange`). `StoryListVisitsDidChange` changes no list's contents, only how rows look, so it refetches nothing.

### Updates

`hasUpdate(_:)` is true when the story is saved and has a source not in `seenSourceIDs`. Opening the story (reading its lead article anywhere, or the screens calling `markUpdateSeen(_:)`) makes its sources seen. `newSourceNames(since:in:)` names the sources first seen after a date, in the order they arrived, for the notifications engine's wording.

## The Mac

The Mac's main window shows the model in its own forms (`Wireloom12Design.md`, section 6). The code is in `Mac/Stories` unless noted. It was written without a compiler and has not been built or run.

| What | Where |
|---|---|
| The sidebar dot | `UnreadCountView.showsNewStoriesDot`, `SidebarCell`, `SidebarViewController.configureUnreadCount` |
| Visits | `TimelineViewController+StoryListVisits.swift` |
| Row marks: new, opened, saved, Updated | `TimelineStoryRow.swift`, `TimelineTableCellView`, `TimelineColumnCellViews.swift` |
| The filter menu and its commands | `MainWindowController+StoryListFilter.swift` |
| The Filtered-by bar, the filter's empty screens | `TimelineViewController+StoryFilterBar.swift`, `TimelineViewController+CoverageGaps.swift` |
| Save | `MainWindowController+StorySaving.swift` |
| The Notifications item and popover | `MainWindowController+StoryNotifications.swift`, `NotificationsPopoverController.swift` |
| The main menu's commands | `StoryMainMenuItems.swift` |
| Words | `MacStoryListStrings.swift`, with the shared `StoryListFilterStrings` and `StorySavingStrings` |

### Sidebar

The Stories and Coverage Gaps rows show an 8 point accent dot where the unread count sits while `SmartFeedsController.newStoriesDot(for:)` is true (white on a selected row), and nothing otherwise. The rows follow `StoryListVisitsDidChange`. VoiceOver reads the value "New stories".

### Visits

`TimelineViewController.updateStoryListVisit()` is called when the list changes, appears, scrolls, and when the window or the app gains or loses focus, and tells `StoryListVisits` what changed:

- `listDidAppear` when a story list is shown: its sidebar row is selected, it comes back from search results, or the app becomes active again with it showing. Coming back to the app is a new visit, so the rows marked new are those that arrived since the reader last had the list in front of them; the visit is ended before anything is reported, so its baseline is the marker as the last look left it.
- `listDidShowTop` while the app is active, the window is key and on screen, and the list is scrolled to its top (the clip view's origin is at minus the scroll view's top inset).
- `listDidLeaveTop` when the reader scrolls away, selects another sidebar item, the list gives way to search results, or the window stops being key.

There is no "New since your last visit" line and no new-stories capsule on the Mac.

### Rows

`TimelineCellData.storyRow` (`TimelineStoryRowState`: new, opened, saved, has an update) is set for every row of the two lists and is nil elsewhere.

- **Opened** stories are dimmed by the path Fade Read Articles uses (`applyReadFading`), always, whatever that setting. The row's article is the story's lead article, so its read status says it at once; `StoryCoordinator.isOpened` is asked too.
- **The leading dot** shows for a story in `newStoryIDs`. The star is never shown in that slot in these lists.
- **Saved**: a small filled bookmark in the accent colour at the row's trailing bottom corner. It is drawn in the row's bottom padding, where none of the row's layouts puts anything, so no text gives way to it.
- **Updated**: the tag sits on the date's line, directly before the date, and the coverage line ends before it. It is left out when the coverage line would keep less than 64 points. Its text is no larger than the date's.
- Row heights are unchanged: the marks are placed after the row is laid out (`TimelineCellLayout.addingStoryMarks`).
- **Column layout**: the unread column's dot marks new stories and the star column shows the saved bookmark. There is no Updated tag there: a row is one line of columns and none has room for it.
- Rows are redrawn in place on `StoryListVisitsDidChange`, `SavedStoriesDidChange` and status changes.
- Selecting a row calls `SavedStories.markUpdateSeen`, so a saved story whose lead article was already read loses its tag when opened.
- A row's contextual menu has Save Story (or Remove from Saved) and Notify Me of Updates where other lists have Mark as Starred.

### Filter

While Stories or Coverage Gaps is showing, the toolbar's read filter item opens a menu instead of toggling: Today, Hide Opened, Followed Topics, Saved, then Choose Topics…, which opens Settings on Topics. Its symbol is filled while any option is on. The filter button above the list (standard layout) does the same. The item stays the same toolbar item (`toggleReadArticlesFilter`), so saved toolbar arrangements keep it; its action opens the menu when a button sent it and a story list is showing. Hide Read Articles in the View menu (⇧⌘H) still toggles the hide-read state, which is Hide Opened.

The View menu has the same commands in a submenu, Filter Stories, after Hide Read Articles. They are enabled only while a story list is showing.

**The Filtered-by bar.** While an option is on, a 28 point bar sits above the list: "Filtered by Today and Saved" with the names emphasised, and Clear. It is a sibling of the list's scroll view in the timeline's container, pinned to the scroll view's top, and the scroll view's top content inset makes room for it: the way the Coverage Gaps tip is put there. `CoverageGapsTipController` owns the inset for both; with both showing the tip sits under the bar. The bar is not shown over the locked screen or the fewer-than-two-feeds screen.

**Empty states.** As on iPhone and iPad: the locked screen and the fewer-than-two-feeds screen first, then `StoryFilterEmptyScreen` when the list is empty and an option is on, then "No Stories" and "No Coverage Gaps".

### Save

While the article showing was opened from Stories or Coverage Gaps and belongs to a story, the toolbar's Star item is Save: a bookmark, filled when saved. A click saves or unsaves. Holding the button down, or a secondary click, opens its menu: Saved, Notify Me of Updates (enabled while saved), then Star This Article or Unstar This Article, which acts on the article showing. In Text Only mode and the overflow menu the item is that menu. Elsewhere the item is Star as before.

The Article menu keeps Mark as Starred and has Save Story (Remove from Saved for a saved story) and Notify Me of Updates after it.

### Notifications

A toolbar item with a bell, in the default toolbar after the filter item, and added there once to a toolbar arranged before it existed. A red dot, 7 points across, sits at the bell's top right while `StoryNotificationCenter.unseenCount` is above zero. It opens a popover, 360 by 480 points, with `StoryNotificationsListView` and a bar under it with Notification Settings…. Choosing a story closes the popover and opens the story (`MainWindowController.open`). The window sets `StoryNotificationCenter.openNotificationsList` to show the popover at a notification's row. View > Notifications does the same as the item.

### Mark All as Read

Disabled in the two lists, in the toolbar and in the menu: both validate through `TimelineViewController.canMarkAllAsRead()`.

## Not done

- The screens: the dot, dimmed rows, the new-row indicator (Mac), the line and the capsule (iOS), Save, Notify Me of Updates, the Updated tag, the filter menu's Hide Opened and Saved, the scope setting.
- Mark Above as Read and Mark Below as Read still work in the story lists.
