# Story pipeline performance

This note reviews the story pipeline for a large library: hundreds of feeds and tens of thousands of recent articles. It records what was changed, how the changes are tested, and what is still a risk.

**Nothing here was measured.** The review was done without a compiler or a Mac, from the code. Costs are estimates from the algorithms. The first thing to do on a Mac is time a first launch and a refresh with a large library (see "How to measure" below).

## How the pipeline runs

1. `StoryCoordinator` (main actor) collects articles from `AccountDidDownloadArticles`, waits 2 seconds for more, and converts them to `StoryMember`s off the main actor (`StoryMemberFactory`, which strips HTML and detects the language).
2. `StoryProcessor` (an actor) passes them to StoryKit's `StoryClusterer`, runs the merge pass, writes the changes to `Stories.sqlite3` in one transaction, and returns a `StoriesSnapshot`.
3. The coordinator stores the snapshot and posts `StoriesDidChange`.

The clusterer only holds *active* stories: those whose newest article is inside the grouping window (3 days by default). Older stories are *archived* in `StoryProcessor` for 30 days so articles can still show their story.

Let N be the number of articles in active stories and S the number of active stories. With a few hundred feeds, N is in the thousands to low tens of thousands.

## What was changed

### 1. Placing an article: candidate shortlist (StoryKit)

**Before.** For each new article, `bestStoryIndex` scored it against every member of every active story: O(N) similarity computations per article, so O(N²) for a backfill of N articles. Each similarity merges two sorted term lists and two entity lists and takes several logarithms. For 20,000 articles that is about 2 × 10⁸ similarity computations.

**After.** `CandidateIndex` (new, `Modules/StoryKit/Sources/StoryKit/CandidateIndex.swift`) is an inverted index from each term and each entity to the articles that have them. It is built once per `add` call. A new article is only scored against stories that hold an article sharing at least one term or entity with it. Within those stories, every comparable member is scored exactly as before.

**Why the result is identical.** Similarity is `w × cosine + (1 − w) × entityOverlap + b × rarity`, where rarity is that of the rarest shared entity; a positive score is then multiplied by time and digest factors, which leave 0 at 0 (see `StoryLinking.md`). For a TF-IDF (sparse) vector, the cosine with another vector is exactly 0 unless both are sparse and share a term; the entity overlap and the rarity are exactly 0 unless they share an entity. So a story outside the shortlist scores exactly 0. With a join threshold above 0 it could never have been chosen, and taking the shortlist in story order keeps the tie-breaking (earliest story wins). The index uses the same comparable vectors and entity lists the similarity uses.

**When it is not used.** If the new article has a dense vector (the Apple sentence embedder), or the join threshold is 0 or less, the article is scored against every story, as before.

### 2. The merge pass: candidate pairs and cached scores (StoryKit)

**Before.** `mergeConvergedStories` looped: find the best pair among all pairs with at least one changed story, merge it, repeat. Each round rescored every such pair (average similarity over all member pairs). That is O(changed stories × S) pair scores per merge, repeated for every merge, which is what the engine's author flagged.

**After.** `indexedMergePass` scores, once, only the pairs of stories that share a term or an entity, and keeps the scores that reach the merge threshold. After each merge it drops the pairs that involved the two merged stories and rescores only the surviving story against its neighbours. The best pair is then picked from the kept scores.

**Why the result is identical.** A pair that shares nothing averages exactly 0, below a positive merge threshold. A pair's score depends only on its two stories, because vectors and entity weights do not change during the pass, so cached scores stay valid until one of the two stories changes. Stories are identified by their position at the start of the pass; merging only removes stories, so position order is story order and ties break the same way. Averages are summed with the earlier story on the left, as before, so sums are bit-identical.

**When it is not used.** If any article in the engine has a dense vector, or the merge threshold is 0 or less, the original loop runs.

### 3. Story IDs (StoryKit)

`uniqueStoryID` built a set of every story ID for every new story: O(S) per new story, O(N × S) for a backfill. It now checks a set kept for the duration of the `add` call. Same IDs.

### 4. Multi-source stories (StoriesDatabase)

`StoriesSnapshot.multiSourceStories` was a computed property that filtered every story, building a set of feed IDs per story, on each call. The smart feeds call it several times per refresh (fetch, unread count per account). It is now worked out once when the snapshot is made, off the main actor. Same stories, same order.

### 5. Coverage Gap stories (StoryCoordinator)

`coverageGapStories` worked out the coverage of every multi-source story on each call, on the main actor. It is now kept until the coordinator's `revision` changes. `revision` goes up whenever the snapshot, any label or the sensitivity changes, so the cached list is never stale.

### 6. First-launch backfill (StoryCoordinator)

**Before.** The backfill fetched every article of every feed (there is no date-limited fetch per feed), kept every article inside the window, with its full HTML, until all feeds were done, converted them all, and clustered them in one call. Peak memory held the full text of every recent article, plus every fetched article in the articles databases' caches (see 7). One very large `add` call kept the processor busy, with nothing shown, until it finished.

