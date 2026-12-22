# Topics

A topic is a word or phrase that stands for a set of keywords. An article whose title and text contain enough of the keywords is assigned the topic. An article can have any number of topics, and a story has every topic of every one of its articles. The reader follows as many topics as they like, and the Stories list can be filtered to stories with a followed topic.

Wireloom ships built-in topics, which the reader can follow but not change or delete. The reader can also make their own.

Status, 20 December 2026: the matching, the catalog, storage, iCloud sync, assignments, the list filter's logic and the iPhone and iPad screens are written. StoryKit's part is unit tested on Linux. The app-side code was written without a compiler and has not been built or run.

## Where the code is

| What | Where |
|---|---|
| `Topic`, `TopicMatcher`, the text rules | `Modules/StoryKit/Sources/StoryKit/Topic.swift`, `TopicMatcher.swift`, `TopicText.swift` |
| Story and article assignments | `Modules/StoryKit/Sources/StoryKit/StoryTopicAssignments.swift` |
| The catalog format and its checks | `Modules/StoryKit/Sources/StoryKit/TopicCatalog.swift` |
| The list filter's options and logic | `Modules/StoryKit/Sources/StoryKit/StoryListFilter.swift` |
| The built-in catalog | `Shared/Stories/Topics/TopicCatalog.json` |
| `TopicStore` (main actor) | `Shared/Stories/Topics/TopicStore.swift` |
| Saved custom topics and follows | `Shared/Stories/Topics/TopicUserData.swift` |
| Sync records, merge, the file format | `Modules/StoryKit/Sources/StoryKit/TopicSyncRecords.swift`, `TopicSyncState.swift` |
| The key-value store layout and writes | `Modules/StoryKit/Sources/StoryKit/TopicKeyValueFormat.swift` |
| Reading and writing iCloud key-value storage | `Shared/Stories/Topics/TopicCloudStore.swift` |
| The filter settings | `Shared/Stories/Topics/StorySettings+ListFilter.swift` |
| Applying the filter | `Shared/SmartFeeds/StoryFeedDelegates.swift` (`StoryFeedKind.listedStories`) |
| iOS: one filter value for the controls | `iOS/Stories/SceneCoordinator+StoryListFilter.swift` |
| Mac: refetching | `Mac/Stories/TimelineViewController+StoryListFilter.swift` |
| Tests | `Modules/StoryKit/Tests/StoryKitTests/TopicMatcherTests.swift`, `TopicCatalogTests.swift`, `TopicSyncTests.swift` |

## Matching

`TopicMatcher(topics:)` indexes every keyword of every topic by its first word, once. `topicIDs(title:text:)` then reads the article's words once, looking each word up in that index, however many topics there are. On this machine (Linux, release build) 10,000 articles of about 85 words each take 0.44 s against 40 topics of 40 keywords.

### Words

Text and keywords are split into words the same way, so a keyword matches whatever reads the same.

- A word is a run of letters and digits (any script; combining marks stay with their letter). Everything else separates words: spaces, punctuation, hyphens, slashes, line breaks.
- Case and diacritics are ignored: "Élection", "ELECTION" and "election" are the same word. (Except for all-capitals keywords; see below.)
- An apostrophe between letters joins them: "don't" is "dont", "O'Brien" is "obrien".
- A possessive "'s" (straight or curly apostrophe) at the end of a word is dropped: "Fed's" is "Fed", "EU's" is "EU".
- Single letters joined by periods are one word: "U.S." is "US", "U.N." is "UN", "A.I." is "AI".

### Keywords

