# Story linking

How StoryKit decides which articles from different feeds belong to the same story, how well it does on the labelled fixtures, and what it still gets wrong.

## What the app uses

`StoryEmbedderChoice.current` is `.tfidf` unless the hidden default `StoryEmbedder` is set to `sentence`. So the shipping configuration is StoryKit's `TFIDFEmbedder`, `ClusteringConfiguration.standard` (with the window from settings) and, because `StoryCoordinator.makeProcessor` does not pass one, StoryKit's `HeuristicEntityExtractor`. Everything below was measured with that configuration, on Linux, with the StoryKit tests.

`AppleSentenceEmbedder` (`Shared/Stories`) and `NaturalLanguageEntityExtractor` need Apple's NaturalLanguage framework and were not run. The changes described here sit in the clusterer and in text preparation, before any embedder or extractor sees the text, so they apply to the sentence embedder too; whether they help it has not been measured. Its thresholds (`ClusteringConfiguration.sentenceEmbedding`) are unchanged and still untuned; the new factors (time, digests, rare names) take their defaults there.

## How an article is linked

1. **Text preparation** (`StoryTextCleaner`). The title loses a leading format label ("Live updates:", "Opinion |", "Analysis:"). The lead loses, at its start, update stamps ("Updated 3:42 p.m."), "Listen to this article", bylines ("By Mara Quint, Staff Writer") and datelines in capitals ("LISBON (Quarry Gazette) -"), and anywhere, sentences that are feed furniture ("Subscribe to…", "Sign up for our…", "Read more…", "This article first appeared on…", "Photo:…"). The embedder and the entity extractor only see the cleaned text.
2. **Names** (`StoryNames`). Acronyms and the initials of runs of capitalized words are added to the article's entities, so "WHO" and "World Health Organization" share the entity `who`, and "IMF" and "International Monetary Fund" share `imf`. Acronyms are kept even when they spell a stopword ("WHO", "US"), which the heuristic extractor drops.
3. **Digests**. A title such as "Morning briefing: …", "What we're watching today", "Live updates: Monday's top stories" or "The Ledger Morning: Tuesday" marks the article as a digest of several events. A live blog about one event ("Live updates: Quake hits Peru") is not a digest.
4. **Pair similarity.** For two articles from different feeds, in compatible languages and within the window:

   `score = w × cosine + (1 − w) × entityJaccard + b × rarity`

   where cosine is over the embedder's vectors (title counted twice), entityJaccard is the IDF-weighted Jaccard index of the two entity sets, and rarity is the IDF of the rarest entity they share divided by the highest IDF possible in the current corpus (1 for a name no other article mentions). A positive score is then multiplied by:
   - the **time factor**: 1 up to 12 hours apart, falling linearly to 0.3 at 72 hours, and 0.3 beyond;
   - the **digest factor**, 0.35, when either article is a digest.
5. **Joining.** Each new article, oldest first, joins the story whose most similar comparable member scores at least `joinThreshold`, provided its average score over that story's comparable members is at least `minimumAverageJoinSimilarity` (a guard against chaining through one member). Among qualifying stories the best single match wins; ties go to the earlier story. Otherwise it founds a story.
6. **Merging.** After each batch, stories that changed are merged with others when the average score over all comparable member pairs reaches `mergeThreshold`, best pair first.

Unchanged: articles from the same feed are never compared; articles in different known languages are never compared; results are deterministic for the same calls; the candidate index gives the same result as scoring every story (every new part of the score is exactly 0 for two articles that share no term and no entity, and the join guard only removes stories), and `CandidateSearchTests` still check that.

## Defaults

| Setting | Before | Now |
| --- | --- | --- |
| `joinThreshold` | 0.25 | 0.23 |
| `mergeThreshold` | 0.20 | 0.14 |
| `embeddingWeight` | 0.9 | 0.9 |
| `minimumAverageJoinSimilarity` | none | 0.08 |
| `rareEntityBonus` | none | 0.05 |
| `timeDecayStart` / `timeDecayEnd` / `similarityFactorAfterDecay` | none | 12 h / 72 h / 0.3 |
| `digestFactor` | none | 0.35 |

`StoryClusterer.featuresVersion` is now `linking-2`, and stored features carry `"<embedder identifier>/linking-2"` (see "Upgrading").

## Fixtures

Three labelled sets, all invented text (see `Modules/StoryKit/Tests/StoryKitTests/Resources/README.md`):

- `headlines.json`: the original 92 articles.
- `headlines-tuning.json`: 259 articles, 111 events, written around known failure modes (same topic different event, daily digests, chains, very different headlines, feed boilerplate, surnames and acronyms, follow-ups 50 to 75 hours later, empty leads).
- `headlines-holdout.json`: 137 articles, 58 events, written separately to the same brief and not read while the rules and defaults were chosen. It was scored for the baseline, once after the rules were settled, and once after the final choice of thresholds, which was made on the tuning set alone.

Scores are pairwise: precision is the share of article pairs put in one story that share an event label; recall is the share of same-event pairs put in one story.

## Measured results

Single batch, then 6-hour batches (as during normal refreshes).