**After.**

- Each feed's articles are converted to members as soon as that feed is fetched, so only titles and 400-character leads are kept.
- At most the newest 20,000 members are clustered (`maximumBackfillCount`). Older articles in the window are left out and logged.
- Members are clustered oldest first, in batches of 2,000 (`backfillBatchSize`). Stories appear after each batch, and each batch is one database transaction.

This changes the backfill's result slightly: TF-IDF weights depend on the corpus, which now grows batch by batch, as it does during normal refreshes. It does not change what normal refreshes do.

### 7. The articles databases' cache (StoryCoordinator)

`ArticlesTable` caches every `Article` it creates, with its full text, until the cache is emptied (on low memory, or when the app goes to the background). The backfill fetches every article of every feed, and hourly maintenance fetches every tracked article (up to 30 days of them). Both would leave all of those in memory.

The backfill now empties the caches after every 5,000 fetched articles and at the end. Maintenance empties them after every 10 chunks of 500 and at the end. This uses `AccountManager.emptyCaches()`, which the app already calls each time it moves to the background, so the effect on the rest of the app is the same as switching away and back: later fetches build fresh `Article` objects.

## How equivalence is tested

`Modules/StoryKit/Tests/StoryKitTests/CandidateSearchTests.swift` runs the engine twice, with `candidateSearch = .indexed` (the default) and `.exhaustive` (the original code paths, kept for this), and expects identical results after every call: the `StoryChanges` of each `add` and `removeArticles`, the merges of each pass, the stories removed by `removeStories`, and the final stories.

- The headline fixtures, in one batch and in 24-hour and 6-hour batches.
- A synthetic library of 600 headlines from 60 events and 8 feeds, with three seeds, under the standard configuration and one with a high join threshold (so the merge pass does more work), with articles removed and stories closed along the way.
- A case built to need exactly one merge.
- A dense-vector case, which takes the exhaustive path.

The existing fixture tests (precision and recall bounds, hard cases, determinism) and every other StoryKit test now run on the indexed path, since it is the default.

## What remains a risk

Ranked by how likely each is to matter.

1. **Common terms.** The shortlist is only as short as the rarest token an article has. An article whose terms are all common (for example "says", "new", "report") shortlists nearly every story. In the worst case placing is no faster than before, but no slower in similarity computations; the index itself adds O(total terms) per call.
2. **Hourly maintenance still loads every tracked article.** To find deleted articles it fetches up to 30 days of tracked articles, with their full text, from the articles databases, every hour. The cache emptying above stops them accumulating, but the fetch and decoding still happen. A fix needs an ID-only existence query in `ArticlesDatabase` and `Account`, which are upstream code; not done here to keep upstream merges simple. A cheaper option is to check archived stories less often than active ones.
3. **Archived stories in memory.** `StoryProcessor` keeps 30 days of stories in memory, with each member's title and lead text (up to 300 and 400 characters), plus the snapshot's lookups. For 100,000 archived articles that is in the order of 100 MB. Dropping lead text from archived members (it is only needed for clustering) would roughly halve it, but the snapshot and Coverage section would then need to read it from the database.
4. **Each refresh recomputes every comparable vector.** `comparableVectors()` reweights every vector in the engine on each `add` and each merge pass, because TF-IDF weights depend on the whole corpus. This is O(N × terms per article), linear, and done off the main actor.
5. **Snapshot rebuilds.** Every processor call builds a new `StoriesSnapshot`: it sorts all active and archived stories and indexes every article. This runs on the processor actor, not the main actor, but for a large archive it is the largest fixed cost per refresh.
6. **Smart feed unread counts.** The Stories and Coverage Gaps unread counts fetch the lead article of every story, for each account, whenever stories change, to read its status. With thousands of multi-source stories this is thousands of article fetches per refresh.
7. **Restore on launch.** Launch reads every stored story from the last 30 days and the stored features of active stories, decoding one property list per article. This is one-off per launch and off the main actor.
8. **Database writes.** Each processor call is one transaction. Deleting member and feature rows uses one statement per article inside that transaction; acceptable in a transaction, but a chunked `IN (...)` delete would be faster for large removals.
9. **Dense embedder.** With the Apple sentence embedder, both indexed paths are mostly off and costs are as before.

## How to measure

On a Mac, with a library of a few hundred feeds:

1. Delete `Stories.sqlite3` from the app's data folder (`~/Library/Application Support/Wireloom` for a developer build) to force a backfill.
2. Launch from Xcode with the Time Profiler and Allocations instruments. The log line "StoryCoordinator: backfilling N articles" gives N.
3. Record: time from launch to the last `StoriesDidChange`, peak memory, and time on the main thread.
4. Refresh, and record the time spent in `StoryProcessor.add`.
5. To compare with the old algorithm, temporarily set `candidateSearch = .exhaustive` on the clusterer in `StoryProcessor`.