- A keyword of one word matches that word only, never part of a word. "oil" does not match "boil" or "toil"; "rate" does not match "pirates".
- A keyword of several words (a phrase) matches those words one after the other, whatever separates them. "interest rate" matches "interest-rate" and "interest\nrate", and "interest-rate" matches "interest rate". It does not match "interest in the rate" or "rate interest".
- **Plurals.** The last word of a keyword also matches its regular plural: the word plus "s" ("election" matches "elections"), plus "es" ("tax" matches "taxes"), or, for a word ending in a consonant and "y", "ies" in place of the "y" ("policy" matches "policies"). Only the last word: "supply chain" matches "supply chains", but not "supplies chain". Only a keyword that ends in a letter. A plural keyword does not match its singular: "elections" does not match "election", so keywords are best written in the singular. Irregular plurals ("children", "mice") are not handled; add them as keywords.
- **All-capitals keywords are case-sensitive.** A keyword of 2 to 5 letters and digits, with at least one letter, all of them capitals, matches only text written in capitals: "US" matches "US" and "U.S." but not "us"; "AI" matches "AI" and "A.I." but not "Ai" (a name) or "said" or "air"; "UN" does not match Spanish "un". Such a keyword also matches itself plus a lowercase "s" ("EV" matches "EVs"). The reader who wants any case types the keyword in lowercase ("nasa"). A headline written entirely in capitals ("HELP US") can therefore match such a keyword.
- **Scripts without spaces.** A keyword with Chinese, Japanese, Thai, Lao, Khmer or Myanmar characters is matched as a substring of the text (ignoring spaces and punctuation), since there are no spaces to find words by. "選挙" matches "衆議院選挙の投票".

### Counting

- A topic matches when its score reaches its minimum. Each **distinct** keyword found scores 1, or 2 if it is found in the title. A keyword found many times, or in both title and text, still scores once (2 if in the title).
- Keywords that read the same ("interest rate" and "interest-rate") are one keyword. So is a keyword that is a plural of another in the same topic ("scientists" with "scientist"), since the singular already finds it.
- The minimum is `minimumMatches`, kept between 1 and the number of distinct keywords. A topic with no usable keyword never matches.
- So, with a minimum of 2, one keyword in the headline is enough, or two in the text. With 3, a headline keyword and one more, or three in the text.

Examples, from the tests and the catalog:

| Topic, minimum | Text | Matches? |
|---|---|---|
| Economy ("inflation", "interest rate", "recession"), 2 | Title "Inflation slows" | Yes: title keyword scores 2 |
| same | Text "inflation, inflation and more inflation" | No: one distinct keyword, 1 |
| same | Text "inflation and a recession" | Yes: 2 |
| "court", "judge", "ruling", "lawsuit", 3 | Title "Judge speaks", text "The judge spoke." | No: 2 |
| same | Title "Judge speaks", text "The ruling was clear." | Yes: 3 |
| "US", 1 | "Tell us more" | No |
| "AI", 1 | "New A.I. rules" | Yes |

Where the article's text comes from: the title and the first 400 characters of the body as plain text, exactly what a story member holds (`StoryMemberFactory`). See Assignments for why.

## The built-in catalog

`Shared/Stories/Topics/TopicCatalog.json`, bundled like `SourceCatalog.json` and read with `Bundle.main`:

```json
{
	"version": 1,
	"topics": [
		{ "id": "wl.economy", "name": "Economy", "minimumMatches": 2, "keywords": ["economy", "inflation", "..."] }
	]
}
```

- `id` is `wl.` and a slug, and never changes: follows are saved by ID.
- `name` is the display name, short, in title case.
- `minimumMatches` is 2 for most topics and 3 for broad ones whose keywords are common words (Politics, Business, Technology, Science).
- `keywords`: 25 to 60, written in the singular, specific phrases rather than common single words. Every single-word keyword must be unambiguous in news text, and it is worth checking it in a headline on its own, since a headline keyword alone matches a topic with a minimum of 2.
- Names are neutral and descriptive. Keywords are terms of the subject, not partisan vocabulary, and are not the names of living politicians or of parties.
- The app shows the topics in name order, whatever the order in the file.

