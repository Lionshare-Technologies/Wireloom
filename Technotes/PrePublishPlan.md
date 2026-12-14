# Wireloom: plan for the last work before the App Store

Started 14 December 2026. This is the owner's list of seven goals, turned into workstreams. `WireloomPlan.md` remains the record of how the app was built; this file covers only what is left before public release.

## Goals (owner, 14 December 2026)

1. Sidebar: Stories and Coverage Gaps come first among the smart feeds.
2. Today and All Unread are hidden by default, with a setting to show them.
3. Much better feed subscription: a list of known sources, and onboarding that guides people through subscribing to several.
4. AI Summary and Coverage Gaps use only the text in the feed by default. The AI Summary panel warns when that text is too thin to work from.
5. The warning has a button that lets the user allow Reader View text, behind a disclaimer they must accept.
6. A Subscriptions smart feed showing each feed's health: stale feeds, how much text the feed carries, whether Reader View is blocked.
7. iOS 27 style navigation on iOS.

Also: the build number goes up once (3 to 4) so TestFlight accepts the result.

## How the work is run

- I lead, hold this plan, design every visible change, merge branches into `wireloom`, and write the checklist.
- **Opus agents** do logic, data, wiring, tests and documentation. **Fable agents** do visual UI and UX only, from a written design.
- Each agent works in its own git worktree on a short-lived branch. The owner only ever pulls `wireloom`.
- Nothing compiles here. The owner runs `buildscripts/wireloom-pull.sh` and `buildscripts/wireloom-verify.sh` once at the end and pastes the report.
- One design approval before the Fable agents build: mock-ups of the new screens (section "Design approval"). Everything else is collected into the final checklist.

## Workstreams

### A. Sidebar order, defaults, and the Subscriptions entry (goals 1, 2, part of 6) — Opus

- Smart feed order: **Stories, Coverage Gaps, Starred, Today, All Unread, Subscriptions**. Subscriptions is last because it is a place to manage feeds, not a list of articles.
- Today and All Unread: registered default changes to hidden. The existing switches (Mac: Settings > Appearance; iOS: Settings > Sidebar) show them again; the switches are reordered to match the sidebar. Anyone who has already set a switch keeps their choice.
- Everything that assumed Today or All Unread is visible is checked: first-launch selection (becomes Stories), state restoration, the Go menu and keyboard shortcuts, Badge Count, widgets, intents, the introduction and the user guide.
- Subscriptions is a sidebar entry with no unread count. Selecting it shows the Subscriptions view in place of the article list. Workstream A adds the entry and the hosting with a plain placeholder; workstream F2 builds the real view.

### B. Feed text by default, Reader View text by consent (goals 4, 5) — Opus for logic, Fable for the views

- New setting **Use Reader View Text**, off by default, stored with the date the disclaimer was accepted. When off, AI Summary (article and story) and the Coverage Gap AI section load no pages at all and work from feed text only. This reuses the path Low Data Mode already takes.
- Clustering and coverage counts already use feed text only; they do not change.
- "Too little" means under 600 characters of plain text in the feed for an article (the same figure already used for a paywall teaser).
- The panel checks before anything is written and again on the result:
  - Article: warns when this article's feed text is short.
  - Story: warns when any source's feed text is short, with the count ("3 of 5 sources").
  - Coverage Gap AI section: the same check and the same warning.
- The warning carries a button, **Use Reader View Text…**, which opens the disclaimer. Accepting turns the setting on and, if a summary was on screen, offers to write it again. Cancelling changes nothing.
- The setting also appears in Settings > Stories. Turning it on there shows the same disclaimer; turning it off needs no confirmation.
- Stored summaries keep a note of which text they were written from, so an old Reader View summary is not passed off as feed-only and the reverse.
- The onboarding and settings wording that says pages are loaded is corrected. `privacypolicy.markdown` needs the same correction: drafted for the owner, not committed without approval.

