# The reading model: new, opened and saved stories

Wireloom 1.2 replaces unread counts in Stories and Coverage Gaps with *new* stories, marks a story read only when it is opened, and lets the reader save stories. The design is `Wireloom12Design.md`, sections 1, 3 and 5. This note is how it is built. Feeds is unchanged: unread counts, the unread dot, Mark All as Read and the Mark as Read setting all still apply there.

Status, 21 December 2026: the engine is written; the screens (dot, dimmed rows, the line, the capsule, Save) are not. Saved stories sync through iCloud key-value storage (Sync, below). StoryKit's part is unit tested on Linux. The app-side code was written without a compiler and has not been built or run.

## Where the code is

| What | Where |
|---|---|
| New stories, the line, the count, the dot's scopes (rules) | `Modules/StoryKit/Sources/StoryKit/StoryListNewness.swift` |
| Saved stories (rules and the stored records) | `Modules/StoryKit/Sources/StoryKit/SavedStoriesState.swift` |
| Saved stories' synced records, matching, the store's layout | `SavedStorySyncRecord.swift`, `SavedStoryKeyValueFormat.swift`, `KeyValueStoreBudget.swift` (StoryKit) |
| The Saved filter option | `Modules/StoryKit/Sources/StoryKit/StoryListFilter.swift` |
| `StoryListVisits` (main actor): entry times, markers, visits | `Shared/Stories/Reading/StoryListVisits.swift` |
| `StoryCoordinator.isOpened(_:)`, `StoryOpenedState` | `Shared/Stories/Reading/StoryOpenedState.swift` |
| `SavedStories` (main actor): saves and their sync | `Shared/Stories/Reading/SavedStories.swift`, `SavedStoriesCloudStore.swift` |
| The one listener to iCloud key-value storage, shared with topics | `Shared/Stories/CloudKeyValueStore.swift` |
| `StorySettings.storyDotScope`, the notifications, the dot hook, the JSON files | `Shared/Stories/Reading/StoryReadingSettings.swift` |
| Saved stories kept whatever their age | `Modules/StoriesDatabase/Sources/StoriesDatabase/StoryProcessor.swift` (retained stories) |
| Tests | `Modules/StoryKit/Tests/StoryKitTests/ReadingModelTests.swift`, `SavedStorySyncTests.swift`, `StoriesDatabaseTests/StoryProcessorTests.swift` |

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

`SavedStories.shared` (main actor, `@Observable`) keeps the saves in `SavedStories.json` in the data folder (`SavedStoriesState`, version 2; a version 1 file from a 1.2 alpha is read, its star fields ignored). The file is the source of truth for the screens. It holds:

- per saved story, by story ID (`SavedStoryRecord`): the synced records it stands for (`saveIDs`); Notify Me of Updates; the sources seen when the reader last opened it (`seenSourceIDs`), and when each source was first seen in it on this device (`sourceFirstSeenAt`); every article seen in it (`articleKeys`), so the save can find the story again;
- the synced records, by save ID (`syncRecords`, below), saves and tombstones, including those no story here stands for yet;
- what sync remembers about the iCloud account (`accountChangeCutoff`, `hasSyncedWithAccount`), as for topics.

A star is only a star. Saving stars nothing, unsaving unstars nothing, and no star, made here or arriving by sync, saves or unsaves a story. The Starred list is unaffected by saves.

### When the lead article changes

The save stays with the story.

### When stories merge or split

On every change of the stories, a save whose story no longer exists moves to the story that now holds its articles; two saves that end on one story become one (the earlier save date, every synced record, Notify on if either had it, sources seen by both). A save whose articles are in no story is kept as it is, in case the story comes back. The synced records are not rewritten: one save here keeps the same record whatever its story becomes. When a story splits, the part that keeps the save is the one with its story ID, or else the first of its articles found; the other part is saved too if it holds one of the record's anchors (see Matching).

### Kept whatever their age

`StoryProcessor` takes the saved story IDs (`retainedStoryIDs`, at creation and whenever saves change through `StoryCoordinator.savedStoryIDsDidChange()`). Retained stories are never deleted for age, at launch or by `prune`: they stay archived with their members and summaries. An unsaved story past 30 days goes at the next prune.

A saved story keeps its articles too. The accounts' article cleanup leaves the articles of saved stories alone (protected articles, below), so their members never leave them for age.

**Protected articles.** `Account.setProtectedArticleIDs(_:)` (and `ArticlesDatabase.setProtectedArticleIDs(_:)` under it) gives an account the article IDs its cleanup must keep; the modules know nothing of stories. `SavedStories` passes every saved story's articles on this device (`SavedStoriesState.protectedArticleIDsByAccountID`: every article ever seen in it, by account) whenever that changes: a save, an unsave (which releases them to normal cleanup), or a saved story gaining articles. The deletions this stops:

