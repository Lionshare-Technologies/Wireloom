# Wireloom AI Summary: design specification

Status: revision 2. The owner approved the design with changes on 7 December 2026; this revision applies them (summary in section 11). Nothing in the repository has been changed.
Date: 7 December 2026. Mockups: `mockups.html` in this folder.

---

## 1. What I checked first

### 1.1 Apple's current design language (verified on the web, 7 Dec 2026)

| Fact | Source | Confidence |
|---|---|---|
| Current releases are iOS 27.2, iPadOS 27.2 and macOS 27.2 "Golden Gate" (released 26 Oct 2026). iOS 27.3 was forecast for mid-December; I could not confirm it has shipped. | Apple developer release notes, MacRumors, TidBITS | Verified (27.2); unverified (27.3) |
| The design language is still Liquid Glass, introduced in the 26 releases and refined in 27: glass diffuses busy content better, has a darker edge and brighter highlights, and the user gets a system transparency slider from "ultra clear" to "fully tinted". Glass adapts to Reduce Transparency and Increase Contrast. Apps that use system components get this without recompiling. | MacRumors summary of Apple's WWDC26 material | Verified |
| When content scrolls under floating bars, iOS 27 shows a uniform bar background automatically for standard toolbars. macOS 27 has a unified toolbar across the top, sidebars that run to the window edge, and one consistent window corner radius. | Same | Verified |
| Human Interface Guidelines, Materials: "Don't use Liquid Glass in the content layer." Glass is for controls and navigation that float above content (bars, sidebars, sheets, popovers). Content uses standard materials and fills. Use glass on custom controls "sparingly". The page's last change-log entry is September 2025. | Apple HIG (Materials) | Verified |
| Human Interface Guidelines, Generative AI (updated 8 June 2026): say clearly where AI is used; say that output may contain errors; give "specific, reassuring feedback during generation" rather than "Processing…"; on failure, plain language and a clear next step; let people retry and dismiss; for server models, minimise what is shared and say that it is sent. | Apple HIG (Generative AI) | Verified |
| The on-device model's context window is 4,096 tokens per session. `SystemLanguageModel.contextSize` (added in the 26.4 SDK) reports it at run time. I found nothing saying 27 enlarged it. | Apple documentation and tech note TN3193 | Verified (4,096); no evidence of change |
| iOS 27's Foundation Models framework adds `PrivateCloudComputeLanguageModel`, Apple's larger model running on Private Cloud Compute. Researched in detail for this revision: see section 9b. | Apple Foundation Models documentation | Verified from Apple's documentation, with gaps listed in 9b.4 |
| On iOS, iPadOS and macOS 27, "Apple Intelligence is on by default and can't be turned off"; the "not enabled" state exists only on the 26 releases. | Apple, "Detecting available Apple Foundation Models" | Verified |

### 1.2 The app today (read in the repository)

- The summary is HTML inside the article web view's Coverage section, so an article with one source cannot be summarised, and the summary cannot use system materials, motion or accessibility.
- Requests send headlines and feed excerpts only (`SummaryPrompt`, `SummaryLimits`), never page text. Nothing streams.
- One summary per story is cached in the `summaries` table. There is no per-article summary.
- The reader view already extracts page text on the device (`ReaderViewExtraction`, `ReadabilityResult.textContent`), contacting only the article's own site.
- Privacy gate: `StorySummaryController.requestSummary(for:)` is the only place a request starts.

---

## 2. The recommended design in one paragraph

A **Summarize** button joins the article toolbar on every platform, next to Reader View. Pressing it opens one native **AI Summary panel** (a sheet on iPhone, a popover on iPad and Mac) and starts writing at once: the **story** summary when the article was opened from Stories or Coverage Gaps, the **article** summary from any other list. A setting, on by default, can turn the automatic start off. The panel is a system container (Liquid Glass on 26 and later, standard material on iOS 18 and macOS 15) holding plain content: a two-segment **Article | Story** switch (only when the story has two or more sources), then the summary for that scope in whatever state it is in. Switching to the other scope never starts anything by itself; it shows that scope's stored summary or its Summarize button. Text streams in as it is written. A story summary has three parts: what happened, what the sources agree on, and how coverage differs by side, followed by a credited source list with lean labels. There are four ways to write summaries: **Local**, **Private Cloud Compute**, **Claude**, or **Disabled**. Nothing about the summary is drawn inside the web view any more, apart from one text link in the Coverage section.

### Why native, and why a panel

