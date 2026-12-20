# Headline fixtures

Three labelled sets of news headlines with short lead excerpts, used by `FixtureClusteringTests` and `LinkingEvaluationTests` to measure clustering precision and recall:

| File | Articles | Events | Feeds | Use |
| --- | --- | --- | --- | --- |
| `headlines.json` | 92 | 36 | 14 | The original set. |
| `headlines-tuning.json` | 259 | 111 | 17 | Hard cases, used to choose the engine's rules and defaults. |
| `headlines-holdout.json` | 137 | 58 | 14 | Held out: written separately and not read while tuning, to check that the tuning carries over. |

Keep the held-out set out of tuning: change the engine against the other two, then look at its score. If a change is chosen because of its held-out score, the set is no longer held out, and a new one should be written.

## Provenance

Every headline and excerpt here was written for this test set. None is quoted from a real outlet. They are modelled on the kinds of events news outlets cover (central bank decisions, earthquakes, elections, layoffs, court rulings), but the events themselves are invented: the figures, quotes and outcomes did not happen. Companies, products and most people are fictional (Orbis Systems, Calloway Pharma, Elena Varga, the Evermore Grace). Where real institutions or places appear (the ECB, the Fed, Antofagasta), the event attributed to them is made up.

The feed IDs (`harbor-ledger`, `metro-wire` and so on) are fictional outlets and carry no lean labels.

## Format

- `baseDate`: the reference time. Each article's date is `baseDate + hours`.
- `event`: the ground-truth label. Articles with the same `event` should end up in the same story; everything else should not.
- `language`: articles in different languages are separate events (`quake-chile` and `quake-chile-es`), because the engine never compares across languages.

## Hard cases in the original set

- Same topic, different events: the ECB and Fed rate decisions on the same day; earthquakes in Chile and Turkey a day apart.
- Same event, very different wording: the market sell-off (`markets-*`), the canal grounding (`canal-*`).
- Near-duplicate wire copy: `volcano-1` to `volcano-3`.
- Unrelated stories sharing entities: Orbis layoffs, phone launch and earnings; Varga's flood visit and tax bill; the Santa Rosa wildfire and a Santa Rosa food festival; the Fed decision and a Fed history explainer.
- A follow-up outside the 72-hour window: `bridge-4`, labelled as its own event.
- Same event in other languages: Spanish (`quake-chile-es`) and French (`portugal-election-fr`).
- Single-article stories (`solo-*`).
- One feed publishing twice on the same story (`rail-1` and `rail-4`).

## Hard cases in the tuning set

All IDs start with `t-`. Feeds are fictional; `el-faro-austral` and `diario-meseta` write in Spanish, `le-courrier-alpin` in French.

- **Same topic, different events, close in time:** two court rulings on one day (`court-tax`, `court-age-checks`); quakes of 6.1 in Peru and 4.8 in Greece; the Australian and Canadian central banks a day apart; five daily market wraps (`markets-d1` to `markets-d5`); layoffs at two chipmakers in one week; a storm and a cyclone; two outages at the same cloud company three days apart; a US approval and an EU rejection of two different drugs; football and basketball results from one weekend, with scores as the only difference.
- **Daily digests:** morning briefings, "What we're watching today", "Live updates: Monday's top stories" and an outlet's named morning newsletter, each labelled as its own event per day, though they mention the day's big stories.
- **Chains:** a wildfire, an evacuation in another region and a power cut; a port strike, a rise in freight rates and a retailer's warning. Each middle event shares words with both ends.
- **Same event, very different headlines:** a ferry disaster (survivor's account, death toll, a question headline, the minister's response), a prime minister's resignation, a court ruling, a diamond heist, a health agency warning.
- **Feed boilerplate:** ten feeds each have one habit, on every article: a dateline with the outlet's name, a byline with "Staff Writer", "Listen to this article", "Updated 3:42 p.m.", "Photo: …", "Subscribe to our newsletter", "Sign up for …", "Read more at …", "This article first appeared on …".
- **Names and numbers:** full name and surname only ("Ilse Tovar", "Tovar", "Tovar's"); acronyms and full names ("WHO", "World Health Organization"; "IMF", "the Fund"); Flight 212 and Flight 418 of one airline two days apart; two different $2.4 billion takeovers.
- **Time:** distinct follow-ups 50 to 75 hours after the first event, each with its own label (an appeal, a caretaker government, an arrest, an aftershock, an investigation, a strike vote, a poll); late coverage of the same event 38 to 43 hours on, with the same label.
- **Short or generic:** headlines with an empty lead ("Tovar resigns", "Quake hits Peru"), and generic headlines ("The latest", "What happened today").
- **Other:** near-duplicate wire copy (`wire-dam`, `wire-recall`, `wire-satellite`); the same event in English and in Spanish or French, labelled apart; 33 single-article stories, many sharing a name or topic with a bigger event (a profile of a company in the news, an explainer on quake magnitudes, a column on central banks).

## The held-out set

All IDs start with `h-`. It was written to the same rules and covers the same kinds of difficulty, from different invented events, feeds and names. Its contents are deliberately not listed here.

## Adding cases

Keep entries invented rather than copied from real coverage, keep the event labels honest (when in doubt, give a hard case its own event), and update the README's list of hard cases.