| Account | Deletion | Where |
|---|---|---|
| On My Mac / On My iPhone, iCloud | At each feed update, an unstarred article no longer in the feed, arrived over 30 days ago | `ArticlesTable.update(_:_:_:now:_:)`, `deleteOlder` |
| iCloud | An article whose status record another device deleted from iCloud (its own feed cleanup above, or the CloudKit stats window's stale-record cleanup) | `CloudKitArticlesZoneDelegate` → `Account.delete(articleIDs:)` |
| Sync services | At launch, an unstarred read article arrived over 90 days ago | `ArticlesTable.deleteOldArticles(now:)` |

Because a protected article is not deleted here, no deletion of it is sent to iCloud either. With some articles protected, the launch cleanup of a sync service fetches the candidates, leaves out the protected ones and deletes the rest in batches of 500; with none it runs the same single statement as before. Nothing else changes for articles that are not protected.

**Ordering at launch.** Each account's cleanup at launch runs on the main queue just after the account is made. So the app delegates call `SavedStories.protectArticlesFromCleanup()` before `AccountManager.shared` is started. That sets `Account.protectedArticleIDsProvider`, which reads `SavedStories.json` (no stories needed). Each account asks it when it is made and again just before its launch cleanup, and an account added later asks it too.

What can still take a saved story's articles:

- **Unsubscribing** from a feed: its articles are deleted with it, protected or not (`deleteArticlesNotInSubscribedToFeedIDs`), and the story loses those members. A saved story whose articles are all gone is deleted and drops out of the Saved list; its save is kept in case the story comes back.
- **Another device**: protection is per device. A story saved from another device keeps only the articles this device has; a device that never had them (not fetched, already expired, a feed it does not have) shows nothing until they arrive. In an iCloud account, CloudKit keeps article content only for starred articles (`CloudKitArticlesZone`: only starred content records are kept), so a saved story's articles exist only in the local databases of the devices that have them, which is enough.
- A sync service that reports an article deleted removes its status here (`deleteStatuses`), not the article.

On iCloud, another device's deletion is skipped here, so the article stays on this device while it is gone from iCloud; nothing is sent back for it.

### Lists

- `savedStories`: every saved story the database holds, newest activity first, whatever its age or number of sources.
- **Saved filter option** (`StoryListFilter.saved`, stored with Today and Followed Topics): in Stories, the saved stories passing the other options; in Coverage Gaps, the saved stories with a listed gap. Other options and lists leave out stories past the 30-day retention, which are only there because they are saved (`StoryRetention`).
- The timelines refetch on `SavedStoriesDidChange` while Saved is on (iOS `SceneCoordinator.handleSavedStoriesDidChange`, Mac `handleStoryListFilterInputsDidChange`). `StoryListVisitsDidChange` changes no list's contents, only how rows look, so it refetches nothing.

### Updates

`hasUpdate(_:)` is true when the story is saved and has a source not in `seenSourceIDs`. Opening the story (reading its lead article anywhere, or the screens calling `markUpdateSeen(_:)`) makes its sources seen. `newSourceNames(since:in:)` names the sources first seen after a date, in the order they arrived, for the notifications engine's wording.

## Sync

Saved stories reach the reader's other devices through iCloud key-value storage (`NSUbiquitousKeyValueStore`), the store topics use (`Topics.md`, Sync), on the same terms: only while Wireloom has an iCloud account (`AccountManager.shared.hasiCloudAccount`: **Use iCloud** in the introduction, or an iCloud account added in Settings). Without one the store is neither read nor written. Sync starts when the account is added (`UserDidAddAccount`) and stops when it is deleted (`UserDidDeleteAccount`), without a relaunch. Nothing is shown; with iCloud signed out or the store unavailable, everything stays on the device.

Not synced: Notify Me of Updates (a story saved from another device has it off), the sources seen, the notification list and its settings.

### What identifies a save

Story IDs are made by each device's own grouping, so a save cannot be sent as a story ID. A save names its story's articles instead: its **anchors**, at most 3, taken when it is saved: the article the row shows (the lead), then the newest article of each other source, then the newest others. Each anchor is the feed's URL (a story member's `feedID`, `StoryCoordinator.sourceID(for:)`), the article ID, the title (at most 80 characters) and the date (whole seconds).

Article IDs are the same on two devices when they get the feed the same way:

- **On My iPhone / On My Mac, and iCloud**: the ID is worked out from the feed's URL and the item's unique ID (`Article.calculatedArticleID`, `ParsedItem.articleID`; iCloud articles carry the feed URL and unique ID, `CloudKitArticlesZoneDelegate`), so it is the same on every device subscribed to the same feed URL, whatever the account.
- **A sync service** (Feedbin, Feedly, NewsBlur, Miniflux, Reader API): the ID is the service's entry ID (`syncServiceID`), the same on every device signed in to that service account, and different from the ID a local or iCloud account gives the same item.
- Account IDs differ between devices and are never used.

So anchors are matched by feed URL and article ID, and, only when none matches that way, by feed URL and title with dates at most 3 days apart (`SavedStoryIndex`; the title lowercased, accents and spacing folded, the first 60 characters, at least 16), for a device that gets the feed through another kind of account.

