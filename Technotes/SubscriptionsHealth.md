# Subscriptions: feed health

The Subscriptions screen lists every subscribed feed with its health. This note gives the rules, the thresholds, what is recorded and what is not. The rules are in `Modules/StoryKit/Sources/StoryKit/FeedHealth.swift` (`FeedHealthRules`, tested in `FeedHealthTests`); the view model is `Shared/Stories/Subscriptions/SubscriptionsViewModel.swift`.

## Activity

- **Newest article date**: the latest of each article's published date, else modified date, else arrival date (the same query the Dinosaurs window uses).
- **Stale**: the newest article is more than **30 days** old (`staleInterval`).
- **Feed error**: the last download's HTTP status (`Feed.lastResponseCode`), shown as "Feed error (404)" only when it is 400 or more.
- **Could not be fetched**: the last download failed without an HTTP status. `LocalAccountRefresher` records why in `Feed.lastFetchFailure` (`FeedFetchFailure`, stored in `FeedSettings.db`, column `lastFetchFailure`): the server could not be found, the connection timed out, the server could not be reached, a secure connection could not be made, the feed could not be read (not a feed, or a parse error), or another failure. Any response clears it, except that a 304 keeps "could not be read", since it repeats the same content; an HTTP error clears it too, the status being the error. A cancelled download or an offline device records nothing. Only feeds the app fetches itself (On My Mac and iCloud accounts) have it.

A feed with no articles says why, the first that applies in this order:

1. **Could not be fetched** (or "Feed error (404)"): the last download failed, as above.
2. **Waiting to sync**: an openrss.org feed that has never been fetched (`lastCheckDate` is nil, as after an OPML import). The refresher lets one such feed through per refresh and holds the rest to openrss.org's hourly limit. The reason gives "Next attempt after" the time that limit next lets a feed through (`DownloadSession.openRSSOrgNextAllowedFetchDate`, from the `lastOpenRSSOrgFeedRefresh` default) while that time is in the future. The other ways a download is postponed (Cache-Control, the minimum time between checks, the 25-hour rule for some hosts, a 429's Retry-After, a recent 4xx) apply only to a feed already fetched, or are kept in memory per host, so they do not leave a feed unfetched.
3. **No articles**: the feed was fetched (`lastCheckDate` is set, and no failure is recorded) and has no articles. For a sync service's account (Feedbin, Feedly, Reader API, NewsBlur and the like), which fetches feeds itself, a feed with no articles is always this.
4. **Not fetched yet**: none of these; usually a feed just imported, or one that came from another device through iCloud.

A feed added through the app is fetched as it is added, so it never shows Not fetched yet.

## Feed text

How much text the feed itself carries, which is what AI Summary and Coverage Gaps work from when Reader View text is off.

- The articles measured: those from the last **48 hours** (at most the newest 50); when there are fewer than **3**, the **10** newest instead.
- Each article's text is `contentHTML`, else `contentText`, else `summary`, cut to 100,000 characters, made plain with `StoryMemberFactory.plainText` (as AI summaries do), and counted with runs of white space as one character.
- The average gives the tier: **Full text** from 1,500 characters, **Partial text** from 600, **Short excerpts** below 600, **No recent articles** when there is nothing to measure.
- Words are shown as characters / 6, rounded.

Computed when the screen refreshes, never stored. One query per 50 feeds per account (`ArticlesDatabase.fetchRecentArticleTexts`) ranks articles by date in SQLite and reads the text only of those measured; the HTML is stripped off the main actor.

## Reader View

- **Works**: the last extraction for one of the feed's articles gave 600 characters of text or more.
- **Blocked**: the site answered 401, 402, 403, 429 or 451, or the extraction gave less than 600 characters (typical of a paywall teaser).
- **Not tried yet**: no outcome recorded.
- The status is the latest outcome, with its date.

Nothing is recorded for a network failure, a time-out, a cancelled extraction, a page with no article, or any other HTTP status (a 404 says something about one article, not about the site).

**Wireloom never loads a page to test a feed.** Outcomes are recorded only when Reader View runs anyway: the user's own Reader View on Mac or iOS, or an AI summary or Coverage Gap analysis that reads pages. Every one of those goes through `ReaderViewExtraction`, which posts `.readerViewExtractionDidFinish` with the page it read. `ReaderViewOutcomeRecorder` matches the page to the feed of an article noted just before (the selected article on the Mac, the article whose Reader View starts on iOS, the sources of a summary), and saves the outcome. Probing would load publishers' pages the user never asked for, which costs them and the user's data, and could break a site's terms; the passive record is enough to tell the user what happened when they did use Reader View.

Outcomes are stored in `Stories.sqlite3`, table `readerViewOutcomes` (account ID, feed ID, outcome, date), one row per feed. Rows of feeds that no longer exist are removed when the screen refreshes.

## Overall

- **Needs Attention**: stale, no articles (for any of the reasons above), or the last download failed (an HTTP error or a recorded failure), whether or not the feed has articles.
- **Limited**: active, the feed text is Short excerpts, and Reader View is Blocked or Not tried yet.
- **Healthy**: everything else.

The default order is worst health first, then by name.

## Refreshing

The view model refreshes when asked, and, while the screen is visible (`startObserving()` to `stopObserving()`), one second after feeds are added or removed, accounts change, a refresh finishes, a Reader View outcome is saved, or a feed's name, home page or lean label changes. New articles alone do not cause a refresh.

## iOS

iOS has no Subscriptions screen (design 5.3): health is in the Feeds tab's list and in the feed inspector, in the tab layout only. `FeedHealthStore` (`iOS/MainFeed/FeedHealthStore.swift`) keeps one view model, with its filter on All, and answers by feed in constant time: a feed's row, its level, the worst level in a folder, and the feeds at a level sorted by name. Nothing is measured per cell. The view model observes while the feeds list or a feed inspector is on screen; a change that happens while neither is brings one refresh when one of them next appears. The wiring is in `iOSTabBarWiring.md`, "Feeds tab: health".

The feed inspector's Health section adds a sentence per measure and, for a feed that is not Healthy, one saying why. Those sentences are in `SubscriptionsStrings` with the rest.
