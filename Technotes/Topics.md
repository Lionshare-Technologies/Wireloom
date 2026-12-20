# Topics

A topic is a word or phrase that stands for a set of keywords. An article whose title and text contain enough of the keywords is assigned the topic. An article can have any number of topics, and a story has every topic of every one of its articles. The reader follows as many topics as they like, and the Stories list can be filtered to stories with a followed topic.

Wireloom ships built-in topics, which the reader can follow but not change or delete. The reader can also make their own.

Status, 19 December 2026: the matching, the catalog, storage, assignments and the list filter's logic are written. StoryKit's part is unit tested on Linux. The app-side code was written without a compiler and has not been built or run. There are no screens yet.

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
| The filter settings | `Shared/Stories/Topics/StorySettings+ListFilter.swift` |
| Applying the filter | `Shared/SmartFeeds/StoryFeedDelegates.swift` (`StoryFeedKind.listedStories`) |
| iOS: one filter value for the controls | `iOS/Stories/SceneCoordinator+StoryListFilter.swift` |
| Mac: refetching | `Mac/Stories/TimelineViewController+StoryListFilter.swift` |
| Tests | `Modules/StoryKit/Tests/StoryKitTests/TopicMatcherTests.swift`, `TopicCatalogTests.swift` |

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

Removing a built-in topic from the catalog removes it everywhere; readers who followed it stop following it at the next launch.

## Storage

- Built-in topics are read from the catalog at launch.
- The reader's topics and the followed IDs are saved in `Topics.json` in the app's data folder, next to `Stories.sqlite3` (`TopicUserDataFile`). It is one small JSON value (`TopicUserData`: version, custom topics, followed IDs), written whole after each change. If it cannot be read, it is moved aside as `Topics-unreadable.json` and the app starts with nothing, so a later save does not overwrite it.
- First run: nothing is followed.
- Custom topic IDs are `user.` and a UUID. A new custom topic is followed at once. Deleting one also stops following it.
- At launch, followed IDs that are neither built in nor custom are dropped and the file is saved, unless the catalog could not be read.
- Topic edits: names are trimmed; a name may not repeat another topic's, ignoring case and diacritics; keywords are trimmed, empty ones dropped, duplicates (ignoring case and diacritics) dropped, the first 100 kept (`maximumKeywordsPerTopic`); the minimum is kept between 1 and the number of keywords.
- Nothing is synced. Since the user data is one Codable value, iCloud sync could later mirror it in `NSUbiquitousKeyValueStore` and merge by topic ID.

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

Three options, any combination, a story listed only when it passes every option that is on:

- **Today**: the story's newest article is dated on or after the start of the current day in the device's calendar and time zone. The list is refetched when the day changes.
- **Unread**: the list's existing hide-read state (`HidingReadArticlesState`), the same as the filter button before. Not stored with the others.
- **Followed Topics**: the story has at least one followed topic. With nothing followed, the list is empty.

Stories and Coverage Gaps each have their own setting (`StorySettings.storiesListFilter`, `coverageGapsListFilter`, in UserDefaults, empty by default, so both lists behave as before until the reader changes them). Changing one posts `StoriesListFilterDidChange`.

`StoryFeedKind` (`Shared/SmartFeeds/StoryFeedDelegates.swift`) keeps two lists:

- `stories`: every story of the feed. The unread count, the tab badge and the sidebar count use it, so they count every unread story whatever the filter.
- `listedStories`: `stories` passing Today and Followed Topics (`StoryListFilter.filteredStories`, a dictionary lookup per story). `fetchType`, `fetchArticles` and `fetchArticlesAsync`, which fill the list, use it. Unread is applied on top by the timeline's hide-read state, as before.

Nothing else that reads stories changes: the Top Stories widget, the Mac's Debug counts, search and the Coverage section read `StoryCoordinator` directly. Search within the list searches the articles listed.

Mark All as Read marks what is listed: `StoryReadMarking.articlesForMarkingListRead` starts from the timeline's articles, which are the filtered list, and adds the other unread articles of those same stories. Stories hidden by the filter are not marked.

The timelines refetch on `StoriesListFilterDidChange`, and, while Followed Topics is on, on `TopicsDidChange` and `StoryTopicsDidChange`, through the same path as `StoriesDidChange`. On iOS the controls use `SceneCoordinator.storyListFilter`, `setStoryListFilter(_:isOn:)` and `supportsStoryListFilter`, which route Unread to the hide-read toggle and the others to `StorySettings`. The Mac honours the settings but has no controls yet.

## Not done

- Screens: following topics, managing custom topics, the filter's controls, showing a story's topics.
- iCloud sync of custom topics and follows.
- The Mac's filter controls.
- Built-in topics in languages other than English. Matching works for other languages; the catalog is English only.
- Stemming beyond regular plurals, and exclusion keywords (a keyword that stops a topic matching).
