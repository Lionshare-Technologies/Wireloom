# Headline fixtures

`headlines.json` is a labelled set of news headlines with short lead excerpts, used by `FixtureClusteringTests` to measure clustering precision and recall.

## Provenance

Every headline and excerpt here was written for this test set. None is quoted from a real outlet. They are modelled on the kinds of events news outlets cover (central bank decisions, earthquakes, elections, layoffs, court rulings), but the events themselves are invented: the figures, quotes and outcomes did not happen. Companies, products and most people are fictional (Orbis Systems, Calloway Pharma, Elena Varga, the Evermore Grace). Where real institutions or places appear (the ECB, the Fed, Antofagasta), the event attributed to them is made up.

The feed IDs (`harbor-ledger`, `metro-wire` and so on) are fictional outlets and carry no lean labels.

## Format

- `baseDate`: the reference time. Each article's date is `baseDate + hours`.
- `event`: the ground-truth label. Articles with the same `event` should end up in the same story; everything else should not.
- `language`: articles in different languages are separate events (`quake-chile` and `quake-chile-es`), because the engine never compares across languages.

## Hard cases included

- Same topic, different events: the ECB and Fed rate decisions on the same day; earthquakes in Chile and Turkey a day apart.
- Same event, very different wording: the market sell-off (`markets-*`), the canal grounding (`canal-*`).
- Near-duplicate wire copy: `volcano-1` to `volcano-3`.
- Unrelated stories sharing entities: Orbis layoffs, phone launch and earnings; Varga's flood visit and tax bill; the Santa Rosa wildfire and a Santa Rosa food festival; the Fed decision and a Fed history explainer.
- A follow-up outside the 72-hour window: `bridge-4`, labelled as its own event.
- Same event in other languages: Spanish (`quake-chile-es`) and French (`portugal-election-fr`).
- Single-article stories (`solo-*`).
- One feed publishing twice on the same story (`rail-1` and `rail-4`).

## Adding cases

Keep entries invented rather than copied from real coverage, keep the event labels honest (when in doubt, give a hard case its own event), and update the README's list of hard cases.