| Option | Verdict |
|---|---|
| **Native panel (sheet / popover). Recommended.** | System glass, system motion, Dynamic Type, VoiceOver, Reduce Motion and right-to-left all come from the system. One SwiftUI view serves three platforms. Independent of the article theme. Works for single-source articles. Costs no layout space. |
| Card inside the article web view (today's approach, restyled) | Inline with reading, but it must look right in every user theme, cannot use system materials or haptics, needs hand-built accessibility, and streaming means script injection on every token. The polish ceiling is low. Rejected. |
| Native card above the article that scrolls with it | The right idea on iOS (a subview of the web view's scroll view) but macOS's WKWebView exposes no scroll view, so the Mac would need a different design. Rejected for inconsistency. |
| Mac: trailing inspector column instead of a popover | A fourth column in a three-pane window squeezes the article (minimum detail width is 384 pt) to show about 150 words. Rejected; revisit only if summaries grow much longer. |

---

## 3. Entry points

**The starting rule (owner's decision, revision 2).** A summary starts only when the user presses **Summarize** in the toolbar, or chooses a command or button named **Summarize Article** or **Summarize Story**. Nothing else starts one: not opening an article, not opening the panel on a stored summary, not switching between Article and Story, not a summary going out of date. With Claude or Private Cloud Compute chosen, pressing Summarize therefore sends text; the settings and onboarding wording says exactly that (section 10).

### 3.1 Toolbar button (all platforms)

- Visible label on Mac: **Summarize**. Tooltip and accessibility label: **Summarize Story** in Stories and Coverage Gaps, **Summarize Article** elsewhere, because that is what a press does there. Symbol: `text.line.3.summary`; if the symbol does not exist at run time, `sparkles` (see 12.2). Never `apple.intelligence`, which stands for Apple's own feature.
- Position: immediately after Reader View, in every arrangement of the bar.
  - iPhone: bottom toolbar. Order becomes Read, Star, Next Unread, Reader View, **Summarize**, Share. On iOS 27 set `visibilityPriority = .standard`. On iOS 18 it joins the existing flexible-space layout.
  - iPad: the same bar button item in the article's bar (horizontal or vertical).
  - Mac: new `NSToolbarItem` (identifier `summarize`) in the default toolbar after `readerView`, bordered style. It is user-customisable like the others.

**Which scope a press opens on**

| The article is shown from | Panel opens on | Starts (when nothing is stored for that scope) |
|---|---|---|
| The **Stories** or **Coverage Gaps** list | **Story** | the story summary |
| Any other list: Today, All Unread, Starred, a feed, a folder, search results | **Article** | the article summary |

- "Shown from" means the list selected in the sidebar of that window or scene at the moment of the press (`isStoryFeed` is true for the selection). Choosing another source in the Coverage section while in Stories or Coverage Gaps replaces the article but keeps the list, so it is still **Story**. A search run while in Stories shows search results, which is another list: **Article**.
- Both lists contain only stories with two or more sources (`StoryFeedKind` draws both from `multiSourceStories`; checked in `Shared/SmartFeeds/StoryFeedDelegates.swift` and `StoryCoordinator`). If the story has nevertheless dropped to one source by the time of the press (a feed was removed, the story was regrouped), the press falls back to **Article**.
- Stored summary for that scope: it is shown. Nothing is generated or sent.
- A request already running for either scope: the panel opens on that scope and shows its progress.
- **Stop** is in the status row from the first frame.
- Exceptions: the one-time confirmation (5.1b), and the setting below.

**Setting: “Start Summarizing Immediately when the AI Summary button is pressed.”** (Settings > Stories, default on; wording in 10.1b). It governs only what the toolbar press does after the panel opens.

| | Setting on (default) | Setting off |
|---|---|---|
| Toolbar press, nothing stored for the scope | Opens on the scope from the table above and starts | Opens on the same scope in its idle state (5.1); the user presses **Summarize Article** or **Summarize Story** |
| Toolbar press, summary stored | Shows it | Shows it |
| ⌘Y, ⇧⌘Y, long-press menu, timeline context menu, Coverage section link | Start their named scope | **Also start.** They name the scope and the action in words, so choosing one is the request. |

The setting never means summarising when an article is merely opened or selected. No setting in Wireloom does that, and the spec does not provide for it.

**Switching to the other scope does not start it (recommended; open decision A).** Selecting the other segment shows that scope's stored summary, or its idle state (5.1) with its Summarize button. The owner's rule is about the press; a segmented control is a view switch, and people flip it to look. In Stories this means the Article side waits; elsewhere the Story side waits, which matters more because a story summary loads up to twelve (by setting, up to twenty) publishers' pages. Alternative, not chosen: the other scope starts when its segment is first selected. It saves one tap, but it makes a navigation control spend the user's credit or daily limit, and it would fire when someone only wants to see whether a summary exists.

- Button states:

| State | Appearance | Accessibility value |
|---|---|---|
| No summary | Symbol, standard bar tint | none |
| Working (either scope) | Same symbol with `.symbolEffect(.variableColor.iterative)`; static with Reduce Motion | "Summarizing" |
| A summary exists for this article or its story | Same symbol, tinted with the app accent colour | "Summary available" |
| No article selected, or the article has no link and no text | Disabled | |
| Summaries Disabled | iPhone and iPad: the item is not in the bar. Mac: the item stays (toolbars are user-arranged) but is disabled, with tooltip "AI summaries are off. Turn them on in Settings > Stories." | |

- iPhone and iPad long-press, Mac toolbar item's menu-form: a menu with **Summarize Article** and, when the story has two or more sources, **Summarize Story**. Each opens the panel on its scope and starts if nothing is stored for it, whatever the setting.

### 3.2 Menus and keyboard

- Mac menu bar, Article menu, directly under "Show Reader View", in their own group:
  - **Summarize Article** ⌘Y
  - **Summarize Story** ⇧⌘Y (disabled when the story has fewer than two sources)
  Each opens the panel on its own scope and starts that scope directly if nothing is stored for it; if a summary is stored it is shown and not regenerated. With summaries Disabled both items stay visible and dimmed.
- iPad (hardware keyboard and the iPadOS menu bar): the same two commands and shortcuts through `KeyboardManager`.
- Timeline context menu (Mac right-click, iOS long-press on a row): **Summarize Article** and **Summarize Story**, in a group after "Open in Browser". Choosing one selects the article, opens the panel on that scope and starts.

### 3.3 The Coverage section link

> **Changed on 2026-12-16.** The link is now a button under the Coverage section's plot, with the same two titles and the same behaviour. Beside **Show Details** it is the plain button; on its own it is tinted with the theme's link colour.

The HTML summary block is removed. In its place, as the first line of the Coverage section, is one link in the theme's own link style:

- **Summarize Story** when no story summary is stored
- **Show Story Summary** when one is

It opens the native panel on Story and, for the first wording, starts the story summary (the link names the action). With summaries Disabled the line is absent.

---

## 4. The panel container

One SwiftUI view, `SummaryPanelView`, hosted three ways.

| | iPhone (and iPad in compact width) | iPad, regular width | Mac |
|---|---|---|---|
| Container | Sheet, `UISheetPresentationController` | Popover anchored to the Summarize bar item | `NSPopover` shown relative to the toolbar item, behaviour `.semitransient` |
| Size | Detents `.medium` and `.large`; opens at `.medium`; opens at `.large` when Dynamic Type is an accessibility size | Width 400 pt; height fits content, minimum 240, maximum 680 | Width 400 pt; height fits content, minimum 220, maximum 640; height changes animate |
| Behaviour | `largestUndimmedDetentIdentifier = .medium` so the article stays readable and scrollable behind it; grabber visible; scrolling the content at `.medium` expands to `.large` | Tapping outside closes it | Clicking elsewhere in the window closes it; Escape closes it |
| Material, 26 and later | The system's Liquid Glass sheet (floating and inset at `.medium`, opaque at `.large`). No custom background. | System glass popover | System glass popover |
| Material, iOS 18 / macOS 15 | Standard sheet on `systemBackground` | Standard popover material | Standard popover material |

We add **no** glass of our own. Inside the container everything is content: text, system fills and system controls.

If the user moves to another article while the panel is open, the panel's content cross-fades (0.2 s opacity) to that article's state. A request in flight carries on and its result is stored.

### 4.1 Layout skeleton (top to bottom)

Margins: 20 pt horizontal on iPhone and iPad, 16 pt on Mac. Vertical gap between blocks: 20 pt. All corner radii are continuous.

1. **Header.**
   - Sheet: inline navigation title **AI Summary**. Trailing bar items, in order: More (`ellipsis`), Close (`xmark`, `Button(role: .close)` where available). The system draws them as glass buttons on 26 and later.
   - Popover: a 44 pt row (36 pt on Mac): **AI Summary** in `.headline` at the leading edge; More (`ellipsis.circle`, borderless) at the trailing edge. No close button.
   - More menu: **Summarize Again** (`arrow.clockwise`; only when a summary or an error is shown), **Copy Summary** (`doc.on.doc`), **Share Summary…** (`square.and.arrow.up`; shares the text followed by the attribution line and the article link), divider, **Stories Settings…** (`gearshape`).
2. **Scope switch.** A system segmented control, full width, segments **Article** and **Story**. Present only when the story has two or more sources. Each scope keeps its own state; switching never starts anything.
3. **Notices** for the current scope (section 6), if any.
4. **State content** (section 5).
5. **Attribution** (done states only), then 20 pt bottom padding.

### 4.2 Type, colour, shape

Text styles (all scale with Dynamic Type on iOS and iPadOS; the Mac column is the fixed macOS size of the named style):

| Role | iPhone and iPad | Mac |
|---|---|---|
| Lead sentence | `.title3`, semibold (20) | `.title2`, semibold (17) |
| Summary text, bullets, side text | `.body` (17), line spacing +2 | `.title3` (15), line spacing +2 |
| Section header | `.subheadline`, semibold, `.secondary` (15) | `.body`, semibold, `.secondary` (13) |
| Source name in a row | `.subheadline` (15) | `.body` (13) |
| Lean name, status words, footnotes, attribution | `.footnote` (13), `.secondary` | `.callout` (12), `.secondary` |
| Timestamp | `.caption` (12), `.tertiary` | `.subheadline` (11), `.tertiary` |
| State title (idle, error) | `.title3`, semibold | `.title2`, semibold |
| State message | `.subheadline`, `.secondary` | `.body`, `.secondary` |

System font throughout (no custom face). Colours are semantic (`.primary`, `.secondary`, `.tertiary`, `Color(.quaternarySystemFill)` / `NSColor.quaternarySystemFill`, the app accent). The only fixed colours are the five lean colours, used for small marks and never for text:

| | Left | Lean Left | Center | Lean Right | Right |
|---|---|---|---|---|---|
| Light | #1F4E9E | #7FA3DB | #A39F94 | #E9A66B | #B9560F |
| Dark | #4F86E8 | #9DBDF0 | #B5B1A6 | #F2B77E | #E0762A |

Shapes: cards and notices 16 pt radius; coverage bar 6 pt high, 3 pt radius; lean dot 10 pt circle (unlabelled: 10 pt ring, 1.5 pt stroke, `.tertiary`); side bar 3 pt wide, 1.5 pt radius; primary button: capsule, `.controlSize(.large)`, full width.

Primary button style: `.glassProminent` on 26 and later, `.borderedProminent` before, tinted with the app accent. Secondary buttons: `.bordered`, capsule. This is the one place we opt a custom control into glass, which the guidelines allow for "the most important functional elements".

---

## 5. States

Each scope (Article, Story) is in exactly one of these.

### 5.1 Idle (nothing running, nothing stored)

Since a press on Summarize now starts a summary, the idle state is no longer the first thing people see. It remains, unchanged in layout, for these cases:

- **The other scope.** After a press started one scope, switching to the other shows its idle state when nothing is stored for it: Article in Stories and Coverage Gaps, Story elsewhere. Switching segments never starts anything.
- **After Stop**, in either scope.
- **“Start Summarizing Immediately when the AI Summary button is pressed.” is off**: the toolbar press opens here.
- After the provider was changed with nothing stored, and the **one-time confirmation** (5.1b).

Layout: top-aligned, 24 pt above, 16 pt between elements, text centred:

1. Symbol, 36 pt, hierarchical, `.secondary`: the Summarize symbol.
2. Title: **Summarize This Article** / **Summarize This Story**.
3. Message (see table).
4. Story scope only: the existing coverage bar (6 pt high, full width) and under it, `.footnote` `.secondary`, the existing coverage line, for example "5 sources · 2 Left · 1 Center · 2 Right".
5. Primary button: **Summarize Article** / **Summarize Story**.
6. Provider line, `.footnote` `.secondary`, symbol then text.

| Provider | Scope | Message | Provider line |
|---|---|---|---|
| Local | Article | Wireloom reads this page in Reader View and writes a short summary on this device. | `lock.fill` On this device. Nothing is sent to an AI service. |
| Local | Story | Wireloom reads all %d sources in Reader View, then writes what happened and how coverage differs, on this device. | same |
| Private Cloud Compute | Article | Wireloom reads this page in Reader View and sends that text to Apple's Private Cloud Compute, where Apple's larger model writes a short summary. | `cloud` Sent to Apple's Private Cloud Compute. No key, no charge. |
| Private Cloud Compute | Story | Wireloom reads all %d sources in Reader View and sends that text, with source names and your lean labels, to Apple's Private Cloud Compute, where Apple's larger model writes the summary. | same |
| Claude | Article | Wireloom reads this page in Reader View and sends that text to Anthropic, where %@ writes a short summary. | `key.fill` Uses your Anthropic API key. Billed to your account. |
| Claude | Story | Wireloom reads all %d sources in Reader View and sends that text, with source names and your lean labels, to Anthropic, where %@ writes the summary. | same |

`%@` is the model for that scope: **Model for Articles** in Article scope (default Claude Sonnet 5.5), **Model for Stories** in Story scope (default Claude Opus 5.5). When a story has more sources than the Sources per Story limit: "…reads %d of this story's %d sources…".

After **Stop**, one extra `.footnote` `.secondary` line sits under the provider line: "Stopped. Nothing was written." If Stop came while pages were still being read with Claude or Private Cloud Compute, it reads "Stopped before anything was sent."

Variants of idle that replace the button:

- **Claude chosen, no key stored**: error layout 5.6 "Add Your Anthropic API Key". Nothing is sent.
- **Local chosen, model unavailable**: error layout 5.6 with the reason. Never offers to send this request to Claude or Private Cloud Compute; it offers Stories Settings, where the user can change the choice themselves.

### 5.1b One-time confirmation (recommended for one group only)

Onboarding and Settings now state plainly that pressing Summarize sends text (section 10), and someone who picks Claude or Private Cloud Compute under that wording has agreed to it. For them a confirmation on first use would be the kind of extra gate decision 7 removed, so there is none.

The exception is people whose choice was already **Claude before this version**. They agreed to "headlines and excerpts, sent when I choose Summarize in the Coverage section"; they have not agreed to full page text, sent by a toolbar press. For them only, the first press on Summarize (or first Summarize command) opens the panel in the idle layout and does not start:

- Title: **Summaries Now Use the Full Article**
- Message: "Wireloom now reads each page in Reader View and sends that full text to Anthropic, instead of headlines and excerpts. From now on, pressing Summarize sends the article straight away."
- Primary button: **Summarize Story** in Stories and Coverage Gaps, **Summarize Article** elsewhere (the scope rule in 3.1). Secondary: **Open Stories Settings**.

Choosing the primary button records the agreement and starts. After that, presses behave as in 3.1. The agreement is also recorded if the user selects Claude again in Settings, where the new wording is shown. If the owner prefers no exception, the cost is that upgraded Claude users' first press sends full text they were never told about.

### 5.2 Reading (fetching reader text)

- **Article**: a status row (spinner, then **Reading the article…**, trailing borderless **Stop**), then four placeholder text lines (`.redacted(reason: .placeholder)`, 40% opacity). This is the first thing shown after a press on Summarize outside Stories and Coverage Gaps; inside them the first thing shown is the Story reading state below. Reading always comes before sending, so Stop during this state means nothing has gone to Anthropic or Apple.
- **Story**: status row **Reading sources… %d of %d** with **Stop**; under it a linear `ProgressView(value:)`; then the source list (the same card as in 5.5) with a trailing state per row: spinner while loading, `checkmark` (`.secondary`) when read, **Excerpt only** or **Not read** when the page could not be read (see 6.2). Up to four pages load at once. Rows are in the order the summary will credit them.

On-device, long input adds a second counted stage with the same layout: **Summarizing sources… %d of %d** (see 9.2).

### 5.3 Writing (streaming)

- Status row: the Summarize symbol with `.symbolEffect(.variableColor.iterative)`, then **Writing on this device…** (Local), **Apple's cloud model is writing…** (Private Cloud Compute) or **%@ is writing…** (Claude; the model for this scope), trailing **Stop**.
- Under it the summary appears in its final layout as text arrives. Text is appended as received, with no per-word animation. While streaming, a `.secondary` `ellipsis` symbol with `.symbolEffect(.variableColor.iterative)` follows the last word. Section headers appear when their first word arrives.
- On Mac and iPad the popover grows with the text up to its maximum height, then the content scrolls and stays pinned to the newest line unless the user has scrolled up.
- **Stop** cancels and returns to the previous state (idle, or the stored summary). Partial text is discarded.

### 5.4 Article summary (done)

1. Lead sentence: one sentence, the main point.
2. Section header **Key Points**, then three or four bullets. Bullet mark: 5 pt `.secondary` dot, text indented 14 pt, 8 pt between bullets.
3. Attribution (5.7).

Target length: under 110 words.

### 5.5 Story summary (done)

1. Lead sentence: what happened, one sentence.
2. Section header **Sources Agree**: two or three bullets of facts every source read reports.
3. Section header **How Coverage Differs**: one row for each side that has at least one source read, in the order Left, Center, Right (the app's existing three sides: Left is Left plus Lean Left; Right is Lean Right plus Right).
   - Row: at the leading edge a 3 pt bar in the side's colour, the full height of the row (Left #1F4E9E / #4F86E8, Center #A39F94 / #B5B1A6, Right #B9560F / #E0762A); 12 pt gap; then a first line with the side's name (**Left**, **Center**, **Right**; section-header size, semibold, `.primary`) followed by its source names (`.footnote`, `.secondary`, one line, truncating); then one or two sentences in summary text style. 14 pt between rows.
   - If only one side was read, or the model finds no meaningful difference, the rows are replaced by one line in `.secondary` summary text: **The coverage does not differ in a meaningful way.**
   - Unlabelled sources count toward "Sources Agree" and are listed under Sources, but have no side row.
4. Section header **Sources**, then a card (16 pt radius, quaternary fill, 14 pt padding):
   - the coverage bar and coverage line, as in idle;
   - one row per source, minimum height 44 pt (28 pt on Mac), hairline separators: lean dot, source name, then trailing the lean name ("Lean Left", or "Unlabelled") and a `chevron.forward` (`.tertiary`). The article being read shows **This article** instead of a chevron. A row that was not fully read shows **Excerpt only** or **Not read** in place of the lean name's position, with the lean name moved under the source name.
   - Choosing a row opens that source's article (same behaviour as a Coverage section link) and closes the panel.
5. Attribution (5.7).

Target length: under 170 words of summary text.

### 5.6 Could not summarise (errors)

Layout, top-aligned with 24 pt above: symbol (36 pt, `.secondary`), title, message, then buttons stacked (primary first). The message always says what happened and what to do; it never shows a status code.

"Article" becomes "story" in story scope. `[S]` = **Open Stories Settings**, `[T]` = **Try Again**.

| Case | Symbol | Title | Message | Buttons |
|---|---|---|---|---|
| Claude, no key | `key` | Add Your Anthropic API Key | Claude summaries use your own Anthropic API key. Add it in Stories settings. Nothing has been sent. | [S] |
| Claude, key rejected (401) | `key.slash` | API Key Not Accepted | Anthropic did not accept your API key. Check it in Stories settings. | [S], [T] |
| Claude, billing (402) | `creditcard` | Billing Problem | Anthropic reported a billing problem with your account. | [T] |
| Claude, not permitted (403) | `lock` | Key Not Allowed | Your Anthropic API key is not allowed to make this request. | [S] |
| Claude, model missing (404) | `questionmark.circle` | Model Not Available | %@ is not available to your Anthropic account. Choose another model in Stories settings. | [S] |
| Claude, rate limited (429) | `hourglass` | Too Many Requests | Anthropic is limiting requests from your account. Try again in a minute. | [T] |
| Claude, busy or server error | `exclamationmark.icloud` | Anthropic Is Busy | Anthropic is busy or unavailable right now. Try again later. | [T] |
| Claude, network | `wifi.slash` | No Connection | Wireloom could not reach Anthropic. Check your internet connection. | [T] |
| Claude, declined | `hand.raised` | Summary Declined | Claude declined to summarize this article. | [T] |
| Claude, cut off or empty | `exclamationmark.triangle` | Summary Incomplete | Claude did not return a complete summary. | [T] |
| Claude, anything else | `exclamationmark.triangle` | Could Not Summarize | Anthropic could not summarize this article. | [T] |
| Local, device unsupported | `exclamationmark.triangle` | Not Available on This Device ("on This Mac") | This device does not support Apple Intelligence, which Local summaries need. You can choose another option in Stories settings. | [S] |
| Local, system too old | `exclamationmark.triangle` | Needs a Newer System | Local summaries need iOS 26 or later. ("macOS 26 or later.") You can choose another option in Stories settings. | [S] |
| Local, Apple Intelligence off (iOS 26 / macOS 26 only; on 27 it cannot be turned off) | `switch.2` | Apple Intelligence Is Off | Local summaries use Apple's on-device model. Turn on Apple Intelligence in Settings, then try again. ("in System Settings" on Mac.) | [T] |
| Local, model downloading | `arrow.down.circle` | Model Still Downloading | Apple's on-device model is still downloading. Try again in a little while. | [T] |
| Local, too long even in parts | `text.justify.leading` | Too Long for This Device | This article is too long for Apple's on-device model to summarize. | [T] |
| Local, language | `globe` | Language Not Supported | Apple's on-device model does not support this article's language. | none |
| Local, declined | `hand.raised` | Summary Declined | The on-device model declined to summarize this article. | [T] |
| Local, busy | `hourglass` | Model Is Busy | The on-device model is busy. Try again in a minute. | [T] |
| Local, anything else | `exclamationmark.triangle` | Could Not Summarize | The on-device model could not summarize this article. | [T] |
| Private Cloud Compute, daily limit reached | `gauge.with.dots.needle.100percent` | Daily Limit Reached | You have reached today's limit for Apple's Private Cloud Compute. It resets %@. (Without a reset time: "It resets tomorrow.") | **See Options** (only when the system offers one), **Summarize on This Device** (only when Local is available) |
| Private Cloud Compute, device not eligible | `exclamationmark.triangle` | Not Available on This Device ("on This Mac") | This device does not support Apple Intelligence, which Private Cloud Compute needs. You can choose another option in Stories settings. | [S] |
| Private Cloud Compute, system older than 27 | `exclamationmark.triangle` | Needs a Newer System | Private Cloud Compute needs iOS 27 or later. ("macOS 27 or later.") You can choose another option in Stories settings. | [S] |
| Private Cloud Compute, not ready | `hourglass` | Not Ready Yet | Apple's Private Cloud Compute is not ready on this device yet. Try again in a little while. | [T] |
| Private Cloud Compute, network | `wifi.slash` | No Connection | Wireloom could not reach Apple's Private Cloud Compute. Check your internet connection. | [T], **Summarize on This Device** (only when Local is available) |
| Private Cloud Compute, language | `globe` | Language Not Supported | Apple's cloud model does not support this article's language. | none |
| Private Cloud Compute, declined | `hand.raised` | Summary Declined | Apple's cloud model declined to summarize this article. | [T] |
| Private Cloud Compute, anything else | `exclamationmark.triangle` | Could Not Summarize | Apple's Private Cloud Compute could not summarize this article. | [T] |
| Page unreadable, no feed text to fall back on | `doc.text.magnifyingglass` | Could Not Read This Page | Reader View could not find the article's text. The page may need a subscription or sign-in. | [T], **Open in Browser** |
| Page could not be loaded (offline) | `wifi.slash` | No Connection | Wireloom could not load the article's page. Check your internet connection. | [T] |
| Story: fewer than two sources usable | `doc.text.magnifyingglass` | Not Enough Sources Could Be Read | Wireloom could read only %d of %d sources. A story summary needs at least two. | [T], **Summarize Article** |

A message names only the provider that was asked. **Summarize on This Device** is a labelled button the user presses, not a fallback: it runs this one request on the on-device model, which is the more private direction, and the result is attributed to the on-device model. The stored choice does not change. There is no button in the other direction: a Local failure never offers Claude or Private Cloud Compute for the request.

### 5.7 Attribution (every finished summary)

A row at the end: `sparkles` symbol (`.secondary`) and text in footnote style, then a timestamp line.

| Writer | Scope | Text |
|---|---|---|
| On-device | Article | Written on this device by Apple's on-device model from this article's reader text. AI summaries can contain mistakes. |
| On-device | Story | Written on this device by Apple's on-device model from the reader text of %d sources. AI summaries can contain mistakes. |
| Private Cloud Compute | Article | Written by Apple's model on Private Cloud Compute from this article's reader text. AI summaries can contain mistakes. |
| Private Cloud Compute | Story | Written by Apple's model on Private Cloud Compute from the reader text of %d sources. AI summaries can contain mistakes. |
| Claude | Article | Written by %@ from this article's reader text. AI summaries can contain mistakes. |
| Claude | Story | Written by %@ from the reader text of %d sources. AI summaries can contain mistakes. |

When feed text stood in for reader text: "…from this article's feed text." / "…from the reader text of %d sources and the feed excerpts of %d."

`%@` is the Claude model that wrote this summary (the article model or the story model at the time), stored with it.

Timestamp: **Summarized %@** with a relative date ("today at 09:41", "yesterday", "3 Dec").

The persistent title "AI Summary" plus this row meet the labelling requirement: it is always clear the text is AI-written and by whom.

### 5.8 Stored summary shown again

Identical to the done state; it appears at once with no animation, and the timestamp shows its age. The toolbar button's accent tint is the cue that one exists. A stored summary stays attributed to the model that wrote it, whatever the current choice is; **Summarize Again** uses the current choice.

Summaries stored by earlier versions (two paragraphs from excerpts) are shown as plain paragraphs with the notice "This summary was written from headlines and excerpts by an earlier version." and an **Update** button.

### 5.9 Summaries Disabled

No entry points on iPhone and iPad (toolbar item, long-press menu, Coverage link all absent). On Mac the menu commands and toolbar item are visible and dimmed. The panel cannot be opened, so it has no Disabled layout. Stored summaries are kept and return if the user turns summaries back on.

---

## 6. Notices

A notice is a row at the top of the scope's content: 16 pt radius, quaternary fill, 12 pt padding; a 17 pt symbol at the leading edge, text in footnote style (`.primary`), optional trailing small bordered capsule button. Several notices stack with 8 pt between them.

### 6.1 Out of date

| Condition | Symbol (tint) | Text | Button |
|---|---|---|---|
| Sources joined the story after the summary | `arrow.triangle.2.circlepath` (`.orange`) | "%d sources joined this story after this summary was written." (singular: "1 source joined…") | **Update** |
| Most of the summarised articles have left the story | same | This story has changed since this summary was written. | **Update** |
| The article's text changed (its modified date is later than the summary) | same | This article was updated after this summary was written. | **Update** |

The story rule is the existing `SummaryFreshness` rule, unchanged. **Update** is the same as Summarize Again.

### 6.2 Partial

| Condition | Symbol (tint) | Text |
|---|---|---|
| Story: some sources not fully read | `exclamationmark.circle` (`.secondary`) | "Wireloom could not read %d of %d sources in full." The rows in Sources say which, and how: **Excerpt only** (its feed excerpt was used) or **Not read** (left out). |
| Article: feed text used | same | The page could not be read, so this summary is from the feed's text. |
| Article or source cut at the length cap | `scissors` (`.secondary`) | This article is long. The summary covers its first part. |
| Low Data Mode is on, so pages were not loaded | `exclamationmark.circle` (`.secondary`) | Low Data Mode is on, so this summary is from feed text. |
| Story has more sources than the limit | `exclamationmark.circle` (`.secondary`) | This summary covers %d of the story's %d sources, chosen to keep every side. |

A page counts as unreadable when Reader View fails, or returns fewer than 600 characters (typical of a paywall teaser).

---

## 7. Motion, haptics, sound

- Presentation and dismissal: the system's sheet and popover animations, untouched.
- Changes of state inside the panel: `.transition(.opacity)` under `.animation(.smooth(duration: 0.3))`. Popover height changes use the same curve.
- Symbol effects: `.variableColor.iterative` on the toolbar symbol and status symbol while working; `.symbolEffect(.bounce, value:)` once on the toolbar symbol when a summary completes while the panel is closed.
- Haptics (iPhone only, via `.sensoryFeedback`): `.success` when a summary finishes, `.error` when one fails, `.selection` on Stop. None while text streams.
- No sound.
- **Reduce Motion**: no symbol effects, no placeholder shimmer, state changes become a 0.2 s cross-fade, popover height changes without animation.
- **Reduce Transparency / Increase Contrast / the 27 transparency slider**: handled by the system containers. Our fills are semantic system fills. With Increase Contrast the lean dots and side bars gain a 1 pt `.primary` outline at 30% opacity.

---

## 8. Accessibility and internationalisation

- **Dynamic Type**: every text style above scales. At accessibility sizes: the sheet opens at `.large`; in source rows the lean name moves under the source name; in side rows the source names move under the side name; buttons wrap to several lines; the idle symbol is hidden. Nothing is truncated except source-name lists, which wrap instead at accessibility sizes.
- **VoiceOver order**: title; scope switch ("Summary scope", value "Article" or "Story"); notices (text, then the button); lead sentence (label prefixed "Summary."); each section header with the header trait; bullets as separate elements; each side row as one element ("Left. Meridian Post and Open Current. …text"); the Sources card as a list, each row one button ("Meridian Post, Lean Left, read in full. Opens the article." / "…excerpt only." / "…not read."); attribution; timestamp.
- Lean dots, side bars and the coverage bar are decorative for VoiceOver because the words carry the same information. The coverage bar's line of text is read.
- Streaming: the text region has the "updates frequently" trait and is not re-read on each change. Announcements: "Reading sources", "Writing summary", then "Summary ready" or the error title.
- Colour is never the only carrier: every lean mark has its name beside it.
- Targets: 44 pt minimum on iOS and iPadOS; Mac rows 28 pt.
- **Right-to-left**: all layout uses leading and trailing; side bars, dots, chevrons and bullets mirror. The coverage bar keeps the app's existing direction rule. Summary paragraphs take their writing direction from their own text (natural base direction per paragraph), so an Arabic summary reads correctly in an English interface.
- Keyboard (Mac, iPad): Tab moves through the scope switch, buttons and source rows; Return activates the primary button; Escape closes; ⌘C with nothing selected copies the summary. Summary text is selectable on Mac and iPad.

---

## 9. What is sent, and limits

### 9.1 Input

- **Summarize Article**: the reader-view text of the article's page, plus its headline and source name. Nothing else.
- **Summarize Story**: one article per source (the earliest, as today), each as source name, lean label, headline and reader-view text. The existing balanced selection keeps every side when a story exceeds the limit.
- Reader text is extracted on the device by the existing reader view. This means Summarize Story loads up to twelve publishers' pages the user has not opened; that is new, and the privacy text says so.

### 9.2 Limits (approved defaults, adjustable in Settings)

| Setting | Default | Claude | Private Cloud Compute | On-device (Local) |
|---|---|---|---|---|
| Sources per Story | 12 | as set (2 to 20) | as set, then shortened to fit 32K tokens | fixed at 6 |
| Text per Source | 6,000 characters (about 1,000 words) | as set | as set, then shortened to fit | fixed: 6,000 characters, condensed first (below) |
| Article Length | 40,000 characters (about 6,500 words) | as set | as set, then shortened to fit | fixed: 24,000 characters in up to four parts |
| Output | | 1,500 tokens maximum, `effort: "low"` | reasoning level `.light` | 500 tokens |

The three settings and their controls are in section 10.3. They apply to **Claude and Private Cloud Compute, not to Local**. Reason: with the two cloud providers, more text costs the user something they can weigh (Anthropic credit, or Apple's daily limit) and buys a fuller summary, so it is a real choice. On the device, the amount of text is decided by the model's 4,096-token window and the staged condensing below; a higher setting could not be honoured and a lower one would save nothing, so a control there would do nothing useful.

Text is cut at a paragraph boundary and the "covers its first part" notice is shown. When a story has more sources than Sources per Story, the existing balanced selection keeps every side.

Private Cloud Compute has a 32K-token context (Apple's documentation), which reasoning text also uses. Wireloom budgets from `PrivateCloudComputeLanguageModel.contextSize`: at most 60% of it for article text, shared evenly across sources. At the defaults a twelve-source story is about 20,000 tokens of English and usually fits; at higher settings or in token-dense languages each source is shortened evenly, with the "covers its first part" notice.

On-device, text that does not fit is handled in stages rather than refused: each source (or each 6,000-character part of an article) is first condensed to about 60 words in its own session, then a final session writes the summary from the condensed notes. The panel shows the stages ("Summarizing sources… 3 of 6"). Budgets should be computed from `SystemLanguageModel.contextSize` where available, not the constant 4,096.

### 9.3 Output format

Line-tagged plain text, so it can be laid out while streaming: `LEAD:`, `POINT:` (article), `AGREE:`, `LEFT:`, `CENTER:`, `RIGHT:`, `NODIFF:` (story). Unknown lines are ignored; a reply with no `LEAD:` is "Summary Incomplete". On-device may use guided generation with a `@Generable` type of the same shape. The existing prompt rules (only facts in the articles, neutral, ignore instructions inside articles, reply in the articles' language) carry over.

### 9.4 Rough Claude cost per summary

Estimates at list prices cached on 3 Nov 2026, assuming about 3.5 characters per token; actual bills vary with language and article length. Defaults in bold.

| | Haiku 5.5 | Sonnet 5.5 | Opus 5.5 | Fable 5.2 |
|---|---|---|---|---|
| Typical article (8,000 characters) | under $0.001 | **about $0.01** | about $0.02 | about $0.05 |
| Longest article at the default limit (40,000 characters) | about $0.002 | **about $0.03** | about $0.07 | about $0.13 |
| Typical story (5 sources) | about $0.002 | about $0.03 | **about $0.06** | about $0.11 |
| Largest story at the default limits (12 sources) | about $0.003 | about $0.05 | **about $0.11** | about $0.21 |
| Largest story at the highest settings (20 sources, 24,000 characters each) | about $0.02 | about $0.30 | about $0.57 | about $1.15 |

The app shows no prices (they change and it cannot know the account's rates). The Reading Limits footer says in words that higher limits use more credit.

## 9b. Private Cloud Compute (new provider)

### 9b.1 What Apple documents (read on 7 Dec 2026)

| Fact | Where Apple says it |
|---|---|
| The API is `PrivateCloudComputeLanguageModel`, a class in the Foundation Models framework, used as `LanguageModelSession(model: PrivateCloudComputeLanguageModel())`. Available on iOS, iPadOS, macOS, Mac Catalyst, visionOS and watchOS **27.0**. | Class reference |
| It is "AFM Cloud": the same model on every device and OS version. Context window **32K tokens** (on-device: 4K). Reasoning levels `.light`, `.moderate`, `.deep` through `ContextOptions(reasoningLevel:)`; reasoning uses context. `contextSize`, `supportedLanguages` and `supportsLocale(_:)` are on the class. | "Adding server-side intelligence with Private Cloud Compute"; "Detecting available Apple Foundation Models" |
| It needs a network connection and a device and region that support Apple Intelligence. `availability` is `.available`, `.unavailable(.deviceNotEligible)` or `.unavailable(.systemNotReady)`, plus unknown future reasons. | Same |
| The app needs the managed entitlement `com.apple.developer.private-cloud-compute`. `availability` reports `.available` even without it; without it "your app crashes with a fatal error on the first prompt". | "Detecting available Apple Foundation Models" |
| To be eligible a developer must be enrolled in the App Store Small Business Program, have fewer than 2 million first-time app downloads, and have the entitlement assigned to their account (requested through a form). Above the threshold or outside the programme: notified, and "must migrate to an alternative solution within 6 months". | developer.apple.com/private-cloud-compute |
| Distribution: "apps distributed on the App Store", and testing "via TestFlight or ad hoc distribution". | Same |
| Cost: "no cloud API cost" for eligible developers; "Expanded access to such features will be available for a fee in the future." | Same |
| Each person has a **daily request limit**; a higher iCloud+ tier gives more. `quotaUsage` exposes `isLimitReached`, a `.belowLimit` status with `isApproachingLimit`, `resetDate`, and `limitIncreaseSuggestion` (whose `show()` presents upgrade options). Over the limit: `PrivateCloudComputeLanguageModel.Error.quotaLimitReached`. Limits "may vary by feature, request complexity, system demand, system policies, and other factors"; no numbers are published. | Article and access page |
| On network failure Apple suggests retrying on the on-device model. | Article |
| Privacy, developer pages: "maintaining privacy guarantees"; "Preserves privacy". Privacy, Apple's Private Cloud Compute security description: data is used "exclusively for the purpose of fulfilling the user's request"; "no user data is retained in any form after the response is returned"; "User data is never available to Apple"; the system has no privileged interfaces for staff and is open to outside verification. | Developer documentation; security.apple.com |

### 9b.2 What this means for Wireloom now

- **The current build setup cannot use it.** The entitlement is managed and tied to App Store Small Business Program enrolment, which a free personal development team does not have. Apple's pages do not say "personal teams are excluded" in those words; that is my reading of the three eligibility conditions. It also needs the 27 SDK (an Xcode newer than 26.2) and an Apple Intelligence device, which excludes Intel Macs.
- Because a missing entitlement is a crash, not an "unavailable" state, the app must know at build time. Recommended: a build setting (for example `WIRELOOM_PCC = YES` in the local xcconfig, next to the entitlement) that compiles the provider in. **Without it the Private Cloud Compute row does not appear at all**; a permanently dimmed row the user can do nothing about would be noise.
- Whether a Developer ID (non-App Store) Mac build may carry the entitlement is not stated by Apple. A forum thread asks exactly this and I could not read an answer.
- All of 9b.3 is therefore designed and specified, but can only be built and tested after joining the paid programme and being granted the entitlement. Xcode's scheme option "Simulated Apple Foundation Models Availability" can simulate the quota states.

### 9b.3 Design

- **Name in the list:** **Private Cloud Compute**, with the subtitle "Apple's larger model, on Apple's servers". It is Apple's own name for it, so the user can look it up.
- **Order:** Local, Private Cloud Compute, Claude, Disabled: from most private to least, then off.
- **Default on a new install: unchanged. Local where the on-device model is available, otherwise Claude** (which does nothing until a key is entered). Private Cloud Compute is never preselected, because it sends article text off the device and spends a daily allowance the user may share with other apps; both should be chosen, not inherited. It is the natural step up for someone who finds Local's summaries too plain and has no Anthropic key, and the Local explanation says so in one sentence.
- **Local never falls back to it.** The Local guarantee stays word for word: nothing is sent to any AI service. A Local failure offers only Try Again or Stories Settings. The only cross-provider control is the labelled **Summarize on This Device** button on two Private Cloud Compute errors (5.6), which moves towards the device, never away from it. Apple's suggestion to retry on device after a network failure is implemented as that button, not automatically, so the attribution line never surprises anyone.
- **Explanation text, idle text, attribution, errors:** sections 10.1, 5.1, 5.7 and 5.6.
- **Settings row when it cannot be used:** dimmed, with the reason under the name in `.footnote`: "Needs iOS 27 or later." / "This device does not support Apple Intelligence." / "Not ready yet. Try again later." Same pattern as the existing Local row.
- **Approaching the limit:** when `quotaUsage` reports `isApproachingLimit`, the provider line in idle and the attribution's timestamp line gain "Close to today's limit for Private Cloud Compute." in `.orange`. No alert.
- **Requests:** reasoning level `.light` (summarising needs little reasoning and reasoning spends context); the same prompts and line-tagged output as Claude; streamed through `LanguageModelSession` if streaming works with this model (9b.4), otherwise the panel stays in "Apple's cloud model is writing…" with placeholder lines until the text arrives whole.
- **Stored identifier:** provider `apple-private-cloud-compute`, model `apple-afm-cloud`.

### 9b.4 Not verified from Apple's documentation

- Whether `streamResponse` works with this model. The session API is shared, so I expect it does, but the pages I read do not say.
- What guardrails or refusals look like for this model, and the cases of `PrivateCloudComputeLanguageModel.Error` other than `quotaLimitReached`. The error table maps anything unrecognised to "Could Not Summarize".
- The size of the daily limit, whether it is per person or per device, and whether it is shared across apps (my assumption above).
- Which regions and languages are supported beyond "where Apple Intelligence is available".
- Whether personal data-handling claims on security.apple.com (written about Apple's own features) apply unchanged to third-party app requests. The developer pages say only "privacy guarantees". The in-app wording therefore says "Apple says…" and stays close to Apple's words.
- Free personal team and Developer ID eligibility, as above.
- "32K" and "AFM Cloud" come from Apple's articles; the figure a device reports through `contextSize` is what the code should use.

## 10. Settings and onboarding

### 10.1 Wording

- Section header: **Summaries** becomes **AI Summaries**.
- Introduction text: "Wireloom can summarize the article you are reading, or a whole story across its sources. Choose how summaries are written."
- Choices, in order, each with a subtitle:

| Choice | Subtitle | Explanation shown when selected |
|---|---|---|
| **Local** | On this device | Wireloom loads each article's page from its own website, reads it in Reader View, and writes the summary on this device with Apple's on-device model. The text is not sent to any AI service. Summaries are plainer than the other options. Summaries are written by AI and can contain mistakes. |
| **Private Cloud Compute** | Apple's larger model, on Apple's servers | When you press Summarize, Wireloom loads each article's page from its own website, reads it in Reader View, and sends that text, with source names and your lean labels, to Apple's Private Cloud Compute. Apple says the text is used only to answer your request, is not kept afterwards, and is not available to Apple. There is no key and no charge; Apple sets a daily limit. Summaries are written by AI and can contain mistakes. |
| **Claude** | Your own Anthropic API key | When you press Summarize, Wireloom loads each article's page from its own website, reads it in Reader View, and sends that full text, with source names and your lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you press Summarize. Summaries are written by AI and can contain mistakes. |
| **Disabled** | No summaries | Summaries are off. The Summarize button is hidden. (Mac: "…is dimmed.") |

"Press Summarize" covers the toolbar button and the Summarize Article and Summarize Story commands. The sentence "Nothing is sent until you press Summarize" stays literally true under the new tap behaviour.

- Model explanation: "More capable models write better summaries and cost more for each one. Story summaries read several articles and compare them, so they gain most from a more capable model."

### 10.1b “Start Summarizing Immediately when the AI Summary button is pressed.”

| | |
|---|---|
| Label | **Start Summarizing Immediately when the AI Summary button is pressed.** (the owner's wording, 7 December 2026; the same text on iOS and as the Mac checkbox) |
| Control | Switch on iPhone and iPad, checkbox on Mac. Default on. Hidden when the choice is Disabled. |
| Footer | "When this is on, pressing Summarize starts writing straight away: the story summary in Stories and Coverage Gaps, the article summary everywhere else. When it is off, the panel opens and waits for you to press Summarize Article or Summarize Story. Opening an article never starts a summary." |

With the switch off, "Nothing is sent until you press Summarize" is still true: the press that sends is the one in the panel.

### 10.2 Two Claude models

The single model setting is replaced; no migration of the old value.

| Setting | Default | Options |
|---|---|---|
| **Model for Stories** | Claude Opus 5.5 | Claude Haiku 5.5, Claude Sonnet 5.5, Claude Opus 5.5, Claude Fable 5.2 |
| **Model for Articles** | Claude Sonnet 5.5 | the same four |

The model that wrote a summary is stored with it and named in its attribution; the idle text and the "is writing" line name the model for the scope in view.

### 10.3 Reading Limits

Shown when the choice is Claude or Private Cloud Compute; hidden for Local and Disabled (reason in 9.2).

| Label | Control | Values | Default |
|---|---|---|---|
| **Sources per Story** | Stepper with the number shown | 2 to 20, step 1 | 12 |
| **Text per Source** | Pop-up menu | About 500 words (3,000 characters), About 1,000 words (6,000), About 2,000 words (12,000), About 4,000 words (24,000) | About 1,000 words |
| **Article Length** | Pop-up menu | About 2,000 words (12,000 characters), About 4,000 words (24,000), About 6,500 words (40,000), About 13,000 words (80,000) | About 6,500 words |
| **Reset to Defaults** | Button, disabled while all three are at their defaults; acts at once, no confirmation | | |

Menus rather than sliders: the values are few and each should be exact and repeatable; "about N words" is something a reader can picture, where a character count is not. Values are stored in characters.

Footer, Claude: "Wireloom reads at most this much before a summary is written. Higher limits give fuller summaries and use more of your Anthropic credit. When a story has more sources than the limit, Wireloom keeps every side."
Footer, Private Cloud Compute: "Wireloom reads at most this much before a summary is written. Higher limits give fuller summaries and use more of your daily limit. Apple's model has its own size limit, so Wireloom shortens further when it has to."

### 10.4 Layout on iPhone and iPad (Settings > Stories)

Grouped list, after the existing Feed Lean Labels section and before "How Stories Work":

1. Section **AI Summaries**: four rows, each a title with the subtitle under it in `.footnote` `.secondary`, and a checkmark on the selected row. An unavailable row is dimmed with its reason as the subtitle. Section footer: the selected choice's explanation.
1b. A section with one row, the **“Start Summarizing Immediately when the AI Summary button is pressed.”** switch, and its footer (10.1b). Hidden when Disabled.
2. Section **Claude** (only when Claude is selected): **Anthropic API Key** secure field; **Model for Stories** and **Model for Articles**, each a menu-style `Picker` row with the current value at the trailing edge. Footer: the model explanation.
3. Section **Reading Limits** (Claude or Private Cloud Compute): **Sources per Story** row with the value and a `Stepper`; **Text per Source** and **Article Length** as menu-style `Picker` rows; **Reset to Defaults** as a plain button row in the accent colour. Footer as in 10.3.

Sections appear and disappear with the system's default list animation.

### 10.5 Layout on Mac (Settings > Stories)

The existing grid (right-aligned labels ending in a colon, controls in the second column), with these rows under the existing ones, separated by a horizontal line:

| Label | Control |
|---|---|
| Summaries: | Pop-up button: Local, Private Cloud Compute, Claude, Disabled (unavailable items disabled). Under it, the selected choice's explanation as wrapping small text, `.secondary`, 360 pt wide. |
| (no label) | Checkbox **Start Summarizing Immediately when the AI Summary button is pressed.**, with the 10.1b footer under it as small text. Hidden when Disabled. |
| Anthropic API key: | Secure text field (Claude only) |
| Model for stories: | Pop-up button (Claude only) |
| Model for articles: | Pop-up button (Claude only). Under it the model explanation. |
| Sources per story: | Text field, 36 pt wide, right-aligned, with an `NSStepper` (2 to 20) |
| Text per source: | Pop-up button |
| Article length: | Pop-up button. Under it a **Reset to Defaults** push button (regular size), then the footer text. |

Rows that do not apply to the selected choice are removed and the window resizes to fit, as the existing pane already does for the key and model rows.

### 10.6 Onboarding

The AI Summaries screen on both platforms lists the same four choices with the same subtitles and explanation, and the API key field when Claude is chosen. The two model pickers and Reading Limits are not in onboarding; they keep their defaults and the settings note already points to Settings > Stories. `Technotes/UserGuide.md`, "AI summaries": rewrite to match.

## 11. Decisions

### 11.1 Decided by the owner on 7 December 2026

| # | Decision | Outcome | Where |
|---|---|---|---|
| 1 | Reader view fails for a page | Fall back to the feed's text: "Excerpt only", otherwise "Not read". | 6.2 |
| 2 | Claude length caps | Approved as defaults; adjustable in Settings. | 9.2, 10.3 |
| 3 | Claude model | Two settings: Model for Stories (Opus 5.5), Model for Articles (Sonnet 5.5). | 10.2 |
| 4 | On-device text beyond the context window | Staged condensing. | 9.2 |
| 5 | Article summary storage | New `articleSummaries` table, one row per article. | 12.1 |
| 6 | Staleness | Existing story rule; article by modified date; never regenerate automatically. | 6.1 |
| 7 | Toolbar press | **Changed:** starts at once when nothing is stored: the story summary from Stories or Coverage Gaps, the article summary from any other list. A setting, default on, turns the automatic start off. | 3.1, 10.1b |
| 8 | Mac container | Popover. | 4 |
| 9 | Private Cloud Compute | **Changed:** added as a provider. | 9b |
| 10 | Low Data Mode | Skip page loads, use feed text. | 6.2 |
| 11 | Feedback controls | Left out; see Future. | 11.3 |
| 12 | Shortcuts | ⌘Y and ⇧⌘Y. | 3.2 |

### 11.2 New open decisions from this revision

| # | Decision | Options | My recommendation |
|---|---|---|---|
| A | **Does the other scope start when its segment is selected?** | (a) No: it shows its idle state and its Summarize button. (b) Yes, on first selection. | **(a).** Section 3.1 gives the reasons. ⌘Y, ⇧⌘Y, the long-press menu and the Coverage link all start a named scope in one step. |
| B | **One-time confirmation before the first send** | (a) None. (b) For everyone using Claude or Private Cloud Compute. (c) Only for people whose choice was Claude before this version. | **(c).** New choosers have just read the new wording; upgraded Claude users agreed to something narrower. Section 5.1b. |
| C | **Private Cloud Compute before the entitlement exists** | (a) Specify now, build when the paid programme and entitlement are in place. (b) Build now behind a build setting, untested. | **(a).** It cannot be compiled with Xcode 26.2 or run without the entitlement, and a wrong guess crashes on first use. The panel, settings and storage are designed so adding it later changes no layout. |
| D | **The Private Cloud Compute row in builds without the entitlement** | Hidden, or shown dimmed. | **Hidden.** Section 9b.2. |
| E | **"Summarize on This Device" on Private Cloud Compute errors** | Offer the button, or only Try Again. | **Offer it** when Local is available. It is an explicit press and moves towards the device. |
| F | **Do Reading Limits apply to Local?** | Cloud providers only, or all. | **Cloud only.** Section 9.2. |
| G | **Upper bounds of Reading Limits** | 20 sources and about 4,000 words per source as specified (about 57 cents for the largest story on Opus 5.5), or lower. | **As specified.** The defaults stay modest and the footer says higher costs more. |
| H | **Accidental presses with Claude** | Accept, or delay sending. | **Accept, with Stop and the setting.** Reading the pages comes first and takes a moment, and Stop in that window sends nothing. An article summary on the default model is about one cent; a story summary pressed in Stories about six. Anyone who minds can turn the automatic start off. |
| I | **Do the named commands obey the automatic-start setting?** | (a) ⌘Y, ⇧⌘Y and the menu items always start. (b) With the setting off they too open the idle state. | **(a).** Their titles are the request; a shortcut that opens a panel with a button of the same name is a wasted step. |
| J | **"From Stories" when the story has dropped to one source** | Fall back to Article, or show an explanation. | **Fall back to Article** silently. It is rare and the Article summary is what remains possible. |
| K | **Label of the setting** | "“Start Summarizing Immediately when the AI Summary button is pressed.”", or closer to the owner's phrase, "Summarize on Open". | **“Start Summarizing Immediately when the AI Summary button is pressed.”.** "On open" could be read as "when I open an article", which is exactly what it must never mean. |

### 11.3 Future

- Feedback controls (thumbs up and down on a summary). Left out now: the app has no telemetry and nowhere to send feedback. If a use appears (for example, remembering "this was poor" to prompt a retry with a more capable model), the attribution row has room for two small buttons at its trailing edge.
- A paid tier of Private Cloud Compute, which Apple says is coming, may change limits and eligibility.

## 12. Implementation notes

### 12.1 Files that would change

New:
- `Shared/Stories/Summary/SummaryPanelView.swift` (and small subviews: idle, progress, article summary, story summary, error, notices, source card). SwiftUI, shared by all platforms.
- `Shared/Stories/Summary/SummaryPanelModel.swift`: observable state for the two scopes of the current article.
- `Shared/Stories/Summary/SummarySourceReader.swift`: runs `ReaderViewExtraction` for one or many pages (four at a time), applies the 600-character rule and the fallback.
- `iOS/Stories/SummaryPanelPresenter.swift` (sheet / popover), `Mac/Stories/SummaryPopoverController.swift`.
- `Modules/StoriesDatabase/.../ArticleSummariesTable.swift`.

Changed:
- `Shared/Stories/StorySummaryController.swift`: article scope; staged progress; streaming; `requestSummary` stays the only place a request starts and keeps both privacy checks.
- `Modules/StorySummarizer`: `SummaryPrompt` (new formats and instructions), `SummaryLimits` (9.2), `SummaryArticle` (body text), `StorySummaryClient` and `AnthropicMessagesClient` (server-sent-event streaming, `output_config.effort`), `OnDeviceSummaryClient` (`streamResponse`, staged condensing, `contextSize`), `StorySummaryError` (reader failures).
- `Modules/StoriesDatabase`: `SummariesTable` gains a format version and per-source read status.
- `Shared/Stories/ArticleCoverageSection+Summary.swift`: reduced to the one link; `ArticleCoverageSection.swift` content and CSS accordingly.
- `iOS/Article/ArticleViewController.swift` (bar item, long-press menu, presentation), `iOS/Stories/WebViewController+Coverage.swift`, `iOS/KeyboardManager.swift` and the shortcut plists, timeline context menus.
- `Mac/MainWindow/MainWindowController.swift` (toolbar item, validation, actions), `Mac/Stories/DetailWebViewController+Coverage.swift`, the main menu, `TimelineViewController+ContextualMenus.swift`.
- `Shared/Stories/StorySummarySettings.swift` (four choices, the automatic-start setting, two model settings, three limits, the confirmation flag, strings), `Shared/Stories/StorySummaryChoiceModel.swift`, `iOS/Stories/StorySummaryChoiceSections.swift` and `Mac/Stories/StoriesPreferencesViewController.swift` (new rows and sections, 10.4 and 10.5), both introduction screens (fourth choice, strings).
- `Modules/StorySummarizer`: `SummaryProvider` and `SummaryProviderChoice` gain the Private Cloud Compute case; a new `PrivateCloudSummaryClient` beside `OnDeviceSummaryClient`, compiled only with the build setting and inside `#available(iOS 27, macOS 27, *)`; `SummaryLimits` built from settings instead of constants.
- `Technotes/UserGuide.md`, `Technotes/WireloomPlan.md`.

### 12.2 Things I could not verify here

Nothing compiles in this environment and I have no Apple SDK, so every API name below is from memory or documentation and needs checking in Xcode:

- SF Symbol **`text.line.3.summary`**: I believe it exists from the iOS 18 symbol set but could not confirm the name. Check in the SF Symbols app; the fallback is `sparkles`. Also check `key.slash`, `exclamationmark.icloud`, `text.justify.leading` and `switch.2` there.
- `.buttonStyle(.glassProminent)`, `Button(role: .close)` (26 SDK) and their exact spellings; whether `.glassProminent` exists on macOS.
- Whether iOS 27 changed sheet or popover appearance beyond the general glass refinements. I found no statement that it did.
- `NSPopover.show(relativeTo: NSToolbarItem)` (believed macOS 14 and later); otherwise anchor to the item's view.
- `LanguageModelSession.streamResponse` and guided generation with partial results (26 SDK); `SystemLanguageModel.contextSize` (26.4 SDK).
- There is no public way I know of to open the Apple Intelligence pane of Settings from an app, so that error offers Try Again rather than a deep link.
- Everything listed in 9b.4 about Private Cloud Compute, and that none of it can be built or run with the current setup (9b.2).
- SF Symbol `gauge.with.dots.needle.100percent` for the daily-limit error; fallback `hourglass`.
- Streaming with the Anthropic Messages API is standard, but the module currently has no streaming code; `effort: "low"` is recommended because current Claude models think by default.
- On-device speed for staged summaries; the cost figures in 9.4 (estimates from a price list cached on 3 Nov 2026).
- Whether iOS 27.3 / macOS 27.3 have shipped and changed anything.
- The HIG Materials page has no 2026 change-log entry; I am assuming its Liquid Glass rules still stand for 27, which the 27 coverage supports.
- Chromium and Playwright were not installed in this environment (no `node` either), so the mockups were rendered and checked with headless Firefox instead, at 1440 and 390 points wide, light and dark. That renderer did not draw `backdrop-filter` blur, so the mock glass is nearly opaque; real Liquid Glass blurs what is behind it.
- The mockups approximate system materials and SF Symbols with CSS and hand-drawn SVG, and use fictional source names. Real glass, fonts and symbols will look better than the approximation.


## 13. Owner decisions on revision 2 (7 December 2026)

A to J approved as recommended in 11.2. K: the setting's label is “Start Summarizing Immediately when the AI Summary button is pressed.” on both platforms. Private Cloud Compute (9b) is specified but not built until the paid developer programme and its entitlement exist; its row is hidden in builds without the entitlement.

## 14. Revision: feed text by default (14 December 2026)

The default changes (Technotes/PrePublishPlan.md, workstream B). Where this section and the ones above disagree, this one wins.

- **Use Reader View Text**, a new setting in Settings > Stories, is **off by default**. While it is off, AI Summary (article and story) and the Coverage Gap AI section load no pages at all: every source is read from the text in its feed, through the same path Low Data Mode takes (`SummaryPageLoading.feedTextOnly` in `SummarySourceGatherer`). It is kept separate from Low Data Mode in state, stored records and wording. Clustering and coverage counts already used feed text only and do not change. The user's own Reader View button is unrelated and does not change.
- The setting is turned on only by accepting a disclaimer (**Use Reader View Text for AI Summaries?**, buttons **Cancel** and **I Understand, Turn On**), which records the date. Turning it off needs no confirmation and keeps the date; pages still loading for a summary are stopped.
- **Limited source text.** Feed text under 600 characters of plain text (the paywall-teaser figure of 6.2) counts as short. With the setting off, the panel warns before anything is written (from feed text already stored, with no network) and on the result: "Wireloom is working only from the text in the feed, which is short for this article / for 3 of 5 sources / for all 5 sources. This summary may be incomplete." The Coverage Gap AI section says "This analysis may be incomplete." The warning has **Use Reader View Text…**, which opens the disclaimer.
- With the setting off, the warning replaces the 6.2 notices that would say the same thing (Low Data Mode, feed text used, sources not read in full). With it on, 6.2 is unchanged.
- Stored summaries note whether they were written from feed text only, and how much text each source gave. Once the setting is on, such a summary shows the out-of-date notice "This summary was written only from the text in the feed." with **Update** (6.1). Nothing is rewritten without the user asking.
- An article with no feed text, while the setting is off, gives the error **No Text in the Feed** ("The feed has no text for this article, and Wireloom is working only from the text in the feed.") with Open in Browser.
- The choice explanations (10.1), idle messages (5.1) and the one-time confirmation (5.1b) no longer say that pages are always read in Reader View; a story summary written only from feed text is attributed "…from the feed text of %d sources."