| Set | Before: precision / recall | Now: precision / recall |
| --- | --- | --- |
| Original, one batch | 0.952 / 0.842 | 1.000 / 0.968 |
| Original, 6-hour batches | 0.953 / 0.863 | 1.000 / 0.968 |
| Tuning, one batch | 0.660 / 0.220 | 0.775 / 0.447 |
| Tuning, 6-hour batches | 0.615 / 0.217 | 0.746 / 0.466 |
| Held out, one batch | 0.606 / 0.284 | 0.782 / 0.433 |
| Held out, 6-hour batches | 0.582 / 0.277 | 0.813 / 0.433 |

With every tuning-set headline rewritten in Title Case, the engine scores 0.738 / 0.492 (one batch), against 0.775 / 0.447 in the original case.

What each rule contributes on the tuning set (one batch, then 6-hour batches), switching one off at a time from the final defaults:

| Switched off | Original set | Tuning set |
| --- | --- | --- |
| Nothing | 1.000 / 0.968, 1.000 / 0.968 | 0.775 / 0.447, 0.746 / 0.466 |
| Time decay | 0.719 / 0.968, 0.821 / 0.968 | 0.580 / 0.434, 0.590 / 0.498 |
| Digest factor | 1.000 / 0.968, 1.000 / 0.968 | 0.684 / 0.421, 0.633 / 0.453 |
| Rare name bonus | 1.000 / 0.926, 1.000 / 0.895 | 0.798 / 0.421, 0.753 / 0.405 |
| Join guard | no change | no change |

Lower thresholds (join 0.21, merge 0.12) give more recall for less precision: 0.700 / 0.544 and 0.672 / 0.557 on the tuning set. The defaults lean towards precision, because a wrong story is more visible to a reader than a missed link.

## Tried and not kept

- **Conflicting numbers** (the same word tied to different numbers, as in "Flight 212" and "Flight 418"): from title and lead it lowered recall more than it raised precision; from the title alone it made no measurable difference.
- **Title weight** of 1 or 3 instead of 2: both worse.
- **Sentence-casing Title Case headlines** before entity extraction: it lost names that appear only in the headline; recall on the Title Case variant fell from 0.59 to 0.46 (measured with join 0.21 and merge 0.12). Common words wrongly taken as names in a Title Case headline have a low IDF and do less harm.

## Upgrading

Stored features (`articleFeatures` in `Stories.sqlite3`) from earlier versions carry the identifier `tfidf-1`, which no longer matches. On the first launch of this version the processor recomputes the features of every article in an active story (those whose newest article is inside the clustering window) and stores them. This is a one-time cost of the same order as clustering those articles.

Stories themselves are not regrouped. Stories already stored keep their members and IDs, read state and summaries. New articles are placed with the new rules, and can join existing stories or cause them to merge. Within one clustering window (3 days by default) every active story has been formed under the new rules; older, archived stories keep their old grouping until they expire after 30 days.

## Cost

Text preparation and name handling are linear in the length of each article's title and lead (at most 300 and 400 characters), done once per article when it enters the engine or is restored without stored features. The regular expressions are compiled once. Per pair, the new terms add two set lookups (digests) and a few arithmetic operations; the join guard reuses the scores already computed for the best match. No new pairs are scored, so the complexity of placing and merging is unchanged (see `StoryPipelinePerformance.md`).

## Known weaknesses

Ranked by how often they are likely to matter.

1. **Same event, different words.** Most remaining misses are articles about one event that share almost no words or names with the rest: a survivor's account under a quote headline, a question headline, an analysis that names no one. TF-IDF cannot link them; a sentence embedding might, but its thresholds have not been measured.
2. **Same subject, new event, within hours.** A second outage at the same company, an aftershock, or a second flight diversion by the same airline a day later still often joins the first story. Time decay helps after 12 hours; nothing distinguishes events closer than that.
3. **Daily market and sports reports** on consecutive days share most of their vocabulary. Time decay keeps most apart; some still join.
4. **Chains of related events** in one place (a fire, an evacuation, a power cut) are often grouped as one story. Whether that is wrong is a matter of labelling.
5. **Digest detection is English only** and relies on title wording. A digest with an unusual title is treated as an ordinary article.
6. **Boilerplate is matched by pattern**, in English. Furniture that does not match the patterns, or is in another language, still counts.
7. **Tiny corpora.** With very few articles (a first refresh with a handful of feeds), IDF weights are flat and common words count for more, so unrelated articles join more easily. This shows in the 6-hour batch scores and is mostly gone once a few hundred articles are in the engine.
8. **Stories are never split.** A story that grew through a weak link keeps it until it ages out.

## Tuning tools

These tests do nothing unless an environment variable is set:

- `LinkingEvaluationTests`: always prints scores; `STORYKIT_EVAL_DETAIL=<set>` (or `all`) also prints every wrongly joined story and wrongly split event, with `STORYKIT_EVAL_DETAIL_BATCHES=1` for the 6-hour batch run.
- `ConfigurationGridTests`: `STORYKIT_GRID=<file>` scores each configuration listed in the file (see the test for the columns) and writes `<file>.out`.
- `PairSignalDumpTests`: `STORYKIT_PAIR_DUMP=<file>` writes the parts of the similarity of every comparable fixture pair as CSV, with whether the pair shares an event.
