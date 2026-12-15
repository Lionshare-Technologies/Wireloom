# Suggested lean labels

Wireloom ships a small starter table, `Shared/Stories/SourceLeanSuggestions.json`, that pre-fills a feed's lean label so that Coverage Gaps work before the user has labelled anything. This note says what the table is, how it was made, and where it falls short.

**These are suggestions.** A label from the table is stored with source `suggested` and is meant to be shown as such until the user confirms or changes it. The table never overwrites a label the user chose, and never brings back a label the user removed.

**The owner reviews the table before it ships.** It is an editorial product, and every entry is open to change.

## What is in it

- About 85 outlets (91 domains; some outlets have more than one domain, such as `bbc.com`, `bbc.co.uk` and `bbci.co.uk`, the BBC's feed domain).
- `abcnews.com` (ABC News, Lean Left), `dailymail.com` (Daily Mail, Right) and `ms.now` (MS NOW, Left) were added alongside the outlets' older domains, with the same positions; approved 15 December 2026.
- One position each on the built-in five-point axis `political-5`: `left`, `lean-left`, `center`, `lean-right`, `right`.
- A short `note` wherever the placement is debatable, the outlet does not fit the axis well, or it has changed recently. Notes are for reviewers; the app does not show them.

## How it was made

- Compiled for Wireloom from the general public reputation of each outlet: what it says about itself, how it is commonly described in coverage of the media, its ownership and opinion pages, and the editorial stance of its commentary.
- No third-party ratings dataset or ratings site was copied or reproduced. Where well-known ratings exist, they were not used as a source, and the table does not attempt to match them.
- Conservative by design. Outlets whose placement was unclear, that are mostly not about politics, or whose reputation rests on a few prominent pieces were left out. Fringe and single-issue sites were left out, as were most non-English outlets.
- Where an outlet's news reporting and its opinion output differ, the position reflects the outlet as a whole, and the note says which way the split goes.

## How the app uses it

- `SourceLeanSuggestions` loads the table from the app bundle.
- A feed is matched by its home page's domain, or else its feed URL's domain. A leading `www.` is ignored, and parent domains are tried in turn, so `rss.nytimes.com` finds `nytimes.com`.
- Suggestions are applied at launch, when feeds are added, and when a feed's home page first becomes known (usually after its first refresh).
- A suggestion only fills a feed that has no label, or replaces an older suggestion. Labels set by the user, and labels the user removed, are left alone.
- Entries whose position is not on the axis are ignored when the table loads.

## Limits

- **US-centred.** The axis is a US left-right scale. UK and European outlets are placed by rough analogy, and their notes say so. A user in another country may reasonably see them differently.
- **One axis.** Libertarian, populist and heterodox outlets (Reason, The American Conservative, The Intercept) do not sit well on a single left-right line.
- **Outlets change.** Ownership, editors and opinion pages change; several notes flag 2025 changes to revisit. The table needs reviewing at least once a year.
- **Outlet, not article.** A label describes a source's overall reputation. Individual articles, and especially straight wire copy, can be far from it.
- **Not a judgement of accuracy.** Position on the axis says nothing about how reliable or factual an outlet is.
- **Domain matching is approximate.** Feeds served from a third-party host (FeedBurner, Substack, a CDN) only match through their home page. Different sections of one outlet all get the outlet's label.

## Changing the table

Edit the JSON. Keep entries conservative, keep a note on anything debatable, and keep the file valid: `version`, `axis` (`political-5`) and `sources`, each source with `name`, `position` and an optional `note`. Bump `version` when entries change.
