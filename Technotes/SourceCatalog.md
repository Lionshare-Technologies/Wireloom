# Source catalog

Wireloom ships a catalog of well-known news outlets, `Shared/Stories/SourceCatalog.json`, so that people can pick sources from a list instead of typing feed addresses. The list is used by the Choose Your Sources step of the introduction and by Browse Sources in Add Feed. This note says what the catalog is, how it was made, how to check it again, and what was left out.

**About the catalog.** The catalog is the project's own compilation. It is bundled in the app and is not fetched from a server, so the app makes no request to anyone when the list is shown. It lists only feed addresses that the publishers themselves make public on their own sites. Wireloom has no arrangement with any of the publishers listed, and being listed says nothing about an outlet's quality or accuracy.

**The owner reviews the catalog before it ships.** It is an editorial product, like the lean table.

## What is in it

- 146 outlets and 245 feeds, checked on 14 December 2026. Weighted to English-language and US audiences, with the large outlets of the UK, Ireland, Canada, Australia and New Zealand, and English editions of large international outlets.
- Eight categories, in this order: National, World, Politics, Business, Technology, Science & Health, Local & Regional (large metro papers only), Opinion & Analysis. Each outlet is in one category: where most of its output sits. National means general news from a national outlet of any country; World means outlets whose output is mostly international.
- Per outlet: `id` (a stable slug), `name`, `homePageURL`, `domain` (in the lean table's key format), `category`, `country` (ISO 3166 alpha-2), `language` (BCP 47) and one to four `feeds`. Each feed has a `title`, its `url`, `isDefault` (exactly one per outlet: the main or top-stories feed, which is the one selected when the outlet is selected) and `textLevel`.
- **No lean labels.** An outlet's suggested lean comes from `SourceLeanSuggestions.json` by domain, at run time, so there is one table of leans, not two. 71 of the 146 outlets have a suggested lean.

Counts:

| Category | Outlets |
|---|---|
| National | 39 |
| World | 19 |
| Politics | 21 |
| Business | 10 |
| Technology | 12 |
| Science & Health | 13 |
| Local & Regional | 9 |
| Opinion & Analysis | 23 |

| Suggested lean | Outlets | Of which National or World |
|---|---|---|
| Left | 16 | 5 |
| Lean Left | 15 | 10 |
| Center | 16 | 8 |
| Lean Right | 7 | 2 |
| Right | 17 | 7 |
| None in the lean table | 75 | 26 |

| Text level of the default feed | Outlets |
|---|---|
| Full articles | 51 |
| Partial text | 7 |
| Short excerpts | 88 |

Lean Right is the thinnest position. Balanced Start can still pick two Lean Right outlets (New York Post and The Washington Times), but only those two.

## Rules for inclusion

- **Only the publisher's own feeds.** A feed is listed only if the publisher offers it: linked from its own site, its RSS page, or a `<link rel="alternate">` in its pages, and served from the publisher's own domain or a feed host the publisher points to (Breitbart's own feed addresses redirect to FeedBurner, so its FeedBurner address is the one listed). No third-party generated feeds: no openrss.org, rss.app, Google News, or old FeedBurner mirrors the publisher no longer links. A unit test fails if a feed is on openrss.org, rss.app or Google News.
- **It must work.** HTTP 200 after redirects, an https address after redirects (the address stored is the final one), parses as RSS, Atom or JSON Feed, and has at least one item dated within the last 14 days.
- **One to four feeds per outlet**, chosen as the most useful sections (top stories, world, politics, national), never two addresses that end at the same feed.
- **Text level is measured, not assumed.** For each feed, the plain text of each item (the longest of description, `content:encoded`, Atom content or summary, and JSON Feed content, with markup removed) is averaged: `full` is 1,500 characters or more, `partial` 600 or more, `excerpt` less than 600.
- **Spread.** Within National, World, Politics and Opinion & Analysis, outlets from across the lean scale, including all the US outlets in the lean table that offer a working feed.
- **Size.** About 150 outlets. Fourteen outlets that passed the check were left out to keep the list short; see below.

## Checking it again

Run before each release, from the repository root:

```
python3 scripts/check_source_catalog.py
```

It uses only the Python standard library. It fetches every feed once (one retry on failure, a 15-second timeout, a short pause between requests, a generic user agent and no other identifying details), prints one line per feed (items, newest item date, average text length, measured text level) and a summary. It exits non-zero when any feed fails or has moved to a new address. A text level that differs from the catalog's is printed but does not fail the check. `--json out.json` also writes the results as JSON. To check a draft in the same format, pass its path.

When a feed fails: look at the publisher's site for its current feed address; if there is none, remove the feed (or the outlet, if it was its only feed) and add the outlet to "Left out" below. When a feed has moved, store the new address. Keep sources sorted by category, then name, and keep exactly one default feed per outlet. The unit tests in `Tests/NetNewsWireTests/SourceCatalogTests.swift` check the structure.

## How the app uses it

- `SourceCatalog` loads the file from the app bundle once. A missing or unreadable file gives an empty catalog and a log line; the picker then shows nothing.
- `SourceSelectionModel` is the picker's state: search, categories, selection, Balanced Start, coverage and subscribing. An outlet is marked Subscribed when any active account already has one of its feed addresses (compared without scheme, `www.`, fragment or trailing slash) or a feed whose home page is on its domain.
- Subscribing uses the same call as Add Feed, in the account Add Feed would use, at its top level. The default feed is named after the outlet ("The New York Times"); other feeds are named "Outlet: Section" ("The New York Times: World").
- Suggested leans are applied after subscribing by the existing mechanism (`StoryCoordinator` applies `SourceLeanSuggestions` whenever feeds are added and when a feed's home page becomes known), exactly as for a feed added by hand.

## For the owner: lean table domains

Three outlets in the catalog are in the lean table under a domain their feeds no longer use, so after subscribing they get no suggested lean until the table also lists the new domain. The picker still shows their lean, because it looks the outlet up by the catalog's `domain`. Suggested additions to `SourceLeanSuggestions.json`, each with the same position as the existing entry:

- `abcnews.com` (ABC News, Lean Left): ABC's feeds and site moved from `abcnews.go.com`.
- `dailymail.com` (Daily Mail, Right): the feeds redirect from `dailymail.co.uk`.
- `ms.now` (MS NOW, Left): MSNBC's new name and domain; the lean table's note already asks for it.

Breitbart (FeedBurner) and MarketWatch (`feeds.content.dowjones.io`) feeds are on other hosts; they get their lean once the first refresh supplies the home page, as for any feed added by hand.

## Left out

Outlets considered and left out, with the reason measured on 14 December 2026:

| Outlet | Lean table | Reason |
|---|---|---|
| CNN | Lean Left | Its feeds at `rss.cnn.com` are served over plain http after redirects; no https feed found. |
| The Wall Street Journal | Center | Its feeds (`feeds.a.dj.com`) answer, but the newest item is from January 2025. |
| Associated Press | Center | No public feed; the site refuses automated requests (403). |
| Reuters | Center | No public feed. |
| USA Today | Center | Its feeds refuse automated requests (HTTP 402). They may work in the app, but could not be verified. |
| The Telegraph | Lean Right | Same as USA Today (HTTP 402). |
| Newsweek | Center | The feed its pages link (`/rss`) returns 404. |
| Newsmax | Right | Feed requests timed out twice. |
| The Epoch Times | Right | No feed linked; the old feed addresses return web pages. |
| The Times (UK) | Lean Right | No feed found. |
| The Spectator (UK) | Lean Right | Its feed returns 404 since the move to `spectator.com`. |
| Salon | Left | Its feed answers but the newest item is from 5 November 2026. |
| C-SPAN | Center | Its feed returns 410 (gone). |
| National Post | — | Its feed address returns the home page. |
| NHK World | — | Newest item August 2026. |
| Science (AAAS) | — | Feed items have no dates; the site refuses automated requests. |
| Yahoo Finance, Barron's | — | Feed addresses return 404 or 401. |
| Chicago Tribune, The Denver Post, The Orange County Register | — | Feeds refuse automated requests (403). |
| San Francisco Chronicle, Houston Chronicle, The Dallas Morning News, The Atlanta Journal-Constitution | — | No feed linked from their sites; known addresses return 403 or 404. |
| Miami Herald | — | Feed requests timed out. |
| City Journal | — | No feed found (the address returns a web page). |
| The Motley Fool | — | Investment advice rather than news. |

Left out to keep the list short, although their feeds passed: Techmeme (an aggregator), 9to5Mac, Six Colors, Platformer, MedPage Today, NJ.com, Gothamist, Manchester Evening News, The Age (The Sydney Morning Herald is listed), The Baltimore Banner, Votebeat, Punchbowl News, The Texas Tribune and CalMatters (state rather than metro outlets).

Individual feeds dropped from outlets that are listed: Politico Playbook (items carry almost no text), MarketWatch Real-time Headlines (newest item June 2025), The Irish Times World, ABC News (Australia) World and The Boston Globe Metro (404), and Breitbart's Politics and World feeds (they redirect to the same feed as Top Stories).

Lean-table outlets not in the catalog because they are listed under another domain: `bbc.co.uk` and `bbci.co.uk` (BBC News is listed under `bbc.com`), and `guardian.co.uk` (The Guardian is listed under `theguardian.com`).

## The catalog

Text levels are listed per feed, in the same order as the feeds. Suggested lean is from the lean table by domain; "—" means the table has no entry.

### National

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| ABC News | US | Top Stories, World, Politics, U.S. | excerpt/excerpt/excerpt/excerpt | Lean Left |
| ABC News (Australia) | AU | Top Stories, Just In | excerpt/excerpt | — |
| Breitbart | US | Top Stories | excerpt | Right |
| CBC News | CA | Top Stories, Canada, World, Politics | excerpt/excerpt/excerpt/excerpt | — |
| CBS News | US | Top Stories, World, Politics, U.S. | excerpt/excerpt/excerpt/excerpt | Lean Left |
| CTV News | CA | Top Stories | excerpt | — |
| Daily Mail | GB | Home, News, U.S. | excerpt/excerpt/excerpt | Right |
| Democracy Now! | US | Headlines | partial | Left |
| Fox News | US | Latest, U.S., World, Politics | full/full/full/full | Right |
| Global News | CA | Top Stories, Canada, World | excerpt/excerpt/excerpt | — |
| HuffPost | US | U.S. News, Politics, World | excerpt/excerpt/excerpt | Left |
| Irish Independent | IE | News, World | excerpt/excerpt | — |
| MS NOW | US | Top Stories | full | Left |
| NBC News | US | Top Stories, World, Politics | excerpt/excerpt/excerpt | Lean Left |
| New York Post | US | Top Stories, News, Politics | excerpt/excerpt/excerpt | Lean Right |
| NewsNation | US | Top Stories, Politics | excerpt/excerpt | Center |
| NPR | US | Top Stories, World, Politics, Business | excerpt/excerpt/excerpt/excerpt | Lean Left |
| One America News | US | Top Stories | excerpt | Right |
| PBS News | US | Headlines, World, Politics | excerpt/excerpt/excerpt | Center |
| ProPublica | US | Articles | full | Lean Left |
| RNZ | NZ | National, World | excerpt/excerpt | — |
| RTÉ News | IE | News, World | excerpt/excerpt | — |
| SBS News | AU | Top Stories | excerpt | — |
| Sky News | GB | Home, World, UK, Politics | excerpt/excerpt/excerpt/excerpt | — |
| The Christian Science Monitor | US | Top Stories, USA, World | excerpt/excerpt/excerpt | Center |
| The Daily Beast | US | Top Stories | partial | Left |
| The Daily Caller | US | Top Stories | excerpt | Right |
| The Daily Wire | US | Top Stories | full | Right |
| The Globe and Mail | CA | Canada, World, Politics | excerpt/excerpt/excerpt | — |
| The Guardian | GB | US News, World, UK News, Opinion | partial/excerpt/partial/partial | Lean Left |
| The Independent | GB | Top Stories, World, UK, US | excerpt/excerpt/excerpt/excerpt | Lean Left |
| The Intercept | US | Top Stories | full | Left |
| The Irish Times | IE | News | excerpt | — |
| The New York Times | US | Top Stories, World, Politics, Business | excerpt/excerpt/excerpt/excerpt | Lean Left |
| The New Zealand Herald | NZ | Latest | excerpt | — |
| The Washington Post | US | National, World, Politics, Business | excerpt/excerpt/excerpt/excerpt | Lean Left |
| The Washington Times | US | Top Stories, Politics, World | excerpt/excerpt/excerpt | Lean Right |
| TheBlaze | US | Top Stories | full | Right |
| Time | US | Top Stories | full | Lean Left |

### World

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| Africanews | FR | Latest | excerpt | — |
| Al Jazeera English | QA | All News | excerpt | — |
| BBC News | GB | Top Stories, World, US & Canada, UK | excerpt/excerpt/excerpt/excerpt | Center |
| CNA | SG | Latest News, Asia | excerpt/excerpt | — |
| DW | DE | Top Stories, World, Germany | excerpt/excerpt/excerpt | Center |
| Euronews | FR | News | excerpt | — |
| Foreign Policy | US | Latest | excerpt | — |
| France 24 | FR | Top Stories, Europe, Americas | excerpt/excerpt/excerpt | Center |
| Haaretz | IL | News | excerpt | — |
| Radio Free Europe/Radio Liberty | CZ | Latest | excerpt | — |
| Semafor | US | Top Stories | full | Center |
| South China Morning Post | HK | World, China, Asia | excerpt/excerpt/excerpt | — |
| The Hindu | IN | News, International | excerpt/excerpt | — |
| The Japan Times | JP | News | excerpt | — |
| The Kyiv Independent | UA | News | excerpt | — |
| The Straits Times | SG | World, Asia | excerpt/excerpt | — |
| The Times of India | IN | Top Stories, World | excerpt/excerpt | — |
| The Times of Israel | IL | Top Stories | excerpt | — |
| UPI | US | Top News, World, U.S. | excerpt/excerpt/excerpt | Center |

### Politics

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| AlterNet | US | Latest | full | Left |
| Axios | US | Top Stories | full | Center |
| Common Dreams | US | News, Views | full/full | Left |
| Daily Kos | US | Front Page | excerpt | Left |
| Hot Air | US | Latest | excerpt | Right |
| Mother Jones | US | Top Stories, Politics | full/full | Left |
| PJ Media | US | Latest | excerpt | Right |
| Politico | US | Politics, Congress | full/full | Center |
| Raw Story | US | Latest | full | Left |
| RealClearPolitics | US | Articles | excerpt | Lean Right |
| RedState | US | Latest | excerpt | Right |
| Roll Call | US | Top Stories | full | — |
| The 19th | US | Latest | full | — |
| The Bulwark | US | Latest | full | — |
| The Daily Signal | US | Latest | full | Right |
| The Federalist | US | Latest | excerpt | Right |
| The Hill | US | News, Homenews, Policy | excerpt/excerpt/excerpt | Center |
| Townhall | US | Latest | excerpt | Right |
| Truthout | US | Latest | excerpt | Left |
| Washington Examiner | US | Top Stories, Politics | full/full | Lean Right |
| Washington Free Beacon | US | Latest | full | Right |

### Business

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| Bloomberg | US | Markets, Politics, Technology | excerpt/excerpt/excerpt | Center |
| Business Insider | US | Latest | full | — |
| CNBC | US | Top News, Economy, Finance | excerpt/excerpt/excerpt | Center |
| Fast Company | US | Latest | full | — |
| Financial Times | GB | Home, World, Markets | excerpt/excerpt/excerpt | Center |
| Forbes | US | Business | excerpt | — |
| Fortune | US | Latest | full | — |
| MarketWatch | US | Top Stories | excerpt | Center |
| Quartz | US | Latest | excerpt | — |
| The Economist | GB | Latest, The World This Week, Finance & Economics | excerpt/excerpt/excerpt | Center |

### Technology

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| 404 Media | US | Latest | full | — |
| Ars Technica | US | All Stories, Tech Policy, Science | partial/partial/partial | — |
| CNET | US | News | excerpt | — |
| Engadget | US | Latest | excerpt | — |
| MacRumors | US | Front Page | full | — |
| MIT Technology Review | US | Latest | full | — |
| Rest of World | US | Latest | excerpt | — |
| TechCrunch | US | Latest | excerpt | — |
| The Register | GB | Headlines | full | — |
| The Verge | US | Latest | partial | — |
| Wired | US | Top Stories, Business, Science | excerpt/excerpt/excerpt | — |
| ZDNET | US | Latest | excerpt | — |

### Science & Health

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| Carbon Brief | GB | Latest | full | — |
| Grist | US | Latest | full | — |
| Inside Climate News | US | Latest | excerpt | — |
| KFF Health News | US | Latest | full | — |
| Live Science | US | Latest | full | — |
| Nature | GB | News | excerpt | — |
| New Scientist | GB | Home, Health | partial/partial | — |
| Quanta Magazine | US | Latest | excerpt | — |
| Science News | US | Latest | excerpt | — |
| Scientific American | US | Latest | excerpt | — |
| Smithsonian Magazine | US | Latest | excerpt | — |
| Space.com | US | Latest | full | — |
| STAT | US | Latest | partial | — |

### Local & Regional

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| Chicago Sun-Times | US | Latest | full | — |
| Los Angeles Times | US | California, World & Nation, Politics | excerpt/excerpt/excerpt | Lean Left |
| Star Tribune | US | Local | excerpt | — |
| Tampa Bay Times | US | Top Stories | full | — |
| The Boston Globe | US | Top Stories | full | Lean Left |
| The Philadelphia Inquirer | US | Top Stories, News | full/full | — |
| The Seattle Times | US | Top Stories, Local | excerpt/excerpt | — |
| The Sydney Morning Herald | AU | Latest, World, Politics | excerpt/excerpt/excerpt | — |
| Toronto Star | CA | Top Stories | excerpt | — |

### Opinion & Analysis

| Source | Country | Feeds (default first) | Text level | Suggested lean |
|---|---|---|---|---|
| Commentary | US | Latest | excerpt | — |
| Foreign Affairs | US | Latest | excerpt | — |
| Jacobin | US | Latest | full | Left |
| Lawfare | US | Latest | full | — |
| National Review | US | Latest, The Corner | excerpt/excerpt | Right |
| New Statesman | GB | Latest | excerpt | — |
| Persuasion | US | Latest | full | — |
| Reason | US | Latest | full | Lean Right |
| Slate | US | Latest, News & Politics | excerpt/excerpt | Left |
| The American Conservative | US | Latest | full | Right |
| The American Prospect | US | Latest | full | Left |
| The American Spectator | US | Latest | full | Right |
| The Atlantic | US | Latest, Politics | full/full | Lean Left |
| The Conversation | US | U.S., Global | full/full | — |
| The Dispatch | US | Latest | excerpt | Lean Right |
| The Free Press | US | Latest | full | Lean Right |
| The Nation | US | Latest | excerpt | Left |
| The New Republic | US | Latest | full | Left |
| The New Yorker | US | Everything, News | excerpt/excerpt | Lean Left |
| The Week | US | Latest | full | — |
| UnHerd | GB | Latest | full | — |
| Vox | US | Latest, Politics | full/full | Lean Left |
| Washington Monthly | US | Latest | full | — |