The save ID is 32 hexadecimal digits worked out from the first anchor's feed URL and article ID, so saving the same story again, here or on a device with the same lead, uses the same record.

### Keys and records

| Key | Value |
|---|---|
| `saved.<save ID>` | JSON record of one save, e.g. `saved.3f2a9c…` (38 bytes) |

```json
"saved.3f2a9c…": { "version": 1, "modified": 1800000000.123, "savedAt": 1800000000,
  "anchors": [ { "source": "https://example.com/feed", "article": "9b1c…", "title": "Storm floods the coast", "date": 1799990000 } ] }
"saved.77d0e1…": { "version": 1, "modified": 1800000500.456, "deleted": true }
```

One key per save, so two devices saving different stories never write the same key, and a change writes one small value (about 250 to 900 bytes; at most about 2 KB, with feed URLs up to 400 bytes and article IDs up to 200; longer ones are not used as anchors). The records use the topic records' machinery (`TopicSyncRecord`, `TopicSyncJSON`, `TopicSyncState.nextModifiedTime` and its merge), reused rather than copied: the same guarantees, one implementation.

- `modified` as for topics: now, in milliseconds, but always after the record it replaces.
- Unsaving writes a tombstone for every live record of the story: those it stands for, and any other whose anchors are in it. Tombstones are kept for 90 days, then removed from the file and the store. A tombstone is not written to the store for a save the store never had.
- Unknown fields are kept, also when the record is rewritten; a record with a higher `version` is kept, merged and synced, but saves nothing here. Malformed records and values are ignored.

### Matching

On every change of the stories (`StoriesDidChange`, through `StoryCoordinator`) and after every merge from iCloud, `SavedStoriesState.update(lookup:now:)`:

- saves every story here that holds an anchor of a live record, with Notify Me of Updates off and its current sources seen (no Updated tag for what it already had). When the anchors are in two stories here (grouped apart), both are saved;
- removes a save here when all its records have become tombstones;
- leaves a live record whose anchors are in no story here (not fetched yet, already expired here, a feed this device does not have) as it is: **pending**. It is matched when its articles arrive, synced onward untouched, and never removed by a device that cannot match it. Pending saves are not listed;
- gives a save from a 1.2 alpha file, which has no record, one when its story is found.

Unsaving a story here that shares a record with another saved story here (its articles were split between two stories) keeps the other saved, under a new record of its own.

A change that alters the saved set does what a local change does: saves the file, raises `revision`, posts `SavedStoriesDidChange` (lists refetch, rows redraw), and passes the saved story IDs to the processor (`StoryCoordinator.savedStoryIDsDidChange()`), so the retention exemption follows.

### Merging

For each save ID, the record with the later `modified` wins; on a tie a newer format, then a tombstone, then the content byte by byte (`TopicSyncRecord.wins(over:)`). Commutative, associative and idempotent (tested on random sets). An unsave wins over an older save; a save made after the unsave brings it back. Two devices saving the same story with different leads make two records; both save it, and unsaving it anywhere removes both.

### Limits

The store is shared with topics: 1 MB in all, 1,024 keys. Saved stories may take at most 300 KB and 500 keys of it, tombstones included (`SavedStoryKeyValueFormat.shareLimits`), so topics always have the rest; topics have no share of their own and take what is free. Both planners count the whole store through `KeyValueStoreBudget` (each sees the other's keys as used), so together they stay within the limits. Before writing, `SavedStoryKeyValueFormat.plan` writes the newest records first and leaves out what does not fit: the oldest saves then stay on this device only, and are logged. A rewrite that grows nothing is always written. Records another device put in the store are never removed (only tombstones past 90 days). If iCloud reports the quota exceeded, nothing more is written until the next launch.

### When

- At launch the file is read. Sync starts in `SavedStories.start()` (with the story pipeline, after the accounts are loaded) if there is an iCloud account: ask iCloud for changes, merge the store into the file, apply, then write to the store what it lacks. Saves made while signed out, or before the iCloud account was added, are sent then.
- On every local save or unsave: save the file, then write the changed records.
- **One listener.** `CloudKeyValueStore` is the only observer of `NSUbiquitousKeyValueStore.didChangeExternallyNotification`. Topics and saved stories register with it while they sync and are each told of every change once; a server change that touched only the other's keys is skipped after noting that data arrived. Asking iCloud for changes (`synchronize()`) is coalesced, so both starting together ask once.

### Account change

Exactly as for topics (`Topics.md`, Account change), with the state in `SavedStories.json`: when the iCloud account changes (`NSUbiquitousKeyValueStoreAccountChange`), or Wireloom's iCloud account is deleted, what is on the device stays and is still shown; if the device had received data from an account, records last changed before the change are not sent to the next account (`accountChangeCutoff`), only later changes; the new account's records are merged in.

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

- Mark Above as Read and Mark Below as Read still work in the story lists.