Disclaimer (proposed wording, for the owner's approval):

> **Use Reader View Text for AI Summaries?**
>
> Wireloom will load each article's web page on this device and use its full text to write AI Summaries and Coverage Gap analysis, instead of only the text in the feed.
>
> Some publishers' terms of service do not allow their pages to be read or processed by automated tools or AI. Turning this on could violate the terms of service of some of your feeds. You are responsible for checking the terms of the sources you subscribe to.
>
> You can turn this off at any time in Settings > Stories.
>
> Buttons: **Cancel** (default) · **I Understand, Turn On**

When the summary provider is Claude, one sentence is added after the first paragraph: "That text is sent to Anthropic with your API key." (Private Cloud Compute: "That text is sent to Apple's Private Cloud Compute.")

Warning (proposed wording):

> **Limited source text.** Wireloom is working only from the text in the feed, which is short for 3 of 5 sources. This summary may be incomplete. **Use Reader View Text…**

### C. Feed health data (goal 6) — Opus

For each subscribed feed:

- **Activity.** Date of the newest article. *Stale* when there has been none for 30 days. The feed's last fetch response is shown when it is an error (404, 410 and so on).
- **Feed text.** Average length of the plain text of articles from the last 48 hours (when there are fewer than three, the ten most recent). *Full text* at 1,500 characters and up, *Partial* from 600, *Short excerpts* below 600, *No recent articles* when there is nothing to measure. The average is shown in words.
- **Reader View.** *Works*, *Blocked* or *Not tried yet*, with the date. Recorded whenever Reader View runs for an article of that feed (the user's own Reader View, or a summary with Reader View text on). Blocked means the site refused (401, 402, 403, 429, 451) or gave under 600 characters. A network failure records nothing. Wireloom never loads pages just to test a feed.
- **Overall.** *Needs attention* (stale, or the feed returns an error), *Limited* (active, short excerpts, and Reader View blocked or not tried), *Healthy* (everything else).

Stored in a new table in `Stories.sqlite3`; the existing Dinosaurs code is the model for the view model and for unsubscribing.

### D. Known sources (goal 3) — Opus for the catalog and logic, Fable for the views

- A catalog bundled in the app (`Shared/Stories/SourceCatalog.json`), not fetched from a server: about 100 to 150 well-known outlets, each with its name, site, one or more of the publisher's own feed addresses, a category, country and language. The suggested lean comes from the existing starter table by domain, not a second copy. Every feed address is checked from this machine (responds, parses, has recent articles) and the amount of text it carries is recorded.
- Only feeds the publisher itself offers. No scraped or third-party generated feeds.
- `Technotes/SourceCatalog.md` holds the method and the full table. **The owner reviews the catalog before release**, as with the lean table.
- A selection model: search, categories, choose many, a "balanced start" preset that picks sources across the lean scale, already-subscribed sources marked, subscribe to all chosen with progress and per-feed failures.
- Onboarding gains a **Choose Your Sources** step after the introduction. Add Feed gains **Browse Sources** beside the address field. Both use the same picker.

### E. iOS navigation (goal 7) — Fable, with Opus for wiring

Owner's answers (14 December 2026): a **tab bar app** (Stories, Coverage Gaps, Feeds, Subscriptions, Search), built with **Xcode 26 only**, so nothing that needs the iOS 27 SDK. The design is section 4 of `PrePublishDesign.md`. An Opus study of `SceneCoordinator` chooses the wiring before anything is built. On iOS, Subscriptions is a tab; on Mac it is a sidebar entry.

### F. The views — Fable, after design approval

- F1: the warning, the disclaimer and the settings switch (B).
- F2: the Subscriptions view on Mac and iOS (A, C).
- F3: the source picker in onboarding and Add Feed (D).
- F4: iOS navigation (E).

### G. Finish — lead

Merge, bump `CURRENT_PROJECT_VERSION` to 4, update `UserGuide.md`, `ReleaseNotes-Wireloom.md`, `KnownIssues.md` and `FinalChecklist.md` (one line per feature), draft the privacy policy change for approval.

## Order

1. Now, in parallel: B logic, C, D catalog and logic. A starts as soon as the iOS navigation question is answered, because it decides where Subscriptions lives on iOS.
2. Meanwhile: mock-ups of F1 to F4 for the owner.
3. After approval: F1 to F4 in parallel, each on files the others do not touch.
4. G, then one verify run on the owner's Mac.

## Design approval

One artifact with mock-ups of: the warning and disclaimer; the Subscriptions view (Mac and iPhone); the source picker (onboarding and Add Feed, Mac and iPhone); iOS navigation. Sent before any Fable agent changes the app.

## Open questions for the owner

1. iOS navigation: answered, see workstream E.
2. The disclaimer and warning wording above.
3. The Subscriptions symbol and the smart feed order.
4. The mock-ups of the screens in `PrePublishDesign.md`.

## Risks

- Nothing compiles here; expect fix rounds after the verify run.
- The catalog is an editorial product, like the lean table.
- A navigation change on iOS touches `SceneCoordinator.swift` (3,100 lines) and state restoration; it is the riskiest item and the one least able to be checked without a device.