To add or change a built-in topic: edit the JSON, raise `version`, and run StoryKit's tests. `TopicCatalogTests` checks that ids and names are unique, that ids start with `wl.`, that every topic has 25 to 60 keywords and a minimum it can reach, that every keyword matches itself, and that no keyword is in more than three topics. It also measures precision and recall on invented sample articles: `Resources/topic-samples.json` (78 articles the catalog was tuned on) and `Resources/topic-samples-heldout.json` (33 written afterwards and not used for tuning), and prints the topics of the clustering fixture headlines for reading through. Add a sample for any wrong match you fix. All sample text is invented.

Removing a built-in topic from the catalog removes it from the app; it is no longer listed as followed. Its follow record is kept (see Sync), so putting the topic back, or a device with a newer catalog that still has it, finds it followed again.

## Storage

- Built-in topics are read from the catalog at launch.
- The reader's topics and follows are saved in `Topics.json` in the app's data folder, next to `Stories.sqlite3` (`TopicUserDataFile`). It holds the same records as iCloud, with their dates and tombstones (StoryKit's `TopicUserData`, version 2), and is written whole after each change. It is what the app shows; iCloud is merged into it. If it cannot be read, it is moved aside as `Topics-unreadable.json` and the app starts with nothing, so a later save does not overwrite it.
- Version 1 of the file (1.1 alphas: custom topics and a list of followed IDs, no dates) is converted when read: every custom topic and follow is dated at that moment, and the file is saved as version 2.
- First run: nothing is followed.
- Custom topic IDs are `user.` and a UUID. A new custom topic is followed at once. Deleting one also stops following it.
- Follows of IDs that are neither built in nor custom are kept, but not shown and not in `followedTopicIDs`: they may be a newer catalog's topic, or a custom topic whose record has not arrived yet. An older version never drops them.
- Topic edits: names are trimmed; a name may not repeat another topic's, ignoring case and diacritics; keywords are trimmed, empty ones dropped, duplicates (ignoring case and diacritics) dropped, the first 100 kept (`maximumKeywordsPerTopic`); the minimum is kept between 1 and the number of keywords.

## Sync

Follows and custom topics are synced between the reader's devices through iCloud key-value storage (`NSUbiquitousKeyValueStore`), only while Wireloom has an iCloud account (`AccountManager.shared.hasiCloudAccount`: **Use iCloud** in the introduction, or an iCloud account added in Settings). Without one, the store is neither read nor written and nothing listens to it: everything stays on the device. There is no switch of its own and nothing is shown: with iCloud signed out, or key-value storage unavailable, everything stays on the device and no error appears.

The store is the one named by `com.apple.developer.ubiquity-kvstore-identifier`, `$(TeamIdentifierPrefix)$(ORGANIZATION_IDENTIFIER).$(APP_NAME)` in both the iOS and the Mac entitlements, so iPhone, iPad and Mac share it. Saved stories use it too, under `saved.` keys (`ReadingModel.md`, Sync); nothing else in the app does.

### Keys

| Key | Value |
|---|---|
| `topics.follows` | JSON object: follow records by topic ID, built in and custom |
| `topics.custom.<id>` | JSON record of one custom topic, e.g. `topics.custom.user.5F0C…` |

All values are UTF-8 JSON as `Data`. One key per custom topic keeps each write small, and two devices editing different topics never write the same key. The follows are small (about 70 bytes a topic), so they share one key.

Limits are 1 MB in all, 1 MB a value, 1,024 keys and 64-byte keys, shared with saved stories. Saved stories may take at most 300 KB and 500 keys (`SavedStoryKeyValueFormat.shareLimits`), so topics always have at least 700 KB and 524 keys; topics have no share of their own and may use whatever is free. Both planners count the whole store with `KeyValueStoreBudget` (StoryKit), each seeing the other's keys as used, so together they stay within the limits. A custom topic ID may be at most 50 bytes, so its key fits (`user.` and a UUID is 41). A custom topic with 100 keywords of about 14 characters is about 1.7 KB, so 400 of them, all followed, take about 700 KB and 401 keys (tested). Before writing, `TopicKeyValueFormat.plan` checks the limits (with a little kept back) and leaves out writes that would break them: the follows first, then custom topics newest first. If iCloud still reports the quota exceeded (`NSUbiquitousKeyValueStoreQuotaViolationChange`), nothing more is written until the next launch; everything stays on the device and is logged.

### Records

```json
"topics.follows": { "wl.economy": { "version": 1, "modified": 1800000000.123, "followed": true } }
"topics.custom.user.5F0C…": { "version": 1, "modified": 1800000000.123, "name": "Climate", "keywords": ["heat", "drought"], "minimumMatches": 2 }
"topics.custom.user.9A1B…": { "version": 1, "modified": 1800000000.456, "deleted": true }
```

- `modified` is seconds since 1970, in milliseconds. A local change is dated now, but always at least a millisecond after the record it replaces, so a change made after seeing another device's record wins over it even if this device's clock is behind.
- Unfollowing writes `"followed": false`, and deleting a custom topic writes a tombstone (`"deleted": true`) and unfollows it. These are kept for 90 days (`TopicSyncState.tombstoneRetention`), then removed from the file and the store.
- Fields a version does not know are kept as they are, and kept when the reader edits the record, so a newer version's additions survive an older version. A record whose `version` is higher than this version reads is kept, merged and synced, but not shown (its topic is not listed, its follow does not count). Every version must keep `version` and `modified`.
- Malformed records (no usable `modified`, wrong types, a custom topic without name or keywords, a custom ID not starting `user.`) and values that are not JSON objects are ignored; they never replace a good record.
- Built-in topic definitions are never synced; they ship in the app. Only whether each is followed is.

### Merging

For each topic ID separately, the record with the later `modified` wins. On the same `modified`: a newer format, then an unfollow or deletion, then the record's content, compared byte by byte, so every device picks the same one. The merge (`TopicSyncState.merge`) is commutative, associative and idempotent (tested on random states). So:

- Follows made on two devices while offline are both kept.
- An unfollow is not undone by a device that still has the older follow.
- A custom topic edited on two devices ends with the later edit, all of it (not field by field).
- A deletion wins over an older edit and is not brought back by a device that still has the topic; an edit made after the deletion brings it back.
- Two devices may each make a topic with the same name; both are kept.

### When

- At launch, `TopicStore` init reads the file only. Sync starts in `TopicStore.start()` (once the story pipeline has started, after the accounts are loaded) if there is an iCloud account: `synchronize()`, merge the store into the file, save and show anything that changed, then write to the store what it lacks. The store is always written as the merge of what it has and what the device has, so a write never removes another device's record.
- When the iCloud account is added (`UserDidAddAccount`), sync starts the same way at once, without a relaunch. When it is deleted (`UserDidDeleteAccount`), sync stops: `TopicStore` stops listening, and everything stays on the device.
- On every local change (follow, unfollow, add, edit, delete): save the file, then write the changed records.
- On `NSUbiquitousKeyValueStore.didChangeExternallyNotification`, for every reason: merge again and write back what the store lacks. A server change that touched only saved-story keys is skipped (after noting that data arrived). The notification has one observer, `CloudKeyValueStore`, which tells `TopicStore` and `SavedStories` of each change once, while each syncs; it also coalesces their `synchronize()` calls. A merge that changes anything updates `customTopics` and `followedTopicIDs`, rematches stories when definitions changed, and posts `TopicsDidChange`, as a local edit does. The notification arrives on a background thread; `CloudKeyValueStore` hops to the main actor.

### Account change

When the iCloud account changes (`NSUbiquitousKeyValueStoreAccountChange`, also posted on signing out), the store holds the new account's records, or none:

- What is on the device stays, and is still shown. Nothing is deleted.
- If the device had received data from an account before, records last changed before the change are not sent to the new account (`TopicUserData.accountChangeCutoff`). Only changes made afterwards are. So one person's topics are not copied into another person's iCloud by signing in on the same device.
- The new account's records are merged in and shown.
- Signing out and back in to the same account: the account already has the device's older records; changes made while signed out are sent.
- A device that never received anything from an account (iCloud off since installing) sends everything when the reader first signs in.

Whether the device has received data from an account is set when a server change or initial sync arrives. A device that is the only one on its account may never get one; switching accounts then sends its records to the new account.

Deleting Wireloom's iCloud account counts as an account change, since the reader may sign in to another Apple Account before adding it again, and no notification would say so. Adding it again is then like signing back in: the store's records are merged in, and records changed on this device since the deletion are sent. A device that had never received anything sends everything, as on a first sign-in.

### Not synced

- Built-in topic definitions.
- The Stories and Coverage Gaps list filter choices (per device, in UserDefaults).
- Story topic assignments and counts (worked out on each device).

## Assignments

A story's topics are the union of its articles' topics. They are worked out in memory, from the stories snapshot, not stored.

Each story member carries its title and the first 400 characters of its text. `StoryTopicAssignments.compute` matches every member of every story in the snapshot, active and archived (30 days), and keeps the topics by article and by story. It runs off the main actor (`TopicMatchingWork`), and reuses the result for every article already matched with the same topic definitions (`TopicMatcher.fingerprint`), so after the first run only new articles are matched.

Why not a table filled at ingest from each article's full text:

- The headline and opening carry what an article is about. A whole article mentions many things in passing (a sports report that mentions the economy), so full text would assign more wrong topics, and readers would not see why a story has a topic.
- Every change of topics would have to rematch every stored article's full text, which is not kept anywhere cheap to read.
- In memory, the first launch after an update fills topics for every existing story by itself, with no migration, and topic edits apply to all stories within a second or two.
- The cost is small: matching is about 44 microseconds an article on this machine; tens of thousands of articles take a few seconds in the background, and only when topics change.

When it runs (`TopicStore.scheduleRefresh`, coalesced, 0.5 s after the last request):

- At start (`TopicStore.start()`, called from `StoryCoordinator.start()`).
- When the stories snapshot changes (`StoriesDidChange` with a new `StoryCoordinator.snapshotVersion`; label changes are ignored).
- When a custom topic is added, edited or deleted.

When a run finishes with different story topics or counts, `TopicStore` posts `StoryTopicsDidChange`. Following or unfollowing posts `TopicsDidChange` and matches nothing.

An article's topics (`topics(for: Article)`) come from its story member when it is in a story, so an article and its story always agree. An article in no story is matched from the same title and 400 characters of text, worked out from the article the way `StoryMemberFactory` does, and cached. A story newer than the last run is matched on the spot when asked about.

`matchCount(for:)` is the number of current multi-source stories with the topic, kept from the last run. `previewMatchCount(name:keywords:minimumMatches:)` matches a draft topic against current multi-source stories off the main actor; cancelling the calling task stops it.

## The Stories list filter

Four options, any combination, a story listed only when it passes every option that is on:

- **Today**: the story's newest article is dated on or after the start of the current day in the device's calendar and time zone. The list is refetched when the day changes.
- **Hide Opened** (1.1's Unread, renamed in 1.2; `StoryListFilter.unread`, same raw value): the list's existing hide-read state (`HidingReadArticlesState`), the same as the filter button before. Since a list shows each story's lead article, it hides stories whose lead article is read, which are the opened ones (`ReadingModel.md`). Not stored with the others.
- **Followed Topics**: the story has at least one followed topic. With nothing followed, the list is empty.
- **Saved** (1.2, `StoryListFilter.saved`): the story is saved. In Stories this lists every saved story, however old; in Coverage Gaps, saved stories with a listed gap. With nothing saved, the list is empty.

Stories and Coverage Gaps each have their own setting (`StorySettings.storiesListFilter`, `coverageGapsListFilter`, in UserDefaults, empty by default, so both lists behave as before until the reader changes them; they store Today, Followed Topics and Saved). Changing one posts `StoriesListFilterDidChange`.

`StoryFeedKind` (`Shared/SmartFeeds/StoryFeedDelegates.swift`) keeps two lists:

- `stories`: every story of the feed, without saved stories past the 30-day retention. The dot and the new stories are worked out from it (`ReadingModel.md`). The two lists have no unread count.
- `listedStories`: `stories` passing Today, Followed Topics and Saved (`StoryListFilter.filteredStories`, a dictionary lookup per story); with Saved on, the saved stories, however old, passing the others. `fetchType`, `fetchArticles` and `fetchArticlesAsync`, which fill the list, use it. Hide Opened is applied on top by the timeline's hide-read state, as before.

Nothing else that reads stories changes: the Top Stories widget, the Mac's Debug counts, search and the Coverage section read `StoryCoordinator` directly. Search within the list searches the articles listed.

Mark All as Read does nothing in these two lists since 1.2 (`ReadingModel.md`). `StoryReadMarking.articlesForMarkingListRead` still adds the other unread articles of a story when its row is opened.

The timelines refetch on `StoriesListFilterDidChange`; while Followed Topics is on, on `TopicsDidChange` and `StoryTopicsDidChange`; while Saved is on, on `SavedStoriesDidChange`; all through the same path as `StoriesDidChange`. On iOS the controls use `SceneCoordinator.storyListFilter`, `setStoryListFilter(_:isOn:)` and `supportsStoryListFilter`, which route Hide Opened to the hide-read toggle and the others to `StorySettings`. The Mac's controls are the toolbar's filter menu and View > Filter Stories (`ReadingModel.md`, The Mac).

## Screens

The design is `Wireloom11Design.md`, section 5. Written 20 December 2026 without a compiler; not built or run. These files are for iPhone and iPad: they are inside `#if os(iOS)`, so the Mac target compiles them to nothing, except the strings and the wrapping layout, which both platforms use. The Mac's own screens are under "On the Mac" below.

| What | Where |
|---|---|
| Every string | `Shared/Stories/Topics/UI/TopicStrings.swift` |
| The Topics screen, the row, `TopicEditorRequest`, the story opener | `Shared/Stories/Topics/UI/TopicsScreen.swift` |
| A Wireloom topic (read-only) | `Shared/Stories/Topics/UI/TopicDetailScreen.swift` |
| The editor, new and existing | `Shared/Stories/Topics/UI/TopicEditorScreen.swift` |
| The wrapping layout and the keyword chip | `Shared/Stories/Topics/UI/TopicChipViews.swift` |
| The bell menu and the Notifications row (both platforms) | `Shared/Stories/Topics/UI/TopicNotificationLevelMenu.swift` |
| Stories Now, a story's headline | `Shared/Stories/Topics/TopicStore+Screens.swift` |
| The sheet: `showTopics()`, `showTopics(topicID:)` | `iOS/Stories/SceneCoordinator+Topics.swift` |
| The Topics block on an article | `Shared/Stories/Topics/ArticleTopicsSection.swift` |

**The Topics screen.** `TopicsScreen(initialTopicID:showsDoneButton:)` makes no navigation stack: Settings pushes it, and `SceneCoordinator.showTopics(topicID:)` wraps it in one and presents it as a sheet through the coordinator's one presenting path (the coordinator of the tab on screen; over the article cover when that is up; a tall sheet on iPad, as Settings is). A Wireloom topic is pushed (`navigationDestination(item:)`); one of the reader's opens in the editor, a sheet with its own stack. `initialTopicID` does the same once, when the screen appears.

- The counts in the rows come from `matchCount(for:)`, which is not observable; the row reads `assignmentRevision` so that it follows.
- Deleting asks first in an alert, from the swipe action and from the editor.
- Search matches names, ignoring case and accents. New Topic is hidden while searching.

**The editor.** It edits a draft and saves nothing until Save. Save is enabled when `TopicStore.validate` passes and the draft differs from the one the editor opened with; a duplicate of a Wireloom topic can be saved as it is. Follow, for an existing topic, is part of the draft. While the draft has changed, Cancel asks before discarding and the sheet cannot be swiped away.

- The add field is a growing text field, so Return arrives as a line break. A comma or a line break in the field adds what is typed: the text is split on both, trimmed, and added without repeats (ignoring case and accents) up to `maximumKeywordsPerTopic`. The keyboard stays up because nothing was submitted. The field goes away at the maximum.
- Text still in the add field counts as keywords for validation, the match count and Save.
- The picker offers 1 to 3, never more than the number of keywords. A stored minimum above 3 is shown, and saved, as 3 once the topic is edited.
- The match count is `previewMatchCount` in a `task(id:)` keyed on the keywords and the minimum: each change cancels the last count and waits 300 ms before counting.
- Messages are `TopicValidationError.errorDescription`, under the name or under the keywords. A repeated name shows at once; an empty name or no keywords only after that field was edited.

**Notifications for a topic** (`Wireloom12Design.md`, section 7; written 22 December 2026 without a compiler). The setting is `StoryNotificationCenter.notificationLevel(forTopicID:)`; the names, the three bell symbols and the footers are in `TopicStrings`.

- `TopicNotificationLevelMenu(topic:)` is the bell: a `Menu` with an inline `Picker` of the three settings. A followed topic's row on the Topics screen has it before the follow control; the two 44 pt targets sit side by side.
- `TopicNotificationLevelPicker(title:selection:)` is a row with the setting as its value (a menu-style `Picker`); `TopicNotificationLevelRow(title:topicID:)` is that row on the stored setting. A Wireloom topic's page has it under Follow while the topic is followed, with the footer for the setting.
- In the editor the setting is part of the draft, shown while the draft's Follow is on. Save applies it after `setFollowed`, when the draft is followed and the setting changed or the topic was not followed before. A new topic has no Follow row, so no Notifications row: it starts at None.
- `TopicNotificationLevelChoice.set(_:forTopicID:)` changes the setting and, for Big Stories or All Stories while permission is undetermined, calls `requestAuthorizationIfNeeded()`.
- The controls read the setting again on `StoryNotificationsDidChange`.

**Stories Now** lists up to five current multi-source stories with the topic, newest first (`TopicStore.currentStories(for:limit:)`). The rows are buttons only where the environment has a `topicStoryOpener`. The sheet sets one: it closes the sheet and opens the story's lead article in the Stories tab through `handleTopStoriesWidgetLink`, exactly as a story in the Top Stories widget opens. So it has that path's limits: if the Stories list's filter hides the story, the list is shown and no article opens. Pushed from Settings there is no opener, and the rows are plain text.

**On an article.** `ArticleTopicsSection` builds a `<section id="wireloomTopics">` of chips from `TopicStore.topics(for: article)`. `ArticleRenderer` adds it, and its CSS, just before the Coverage section wherever it adds that (`includesCoverage`), whether or not the article has a Coverage section. A chip is a link with the Coverage section's scheme, `wireloom-coverage://topic?id=<topic ID>`, so the web views' existing interception catches it: on iOS `WebViewController.showArticleForCoverageLink` calls `coordinator.showTopics(topicID:)`; on the Mac `DetailWebViewController.showArticleForCoverageLink` calls `TopicsPreferences.show(topicID:)`. Topic names are HTML-escaped and IDs percent-encoded.

- In place updates: `updateCoverageInPage` on both platforms runs `ArticleTopicsSection.updateScript` after the Coverage section's. It replaces, removes or adds the block by its signature; a new block goes just before the Coverage section, or at the end when there is none. The web views also run it on `TopicsDidChange` and `StoryTopicsDidChange`.
- Colours: greys are mixed from the theme's text colour, as in the Coverage section. A followed chip is filled with the theme's `--primary-accent-color`, or with its link colour when the theme has no such variable, and its text is white.

### On the Mac

The design is `Wireloom12Design.md`, section 6. Written 21 December 2026 without a compiler; not built or run. Topics are a pane of the Settings window, after Stories, 720 by 520 points.

| What | Where |
|---|---|
| Opening Settings on Topics: `TopicsPreferences.show(topicID:)` | `Mac/Preferences/Topics/TopicsPreferences.swift` |
| The pane's view controller (a hosting controller in a view of a fixed size) | `Mac/Preferences/Topics/TopicsPreferencesViewController.swift` |
| Selection, the draft, the questions | `Mac/Preferences/Topics/TopicsPreferencesModel.swift` |
| The list column and its rows | `Mac/Preferences/Topics/TopicsPreferencesView.swift` |
| A Wireloom topic, and the editor | `Mac/Preferences/Topics/TopicsPreferencesDetailViews.swift` |
| The search field, the list box, + and −, the chip | `Mac/Preferences/Topics/TopicsPreferencesParts.swift` |
| The pane's toolbar item, `showTopicsPane(topicID:)`, `windowShouldClose` | `Mac/Preferences/PreferencesWindowController.swift` |
| The introduction's Follow Topics sheet | `Shared/Stories/StoryTopicsIntroductionPage.swift` |

- **The list** has the reader's topics and Wireloom's, each row with a follow checkbox that toggles at once, and the number of current stories trailing (nothing for none). The search field filters both sections by name. + starts a new topic, which shows as a row of its own (`TopicsPreferencesModel.newTopicID`) until it is saved; − deletes the reader's selected topic after asking, and is disabled for Wireloom's.
- **A Wireloom topic** shows every keyword as a chip (there is no "N more"), Duplicate to My Topics, which starts a new topic from a copy, and Stories Now as plain text.
- **The editor** is in the pane, not a sheet. It edits a draft with the iOS editor's rules (splitting, repeats, the maximum, the pop-up's options, the debounced count, when messages show), and Save and Revert are at the bottom right. Follow is not part of the draft on the Mac: it changes at once, as the list's checkbox does. Delete in the keywords list, or −, removes the selected keywords. Return in the add field adds the keyword; Save is the default button everywhere else.
- **Unsaved changes.** Selecting another topic, +, Duplicate, a topic opened from an article and closing the window all go through `TopicsPreferencesModel.request(_:)`, which asks Save / Discard / Cancel while the draft has changed. Closing asks from `PreferencesWindowController.windowShouldClose`, which shows the Topics pane first. Switching to another pane does not ask: the pane keeps its draft. Quitting the app does not ask either, and the draft is lost.
- A topic deleted on another device while selected is deselected; one changed there is reloaded unless the draft has changes, in which case Save writes the draft over it.
- **A topic under an article** opens Settings on Topics with that topic selected. `TopicsPreferences.show` goes through `AppDelegate.showPreferences` and finds the window's controller among the app's windows.
- **The introduction** has the Follow Topics page on the Mac too (`StoryIntroduction.includesTopicsPage` is true for both): a sheet like the AI Summaries one, with the topics as chips in a scroll view and one button, "Follow N Topics" or "Done". Someone who finished the introduction before is not shown it alone (`pendingPages`).
- There is no Topics command in the menus: the main menu is a xib, and nothing adds Wireloom's commands to it in code.

## Not done

- A Topics command in the Mac's menus.
- Built-in topics in languages other than English. Matching works for other languages; the catalog is English only.
- Stemming beyond regular plurals, and exclusion keywords (a keyword that stops a topic matching).
