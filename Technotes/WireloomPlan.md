# Wireloom: build plan

## Context

Wireloom is a fork of NetNewsWire (MIT, Swift 6.2, macOS 15 / iOS 18, AppKit + UIKit) that keeps its interface and bring-your-own-feeds model and adds three features for seeing how different sources cover the same news:

1. **Story clustering**: articles from different feeds about the same event are grouped into a story.
2. **Source lean labels**: each feed carries a label on a 5-point Left to Right scale, set by the user, pre-filled from a small bundled starter table.
3. **Coverage Gaps**: stories covered mostly by one side of the user's labelled feeds.

Decisions already made: name **Wireloom**; macOS and iOS together; clustering on-device, with optional LLM summaries using the user's own API key; 5-point scale now, storage shaped so custom axes can be added later without a migration; **you build and test locally in Xcode** (this session is Linux with no Swift toolchain, so nothing compiles here).

Naming and design decisions (owner, 2026-12-04):

- The one-sided coverage feature is called **Coverage Gaps** everywhere: product, code, comments and docs. Do not use the term a competing product uses for it; the owner understands it to be a trademark.
- Logo: "The wired front page" (a tilted newspaper page with lean-coloured text lines and a cable plugged into it). Masters, export script and icon sets are in `Design/AppIcon/` on branch `design/app-icon`.
- Lean colours: blue to orange. Left `#1F4E9E`, Lean Left `#7FA3DB`, Center `#A39F94`, Lean Right `#E9A66B`, Right `#B9560F`. Dark mode needs its own set.
- Coverage bar: proportional segments (one segment per lean position, width by source count, unlabelled drawn hollow), always with a text summary beside it.
- The About screens carry no app icon credit.
- Flag wording, with this exact capitalisation: "Coverage Gap on the Right", "Coverage Gap in the Center" and "Coverage Gap on the Left", in the article's Coverage section and the gap card. Superseded on 2026-12-10 for rows (`Technotes/CoverageGapsDesign.md`): Coverage Gaps rows say "Right 0 of 5", and other lists show the gap symbol and side ("◐ Right") only where a path to the gap exists.
- Dark-mode lean colours (lighter, for dark backgrounds): Left `#4F86E8`, Lean Left `#9DBDF0`, Center `#B5B1A6`, Lean Right `#F2B77E`, Right `#E0762A`.
- Approved mock-ups for the timeline row, the article Coverage section and the feed lean picker are in the design review deck, summarised in the Phase 4 brief.
- Summaries: the user chooses Local (Apple's on-device model, where available), Claude (own API key) or Disabled, in an onboarding screen and in Settings > Stories. Nothing falls back from Local to Claude.
- Reader view runs on the device with Mozilla Readability; it contacts only the article's own site (confirmed with a firewall on 2026-12-06). The remote parser is not used.
- Organisation identifier: `io.lionsharetech.apps` (was `io.lionsharetech` until 2026-12-13; the owner's free personal team holds the `io.lionsharetech.Wireloom` bundle IDs). Bundle IDs (from 2026-12-14): both apps are `io.lionsharetech.Wireloom` (`BUNDLE_ID_PREFIX`), one App Store listing (Universal Purchase), SKU `WIRELOOM`; the first App Store Connect record (`io.lionsharetech.apps.Wireloom.iOS`, builds 1 and 2) was replaced. Extensions: iOS `.ShareExtension` and `.Widgets`, Mac `.MacShareExtension` and `.SubscribeToFeed` (an extension ID may add only one component to the app's); Debug adds `.Debug`. App groups, keychain group and iCloud container stay on `io.lionsharetech.apps`.
- Article list rows (owner's decisions, 2026-12-06 and 2026-12-07):
  - Stories and Coverage Gaps: no source name or logo. The story image (the article's image from its feed data, else another source's, never a logo) is at the left even when Thumbnails is None. The coverage line shares the first line with the date. Each story is listed by its most recent article, in the standard date order. Mark All as Read marks every source's article in the listed stories.
  - Other lists with Small thumbnails: a 76 pt logo slot at the left, at the top of the row; the 76 pt article image at the right, directly under the date line and never pushed down by the coverage line; small logos sit centred on a faint fill.
  - Large thumbnails: a faint fill behind the image so the image area always spans the row.
  - Choosing another source in a story's Coverage section changes only the article pane; the list and its selected row stay.
- Working rule: the lead designs any UI or UX change and gives the implementing agent a specification it can fully picture. Agents implement the design; they do not choose it.
- The owner approves every logo, design and style before it goes into the project.

Upstream's CONTRIBUTING.md rules out AI features, so none of this is proposed upstream. We keep `main` mergeable from upstream by putting new code in new packages and touching existing files as little as possible.

## Needed from you before Phase 0

- A GitHub repo for the fork (fork `Ranchero-Software/NetNewsWire` as `Wireloom`) that this session can push to. The container is ephemeral, so everything is pushed.
- Your reverse-DNS organisation identifier and Apple Team ID (go in the untracked `SharedXcodeSettings/DeveloperSettings.xcconfig`; placeholders until then).
- A Mac with Xcode 26.x and SwiftLint.

## How verification works without a compiler here

- **Build gates.** Each phase ends at a gate. You pull the branch and run one script, `buildscripts/wireloom-verify.sh` (SwiftLint `--strict`, then the macOS and iOS test plans using the existing `.github/*-ci-no-signing.xcconfig`, as `ci.yml` does). It writes a trimmed `verify-report.txt` of errors and failures that you paste back; agents fix and you re-run. Expect several rounds per gate: the project builds with warnings as errors and strict concurrency.
- **Gate 0 is a baseline**: you run the script on untouched upstream so later failures are known to be ours.
- **Between gates**, Sonnet agents do static checks: SwiftLint Linux binary if it installs, call sites checked against real signatures, leftover-branding greps, project-file consistency.
- `.github/workflows/ci.yml` is kept working so you can turn on GitHub Actions later.
- The clustering core is Foundation-only, so it could also be tested in this container if you later allow a Linux Swift toolchain. Not assumed.

## Architecture

New local packages under `Modules/` (SPM picks up files automatically, which avoids most `.xcodeproj` edits):

| Package | Depends on | Contents |
|---|---|---|
| `StoryKit` | Foundation only | `Story`, `StoryMember`, `LeanAxis` / `LeanPosition` (built-in axis `political-5`; labels stored as axis ID + position ID), `CoverageDistribution`, clustering engine, coverage gap rules, `TextEmbedder` protocol with a pure-Swift TF-IDF implementation |
| `StoriesDatabase` | RSDatabase, StoryKit | One app-wide `Stories.sqlite3` (stories span accounts): `stories`, `storyArticles`, `articleVectors`, `summaries`. Follows the `DatabaseTable` pattern in `Modules/ArticlesDatabase` |
| `StorySummarizer` | RSWeb, StoryKit | Optional LLM summaries; key held in Keychain via the existing credentials code |

Changes to existing code:

- **Lean label per feed**: add `leanAxisID`, `leanPositionID`, `leanSource` (`user` / `suggested`) to the `feedSettings` table using the existing ALTER-on-open pattern (`lastResponseCode` is the model). Files: `Modules/Account/Sources/Account/FeedSettingsDatabase.swift`, `FeedSettings.swift`, `Feed.swift` (`Feed.SettingKey`). Also written to and read from OPML as a custom attribute so labels survive export.
- **Pipeline hook**: a new shared `StoryCoordinator` (`Shared/Stories/`) observes `.AccountDidDownloadArticles` (posted by `Account.sendNotificationAbout`, with `newArticles` / `updatedArticles`) and clusters off the main actor. Model on `Shared/UserNotifications/UserNotificationManager.swift`. First launch backfills recent articles; old stories are pruned alongside article retention.
- **Smart Feeds**: "Stories" and "Coverage Gaps" as new `SmartFeedDelegate`s registered in `Shared/SmartFeeds/SmartFeedsController.swift`. They return each story's lead article, so the existing article timeline is reused. Needs a `FetchType` case in Account if the existing article-ID fetch does not fit.
- **Apple embedder**: `NaturalLanguage` sentence embeddings behind `TextEmbedder` in `Shared/Stories/`, falling back to TF-IDF for unsupported languages.

Clustering approach: compare only articles from different feeds, same language, within a rolling window (default 72 hours); similarity combines embedding cosine of title plus lead text with named-entity overlap; each new article joins the best story above a threshold or starts a new one; a periodic pass merges stories that have converged. Thresholds are tuned against a labelled fixture set of real headlines with precision and recall asserted in tests.

Coverage gap rule (initial): a story with at least 3 labelled sources where one side (Left + Lean Left, or Right + Lean Right) has none and the other has a clear majority. Tunable in settings. Replaced on 2026-12-10 by the rule in `Technotes/CoverageGapsDesign.md` (each side against the other two, the user's active sources, a lock until two sides have two labelled feeds).

UI (identical concepts on both platforms):

- Lean picker in the feed inspector (`Mac/Inspector/FeedInspectorViewController.swift`, `iOS/Inspector/FeedInspectorViewController.swift`), with "suggested" shown distinctly until confirmed, plus a bulk "label my feeds" screen.
- Timeline rows gain a small coverage bar and source count when the article belongs to a multi-source story (`Mac/MainWindow/Timeline/`, `iOS/MainTimeline/`).
- Article view gains a "Coverage" section (other sources grouped by lean, headline and excerpt, click to open) appended by `Shared/Article Rendering/ArticleRenderer.swift` so it works with every existing theme; optional summary shown there.
- Settings: clustering window, coverage gap sensitivity, LLM key and an explicit notice that article text leaves the device when summaries are on (off by default). Changed on 2026-12-06: summaries are a three-way choice of Local (Apple's on-device model, nothing leaves the device), Claude or Disabled, with Local preselected where the on-device model is available and Claude elsewhere. Nothing is sent unless the choice is Claude, a key is stored and the user chooses Summarize.

## Team structure

I lead, hold the plan, integrate branches, and personally (or through Fable agents) produce everything visual. Each workstream is an Opus lead, which delegates down:

| Agent | Model | Owns |
|---|---|---|
| Engine lead | Opus | `StoryKit`: clustering, coverage gaps, axis model, fixtures |
| Data lead | Opus | `StoriesDatabase`, `feedSettings` columns, OPML, `StoryCoordinator`, smart feed delegates |
| Platform lead | Opus | Rebrand plumbing, identifiers, secrets, verify script, project files |
| Summaries lead | Opus | `StorySummarizer` (Phase 5 only) |
| UI and assets | **Fable** | App icon, coverage bar, timeline cells, inspectors, settings screens, article-view HTML/CSS, widget. SVG masters first; PNG icon sets exported from them |
| Validators | Sonnet, spawned by each lead | Static checks, test review, branding greps, triage of your `verify-report.txt` |
| Writers | Haiku, spawned by leads or validators | Every user-visible string longer than a couple of words: UI copy, error messages, README, docs, release notes |

Each lead works on its own branch; I merge into `wireloom`. `main` stays a clean mirror of upstream. Since 2026-12-11 `wireloom` is the repository's default branch on GitHub; the fork link to NetNewsWire is kept so upstream changes can still be merged through `main`. On the same day the Wireloom history up to then was squashed into a single commit on top of `main`, so commit IDs from before 2026-12-11 no longer exist. `main` was brought up to upstream `597082109` (NetNewsWire 7.4b4) and merged into `wireloom` on 2026-12-13. In that merge the on-device reader view (Readability) moved into upstream's new `Modules/ArticleExtractor` package, and Mark as Read defaults to its third choice, "When opened or shown in the Timeline" since 2026-12-15, "When selected or scrolled past" before (upstream: "When selected"); upstream's Next Feed button stays hidden, as upstream has it.

## Phases

**Phase 0: Setup.** Attach and clone the fork, create `wireloom` branch, add the verify script, confirm how the Xcode project tracks files (synchronised folders, or edit the project file with the `xcodeproj` gem). *Gate 0: baseline upstream build passes on your Mac.*

Phase 0 findings (2026-12-03, upstream `211162614`):

- Remotes: `origin` is the fork (`friedITguy/Wireloom`), `upstream` is `Ranchero-Software/NetNewsWire`.
- The project uses synchronised folders (`Mac`, `iOS`, `Shared`, `Modules`, `Tests`, `Widget`, `xcconfig`, `Technotes`). A new source file under one of them needs no project edit, unless its target membership differs from the folder default: `Shared` has per-target exception sets, so check them when a new `Shared/` file must stay out of an extension or the widget.
- Packages under `Modules/` are discovered from the synchronised folder, but linking a product into a target is explicit. Each new package (`StoryKit`, `StoriesDatabase`, `StorySummarizer`) needs, per app target, an `XCSwiftPackageProductDependency`, a "in Frameworks" and a "in Embed Frameworks" `PBXBuildFile`, and entries in the target's `packageProductDependencies` and both build phases. `ArticlesDatabase` is the model to copy. This is a hand edit of `project.pbxproj`, done once per package.
- Package tests run only if listed in `NetNewsWire-CI.xctestplan` (`container:Modules/<Package>`). New package test targets must be added there. The iOS plan runs only `NetNewsWire-iOSTests`.
- **Gate 0 passed 2026-12-04**: lint, macOS tests and iOS simulator tests, on an Intel Mac with macOS 15.8.3, Xcode 26.2 and SwiftLint 0.65.1 (portable binary; Homebrew no longer ships Intel builds).
- **Gate 1 build check passed 2026-12-04**: lint, macOS tests and iOS simulator tests, with the rebrand and the new app icon. Launching both apps from Xcode with a free personal team is still to be confirmed by the owner.
- **StoryKit package tests passed 2026-12-04** on the owner's Mac (`swift test`, 79 tests in 9 suites). Fixture clustering measured precision 0.95 and recall 0.84 to 0.86. The full verify script (lint, macOS and iOS tests) passed with StoryKit merged. Phases 1 and 2 are complete; Phase 3 has not started.
- **Phase 3 build check passed 2026-12-04**: lint, macOS tests (including StoriesDatabase) and iOS tests. The owner reviewed and approved the starter lean table the same day. Gate 2 still needs the owner to confirm that stories form from real feeds (Debug > Show Story Counts on the Mac). The default text embedder is TF-IDF; the Apple sentence embedder is implemented but off until its thresholds are tuned.
- **Gates 1 and 2 passed 2026-12-04.** The Mac app builds, signs and launches as Wireloom with a free personal team (settings file must be plain text; see `WireloomLocalBuild.md`). With 10 labelled news feeds: 294 articles tracked, 234 stories, 24 multi-source stories, 2 coverage gaps; the OPML export carried all 10 labels. Clustering quality on real feeds has not been inspected yet, because there is no interface to read stories until Phase 4. The iOS app has not been launched.
- **Phase 4 merged 2026-12-05** after passing lint and both test plans on the first compile. The owner walked through the Mac app and approved: smart feed icons, the article-list coverage line, the article Coverage section, the Mac lean picker, the Feed Lean Labels sheet on Mac, the Stories settings, and the light and dark lean colours. **Awaiting the owner's review on iOS:** the iOS lean picker and the iOS Feed Lean Labels screen; the iOS app has not been launched at all.
- **Process change (owner, 2026-12-05):** no more per-phase gates. Phases 5 and 6 are finished as one piece of work, delivered on the single branch `wireloom`, with one verify run and one checklist for the owner at the end.
- **Phases 5 and 6 merged 2026-12-05**, uncompiled: optional AI summaries, the Top Stories widget, the first-run introduction, accessibility fixes, the Phase 4 loose ends, pipeline performance work and the documentation. What the owner needs to check is in `FinalChecklist.md`.
- `buildscripts/wireloom-verify.sh` matches `.github/workflows/ci.yml` (schemes, test plans, xcconfigs, flags). CI pins Xcode 26.6.

**Phase 1: Rebrand** (Platform lead + Fable + Haiku). Runs in parallel with Phase 2.
- Identifiers in `xcconfig/` (`ORGANIZATION_IDENTIFIER`, bundle IDs, app groups), both entitlements files, and the hardcoded ones: iCloud container in `CloudKitAccountDelegate.swift`, widget kinds in `Shared/Widget/WidgetDataEncoder.swift`, BGTask ID in the iOS Info.plist, theme ID in `ArticleTheme.swift`.
- URL scheme `wireloom`, user agent, `Shared/HelpURL.swift`, display names and strings.
- Sparkle: point `SUFeedURL` at nothing and disable update checks until you have a release channel.
- Feedly, Inoreader and the Mercury reader view need NetNewsWire's private keys: hide them unless keys are supplied via `buildscripts/updateSecrets.sh`.
  (Changed 2026-12-06, branch `finish/reader-view`: the reader view now runs on the device with Mozilla Readability, needs no keys and is available in every build.)
- New app icon (SVG first) for Mac, iOS and Widget asset catalogs; About screen credits NetNewsWire; LICENSE kept.
- *Gate 1: both apps launch as Wireloom, existing tests pass.*

**Phase 2: Engine** (Engine lead). `StoryKit` with tests and the headline fixture set. Checked at Gate 2.

**Phase 3: Data and pipeline** (Data lead). `StoriesDatabase`, lean columns, OPML attribute, `StoryCoordinator`, Apple embedder, starter lean table (`Shared/Stories/SourceLeanSuggestions.json`, keyed by domain, roughly 50 to 100 well-known outlets, our own compilation with the method written up; **you review it before it ships**), a debug menu item reporting story counts. *Gate 2: all tests pass, stories form from your real feeds.*

**Phase 4: UI** (Fable, with Data lead for wiring). Lean picker and bulk labelling, Stories and Coverage Gaps smart feeds, timeline coverage bar, article Coverage section, settings. Mac and iOS built side by side from shared view models. *Gate 3: full feature walkthrough on both platforms.*

**Phase 5: Optional summaries** (Summaries lead). Anthropic Messages API with the user's key, model selectable, cached per story in `summaries`, off by default. *Gate 4.*

**Phase 6: Polish and release prep.** Widget for top stories, first-run flow that explains labels, accessibility (coverage bar must not rely on colour alone; VoiceOver labels), performance on large libraries, docs and README, signing and distribution setup for whichever channel you choose. *Gate 5: release candidate.*

## End-to-end verification (Gate 3 onward, on your Mac)

1. `buildscripts/wireloom-verify.sh` passes: lint, macOS tests, iOS simulator tests.
2. Import an OPML of 15 or more outlets across the spectrum; starter labels appear as suggested; change one and confirm it persists across relaunch and OPML export and re-import.
3. Refresh; "Stories" lists multi-source stories; open one and check the Coverage section lists the right articles and the bar matches the labels.
4. Unsubscribe every right-leaning feed, refresh, and confirm stories move into "Coverage Gaps".
5. With no API key, confirm no network requests beyond feed fetching; add a key, enable summaries, confirm a summary appears and is cached.
6. Repeat 2 to 4 on the iOS simulator.

## Risks

- **No compiler in the loop** is the main one: more fix rounds at each gate, mitigated by small packages, heavy tests and static checks.
- **Clustering quality** on short RSS excerpts; the fixture set and thresholds are where the Engine lead's time goes.
- **The starter lean table is an editorial product**; it stays small, documented, clearly marked as suggestions, and yours to approve.
- **Name**: Wireloom showed no hits in web and App Store searches; that is not trademark clearance.
