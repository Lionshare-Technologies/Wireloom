# Wireloom: screen designs for the pre-publish work

Status: proposal, 14 December 2026. Nothing here is built until the owner approves the mock-ups. Companion to `PrePublishPlan.md`.

Rules that apply to every screen:

- System components and system materials only. No custom glass, no new colours. The only colours beyond system ones are the approved lean colours (`WireloomPlan.md`) and the app accent.
- Every state is specified: empty, loading, error, narrow, dark mode, large text.
- Colour never carries meaning alone: every status has a symbol and a word.
- Built for iOS 26 / macOS 15 and later with Xcode 26. Nothing depends on iOS 27.

---

## 1. The limited-text warning and the disclaimer (goals 4 and 5)

### 1.1 Warning, in the AI Summary panel

A single callout, placed directly under the Article | Story switch (or under the header when there is no switch) and above everything else in the panel, in both the idle state and with a summary showing.

- Container: full content width, 12 pt continuous corner radius, system secondary fill (`.quaternary` on Mac), 12 pt padding. No border, no glass.
- Leading: `exclamationmark.triangle.fill`, system orange, `.body` size, top-aligned with the first line.
- Text, to the right of the symbol, leading-aligned:
  - Line 1, `.subheadline` semibold, primary colour: **Limited source text**
  - Line 2, `.subheadline`, secondary colour, wraps freely: "Wireloom is working only from the text in the feed, which is short for 3 of 5 sources. This summary may be incomplete." (article: "…which is short for this article."; all sources: "…short for all 5 sources.")
- Under the text, leading-aligned with it, 8 pt gap: one bordered button, small control size, **Use Reader View Text…**
- It does not dismiss. It is not shown when the feed text is long enough, when Reader View text is on, or while a summary is being written (the progress row has the space then; it returns with the result).
- VoiceOver: one element, "Warning. Limited source text. …", with the button as a separate element after it.
- Large text: the symbol stays at the top; the button moves under the text at full width.

The Coverage Gap panel's AI section shows the same callout at the top of that section, ending "This analysis may be incomplete."

### 1.2 Disclaimer

A system alert, on every platform (`UIAlertController` alert style; `NSAlert` as a sheet on the Mac window that owns the panel, warning style with the app icon).

- Title: **Use Reader View Text for AI Summaries?**
- Message: the three paragraphs in `PrePublishPlan.md`, with the provider sentence when the provider is Claude or Private Cloud Compute.
- Buttons: **Cancel** (the default and the Escape/Return action) and **I Understand, Turn On** (not destructive-styled, not default).
- After accepting: the alert closes, the callout disappears. If a summary written from feed text is on screen, the panel's existing "can be rewritten" notice appears with its **Summarize Again** button; nothing is rewritten by itself.

### 1.3 Settings > Stories

In the existing AI Summaries group, after the provider choice and before "Start Summarizing Immediately": a switch, **Use Reader View Text**, off by default, with the footer "When off, AI Summaries and Coverage Gap analysis use only the text in each feed. When on, Wireloom loads each article's page on this device and uses its full text." Turning it on shows the disclaimer first; Cancel leaves the switch off. Turning it off is immediate. Hidden when summaries are Disabled.

---

## 2. Subscriptions (goal 6)

A list of every subscribed feed with its health. Mac: in place of the article list and article, when Subscriptions is selected in the sidebar. iPhone and iPad: its own tab.

### 2.1 What a row says

| Part | Values |
|---|---|
| Health | **Needs Attention** `exclamationmark.triangle.fill` orange · **Limited** `minus.circle.fill` system yellow · **Healthy** `checkmark.circle.fill` green |
| Activity | "Last article 2 hours ago" · "Stale: last article 4 months ago" · for a feed with no articles "Could not be fetched" · "Waiting to sync" · "No articles" · "Not fetched yet" · "Feed error (404)" |
| Feed text | "Full text" · "Partial text" · "Short excerpts", each followed by "about 42 words per article" · "No recent articles" |
| Reader View | "Works" · "Blocked" · "Not tried yet" |
| Lean | the existing lean dot and label, when the feed has one |

### 2.2 Mac

- Top strip, 52 pt, inside the pane (not the window toolbar): at the leading edge the title **Subscriptions** in `.title2` semibold with a count beside it in secondary colour ("86 feeds"); centred, a segmented control **All · Needs Attention · Limited · Healthy**, each segment with its count; at the trailing edge a `?` help button that opens a popover explaining the three health levels in one sentence each, and what Reader View "Not tried yet" means.
- Below it a native table (SwiftUI `Table`), full width, alternating row backgrounds, sortable by every column, default order worst health first then name. Columns, left to right:
  1. **Feed** (flexible, minimum 220 pt): 20 pt feed icon, name in primary colour, site domain under it in secondary `.caption`.
  2. **Health** (130 pt): symbol and word.
  3. **Last Article** (150 pt): relative date; "Stale" in orange with the date; a feed error in orange.
  4. **Feed Text** (190 pt): the level, then the words-per-article figure in secondary colour.
  5. **Reader View** (120 pt): the word; "Blocked" in orange with `lock.fill`.
  6. **Lean** (110 pt): lean dot and label; empty when unlabelled.
  7. **Account** (120 pt): only with more than one account.
- Selecting rows and pressing Delete, or the context menu, offers: **Get Info** (the existing feed inspector), **Open Home Page**, **Copy Feed URL**, **Show in Sidebar**, **Unsubscribe…** (the existing confirmation). Double-click: Show in Sidebar.
- Narrow window (pane under 760 pt): Lean hides first, then Account, then Reader View merges into Feed Text as a second line.
- Empty: `ContentUnavailableView`, the Subscriptions symbol, "No Feeds Yet", "Add sources to see how each one is doing.", button **Browse Sources**. Filter with no matches: "No feeds need attention." in secondary text, centred. Loading: the table with a small spinner beside the title; rows appear when ready (no skeletons).

### 2.3 iPhone and iPad

- Large title **Subscriptions**. Under the title, a segmented control with the same four filters (counts in the segment labels only when they fit; otherwise words only). Top bar trailing: **+** (Browse Sources) and a sort menu (`arrow.up.arrow.down`: Health, Name, Last Article, Feed Text).
- An inset-grouped list, one row per feed, about 76 pt at default text size:
  - Leading: 32 pt feed icon, vertically centred.
  - Line 1: feed name, `.body`, one line; trailing on the same line the health symbol in its colour (no word; the word is in the VoiceOver label and in the detail).
  - Line 2: activity in `.subheadline` secondary ("Last article 2 hours ago"; "Stale: …" in orange).
  - Line 3: two small capsule labels in `.caption`, secondary fill: the feed text level (`text.alignleft` + "Short excerpts") and Reader View (`doc.plaintext` + "Blocked"), then the lean dot when there is one.
  - Disclosure chevron. Tapping opens a detail screen (pushed): the feed's icon and name at the top; a **Health** section that spells out the three measures with one line of explanation each, and for Limited or Needs Attention a plain sentence saying why; a **Feed** section with Get Info, Open Home Page, Copy Feed URL; and a red **Unsubscribe** row with the existing confirmation.
  - Swipe leading-to-trailing: nothing. Trailing swipe: **Unsubscribe** (confirmation).
- iPad regular width: list on the left (at most 420 pt), the detail on the right; with nothing selected the right side shows the three health levels explained.
- Empty, filter-empty and loading: as on Mac.

---

## 3. Choosing sources (goal 3)

One picker, used in onboarding (after the introduction's AI Summaries screen) and from Add Feed.

### 3.1 The picker

Top to bottom:

1. **Header** (onboarding only): title **Choose Your Sources**, and under it in secondary colour: "Pick a few sources to start. Choosing sources from across the scale lets Wireloom show you how the same story is covered differently."
2. **Search field**, system style, placeholder "Search sources".
3. **Balance strip**: the approved coverage bar (five proportional segments in the lean colours, unlabelled hollow) at 8 pt height, full width, drawn from the current selection plus feeds already subscribed; under it one line in `.footnote` secondary: "3 left · 1 center · 0 right" and, until the Coverage Gaps minimum is met, "Add 2 more sources on the Right to unlock Coverage Gaps." When met: `checkmark.circle.fill` green and "Enough for Coverage Gaps." At the trailing edge of the strip's row, a bordered small button **Balanced Start**, which selects about ten sources across the scale (pressing it again does nothing new; it never deselects).
4. **Category chips**: one horizontally scrolling row of capsule buttons: All, National, World, Politics, Business, Technology, Science & Health, Local & Regional, Opinion & Analysis. One is selected at a time (filled with the accent colour); All is the default. With search text, the chips are hidden and results come from every category.
5. **Sources**: a list grouped under category headers (one group when a category is chosen). Each row, 60 pt:
   - Leading: a 28 pt selection circle (`circle` / `checkmark.circle.fill` in the accent colour). Already subscribed: `checkmark.circle.fill` in secondary colour and the word "Subscribed" at the trailing edge; the row is dimmed and cannot be toggled.
   - Then a 32 pt site icon (the existing favicon/feed icon mechanism; a letter tile in the secondary fill while it loads or when there is none).
   - Name in `.body`; under it in `.caption` secondary: the lean dot and label ("● Lean Left", or "Unlabelled"), a middle dot, the text level ("Full articles", "Partial text", "Short excerpts").
   - Trailing, only when the source offers more than its main feed: a small `chevron.down` button that expands indented sub-rows, one per additional feed ("World", "Politics"), each with its own selection circle.
   - The whole row toggles selection. VoiceOver: "The Example Times. Lean Left. Full articles. Selected."
6. **Bottom bar**, pinned, system bar material: leading, **Skip for Now** (onboarding) or **Cancel** (Add Feed) as a plain button; trailing, a prominent button **Subscribe to 8 Sources** (disabled at zero, reading "Subscribe"). While subscribing: the button becomes a determinate progress bar with "Subscribing… 3 of 8" and the list is disabled. Failures: when finished, a short sheet listing the sources that could not be added, each with its reason, and **Done**; the ones that worked are kept.

Lean labels in this picker are marked as suggestions the same way they are elsewhere (no new styling), and the header carries a `?` that opens the existing explanation of lean labels.

### 3.2 Where it appears

- **Mac onboarding**: a sheet on the main window, 640 × 620 pt, resizable taller. The picker fills it.
- **iPhone onboarding**: a full-height form sheet page after the AI Summaries screen, same navigation style as the existing introduction screens. iPad: form sheet.
- **Add Feed, Mac**: the existing Add Feed sheet gains a two-segment switch at the top, **Browse Sources · Enter Address**. Browse Sources (the default when the pasteboard holds no URL) shows the picker without its header; Enter Address is today's sheet unchanged. The sheet is 560 pt wide in Browse.
- **Add Feed, iOS**: the same two-segment switch at the top of the existing Add Feed screen.
- **Empty states** that today say to add a feed gain a **Browse Sources** button (the feeds list with no feeds, Stories with no feeds, Subscriptions with none).

---

## 4. iOS navigation (goal 7)

A tab bar app, built with what iOS 26 offers (owner's decision: tab bar; Xcode 26 only).

### 4.1 iPhone

- System tab bar at the bottom (Liquid Glass on iOS 26, standard on iOS 18), in this order:
  1. **Stories**: `square.stack.3d.up.fill`
  2. **Coverage Gaps**: `circle.lefthalf.filled`
  3. **Feeds**: `list.bullet`
  4. **Subscriptions**: `stethoscope`
  5. **Search**: the system search tab, separated at the trailing end on iOS 26.
- Stories and Coverage Gaps carry their unread counts as tab badges, following the existing Badge Count rules for which counts are shown; Feeds and Subscriptions carry none.
- The app opens on Stories. Each tab remembers where it was.
- **Stories** and **Coverage Gaps** open straight onto their lists (large title, the rows already approved). Top bar trailing: the existing filter (read/unread) and Mark All as Read controls. The tab bar minimises when the list scrolls down (iOS 26) and returns on scrolling up.
- Tapping a row pushes the article full screen: the tab bar is hidden and the article's existing bottom toolbar is shown, unchanged.
- **Feeds** is the existing feeds list (accounts, folders, feeds), with a Smart Feeds section holding Starred and, when switched on, Today and All Unread. Stories and Coverage Gaps are no longer listed there. Top bar: Settings (gear) leading, Add (+) trailing, as today. Refresh progress stays where it is.
- **Subscriptions**: section 2.3.
- **Search**: a search field with the existing article search and its results list; choosing a result pushes the article.
- Settings also stays reachable from Stories and Coverage Gaps through a `…` menu at the top leading edge (Settings, Refresh), so it is never more than one tap away.

### 4.2 iPad

- The same five tabs in the system tab bar at the top, which the user can turn into a sidebar (the standard iPadOS control). In sidebar form, under the tabs, a **Feeds** group lists accounts and folders so a folder can be opened directly.
- Stories and Coverage Gaps: two columns, list (375 pt) and article. Feeds: the three columns as today. Subscriptions: section 2.3. Search: results list and article.
- Compact width (Slide Over, narrow split): the iPhone layout.

### 4.3 What does not change

The article view and its toolbar, the rows, the Coverage section, the AI Summary sheet, Settings screens, keyboard shortcuts (new: ⌘1 to ⌘5 select tabs), widgets and deep links (they select the right tab first).

---

## 5. Revision 2: the owner's answers (14 December 2026)

These replace anything above that they contradict.

### 5.1 Approved as drawn

- The warning and disclaimer wording; the warning stays **above** the Summarize button in the idle state (frame 1a, not the alternative).
- Health level names, rules and thresholds.
- Mac sidebar order, and Subscriptions as a Mac sidebar entry with the table (section 2.2).
- Mac table widths: Last Article 130 pt, Feed Text 160 pt (two lines), Lean hides below a 900 pt pane, then Account, then Reader View merges into Feed Text.
- The Subscriptions symbol is `gauge.with.needle` (not `stethoscope`).
- The balance strip capitalises the sides: "3 Left · 1 Center · 0 Right".
- In the picker the text levels read "Full text", "Partial text", "Short excerpts", as in Subscriptions.

### 5.2 Dismissing the warning

- A close button at the callout's top trailing corner: `xmark`, 11 pt semibold, secondary colour, in a 28 pt hit area (44 pt on iOS), no background. VoiceOver: "Hide warning".
- Pressing it opens a small popover anchored to the button (a real popover on iPhone too, not a sheet), about 260 pt wide, 14 pt padding:
  - Text, `.subheadline`: **Hide this warning?**
  - Two full-width bordered buttons, stacked, 8 pt apart: **Just This One**, then **For All Articles and Stories**.
  - Clicking or tapping outside closes it and hides nothing.
- **Just This One** hides the callout for that article or story (and it stays hidden for it later). **For All Articles and Stories** turns off a setting.
- Settings > Stories, directly under "Use Reader View Text": a switch **Warn About Limited Source Text**, on by default, footer "Shows a warning in AI Summary and Coverage Gap analysis when a feed carries too little text." Hidden when Use Reader View Text is on or summaries are Disabled. This is how the warning is brought back.
- The same close button and popover are on the Coverage Gap section's callout.

### 5.3 iOS: Feeds and Subscriptions are one page

There is no Subscriptions tab on iOS. The tabs are **Stories, Coverage Gaps, Feeds, Search**.

- **Settings** is not a tab: it is the gear button (`gearshape`, image only, accessibility label "Settings") at the top left of the Feeds tab, with Current Activity to its right. It opens the existing Settings sheet with its Done button, as in the classic layout. This was the owner's change of 15 December 2026, after using the build on a phone: the tab bar was crowded. Before that, Settings was a tab between Feeds and Search. The `…` menu is removed from every tab; refreshing is pull-to-refresh, as today.
- **Feeds** tab: `list.bullet`, large title "Feeds". One list: the existing one (Smart Feeds section with Starred and, when on, Today and All Unread; then accounts, folders and feeds).
  - Top bar trailing: **+** (a menu: Browse Sources, Add Feed by Address, Add Folder), and to its left a filter button `line.3.horizontal.decrease` (a menu with a checkmark on the current choice: **All Feeds**, **Needs Attention (2)**, **Limited (3)**; counts shown, a choice with zero is dimmed). The button is drawn filled (`line.3.horizontal.decrease.circle.fill`, accent colour) while a filter is on. Top bar leading: the Settings gear, then Current Activity.
  - **All Feeds** (default): rows exactly as today, with one addition. A feed that is not Healthy shows its health symbol (orange `exclamationmark.triangle.fill` or yellow `minus.circle.fill`), 15 pt, immediately before the unread count at the trailing edge. Healthy feeds show nothing extra. A collapsed folder shows the worst symbol among its feeds the same way.
  - **Needs Attention** or **Limited**: the Smart Feeds section and folders are hidden; the list is flat, one row per matching feed across accounts, sorted by name, using the three-line health row from section 2.3 (name and symbol; activity; the Feed Text and Reader View capsules and lean dot). Tapping a row opens the feed's articles, as everywhere else in this tab; the trailing accessory is an info button (`info.circle`) that opens Get Info. Under the title a single line in `.footnote` secondary says what is shown, with a **Show All** button at the trailing edge. No matches: "No feeds need attention." centred.
  - **Get Info** (the existing feed inspector, from long-press, swipe or the info button) gains a **Health** section at the top, as in frame 2d: the level with one plain sentence saying why when it is not Healthy, then Activity, Feed Text and Reader View with a one-line note each.
  - Unsubscribing uses the existing swipe and long-press actions; nothing new.
  - Refresh status: the subtitle under "Feeds" on iOS 26; on iOS 18, one centred `.footnote` line as the list's footer ("Updated 2 minutes ago").
- **Coverage Gaps** tab: top bar leading, one image-only button (`circle.lefthalf.filled`, accessibility label "Your Feeds by Side") that opens the Your Feeds by Side sheet. It is there in every state of the list (locked, empty, with rows) and at every width; the read filter and Mark All as Read stay trailing. In the classic layout the sheet is still on the Coverage Gaps row's long-press menu.
- iPad: the same four tabs. In sidebar form a **Feeds** section under them lists Starred (and Today and All Unread when on), then each account with its folders; choosing one opens it in the Feeds tab (owner, 15 December 2026).
- Keyboard: ⌘1 Stories, ⌘2 Coverage Gaps, ⌘3 Starred, ⌘4 Today, ⌘5 All Unread, as in the Mac's Go menu; ⌘6 is Subscriptions on the Mac and the Feeds tab on iOS.
- Empty Feeds list: `ContentUnavailableView` with `list.bullet`, "No Feeds Yet", "Add sources to see their articles here.", button **Browse Sources**.

---

## 6. Onboarding round (owner, 15 December 2026)

After the first device build. Order of the introduction is now: **1 Welcome**, **2 AI Summaries**, **3 iCloud**, **4 Choose Your Sources**. Each page keeps its own flag, so someone who has completed the earlier pages is shown only the new ones. Since 1.1 a page counts as completed when the reader leaves it forwards through its own button, not when it appears, so quitting part way resumes at the first page not completed; on iOS the introduction at launch can no longer be swiped away (iOSNavigation.md, "Introduction: flow and state").

### 6.1 Welcome to Wireloom

One page, no lean-label topic (labels are explained where they are used: the source picker's "?" and Settings > Stories).

- Top: the app icon at 72 pt (Mac 64 pt), centred, 28 pt below the top safe area.
- Title, centred, `.largeTitle` bold: **Welcome to Wireloom**. Under it, centred, `.title3` secondary: "Your news, woven together."
- 28 pt gap, then three rows, leading-aligned, 22 pt apart, in this order. Each row: a 36 pt symbol column (symbol in the accent colour, `.title2`, top-aligned), then a title in `.headline` and a text in `.subheadline` secondary that wraps freely.
  1. `square.stack.3d.up.fill` **Stories**: "When several of your sources report the same event, Wireloom groups their articles into one story, so you can see who is covering it and how."
  2. `circle.lefthalf.filled` **Coverage Gaps**: "A coverage gap is a story that sources on one side are covering and sources on the other are not. Wireloom points them out, so you can see what you might be missing."
  3. `list.bullet` **Feeds**: "Feeds are the sources you follow. You choose them, and Wireloom shows how each one is doing."
- Bottom, pinned, full width within the margins: prominent **Continue**.
- The rows are a single scroll view so large text scrolls under the pinned button. VoiceOver reads each row as one element. Max content width 520 pt on iPad and Mac, centred.

### 6.2 AI Summaries page and Settings

Unchanged except the first choice's name: **Apple Intelligence (Local)**, subtitle still "On this device". Everywhere that choice is named (introduction, Settings > Stories on both platforms, panel attributions that name the choice stay as they are if they name the model rather than the choice).

### 6.3 iCloud page (new, third)

Shown only when the device has no iCloud account in Wireloom yet. Skipped (and marked shown) when one exists.

- Top: `icloud.fill` at 56 pt in the accent colour, centred. Title, `.largeTitle` bold, centred: **Sync with iCloud**. Under it, `.body` secondary, centred: "Keep your feeds and what you have read the same on your iPhone, iPad and Mac."
- 24 pt gap, then a grouped card titled **What to know** with short rows, each a symbol and one sentence (final sentences are in `Shared/Stories/CloudIntroductionStrings`; they must stay factual and are the owner's to approve):
  - `lock.fill`: how Apple protects the data.
  - `person.crop.circle.badge.checkmark`: whose account it is in, and that Wireloom's developer cannot read it.
  - `exclamationmark.circle`: that iCloud is Apple's service, under Apple's terms, which Apple can change.
  - `iphone` (`laptopcomputer` on the Mac): what is not synced and stays on the device (lean labels, the AI summary choice, the API key).
- 20 pt gap, then a grouped card with one switch: **Turn Off “On My iPhone”** ("On My Mac" on the Mac; the account's real name), with the footer "Your feeds will be kept in iCloud only. You can turn the account back on in Settings." Default **on** when that account has no feeds. When it has feeds, default **off**, and the footer reads "“On My iPhone” has 12 feeds. They stay on this device and are not moved to iCloud."
- Bottom, pinned: prominent **Use iCloud**, and under it a plain button **Not Now**.
- States: while the account is being added, the button shows a spinner and both buttons are disabled. If it fails, an inline message in the card area in the system red with the reason, and the buttons work again. If iCloud is not available on the device (not signed in, or iCloud Drive off), the card and switch are replaced by one line, "Sign in to iCloud in Settings to sync with iCloud.", with a bordered **Open Settings** button, and the bottom button is **Continue**.
- Nothing is turned on by showing the page. iCloud is added only by pressing **Use iCloud**.

### 6.4 Choose Your Sources

- **Balanced Start is removed**, so the app does not appear to recommend particular sources.
- In its place, at the trailing edge of the balance strip's row, a status symbol, 24 pt (Mac 18 pt), counting the selection plus feeds already followed:
  - `xmark.circle.fill`, system red: fewer than two sources, so no stories can form.
  - `exclamationmark.triangle.fill`, system yellow: enough for Stories, not yet for Coverage Gaps.
  - `checkmark.circle.fill`, system green: enough for both.
  The line under the strip says the same in words, so colour and shape are never the only sign: "Add 2 sources to start seeing Stories." / the existing "Add 2 more sources on the Right to unlock Coverage Gaps." / "Enough for Stories and Coverage Gaps." The symbol's VoiceOver label is that sentence.
- **Two more filters**, as a row of two menu buttons between the search field and the category chips, leading-aligned, 8 pt apart, capsule style matching the chips (Mac: two small pop-up buttons):
  - **Side**: All Sides (default), Left, Center, Right, Unlabelled. Left includes Lean Left; Right includes Lean Right.
  - **Feed Text**: Any Length (default), Full text, Partial text, Short excerpts.
  Each button shows its current choice ("Side: Left"); a button with a choice other than the default is filled with the accent colour like a selected chip. The filters combine with each other, with the category chip and with search (search no longer hides the chips row's filters). No result: "No sources match." centred, with a **Clear Filters** button.
- Filters never change what is selected. The count on the Subscribe button is always the whole selection.

### 6.5 Tab bar while reading

On iPhone and at compact width the tab bar is hidden below a tab's first screen. The owner's decision (15 December 2026): there is no Tabs button in its place, since the navigation bar's back button at the top left already leads back.

- The full tab bar shows on each tab's first screen: the Stories list, the Coverage Gaps list, the feeds list, Search.
- Changed by the owner on 16 December 2026: only an article or a story hides the tab bar. A feed's or folder's article list in the Feeds tab keeps it. The bar slides down and fades with the push to the article and slides up with the pop, following a swipe-back.
- The article's bottom toolbar is unchanged, and an article list has no bottom toolbar in the tab layout, as before.
- First launch also has no feeds added for the reader any more: sources are chosen on the Choose Your Sources page.

---

## 7. Navigation restructure (owner, 16 December 2026)

Decided after device testing showed that a split view inside each tab loses the system's own behaviour (the navigation delegate's calls, hiding and showing the tab bar, tapping the current tab), and after checking Apple's current guidance: a split view controller "is typically the root view controller of your app's window" and nesting one in another container "isn't recommended in most cases"; a tab's root is a navigation controller; layout follows size class, not device; the tab bar stays visible during navigation within a tab. Mock-ups: https://claude.ai/artifact/F4BZoH1A6NGk1DwkD1NqYS.

The owner chose:

- **Option A: tabs with one navigation stack each, on iPhone and iPad alike.** No split views on iOS or iPadOS. On iPad the tabs sit in the bar at the top and can become the sidebar, with the Feeds group (Starred and, when on, Today and All Unread; then each account with its folders) under them. Choosing a row in that group shows its article list in the Feeds tab's stack. The list is not beside the article on iPad.
- **An article is pushed within its tab, on iPhone and iPad.** The tab bar stays on screen and minimises when the article is scrolled down. The aim is one row at the bottom after scrolling: the tab button, the article's actions, Search. Nothing hides or animates the tab bar by hand any more.

Consequences accepted with the choice: the three-pane iPad layout goes; the classic layout and its `WireloomClassicLayout` switch go with the split views; on a wide iPad lists sit in a centred column about 700 pt wide.

The wiring is in `iOSNavigation.md`.

### 7.1 Changed the same day: an article opens as a full-screen cover

After using the pushed article on a device, the owner chose the cover from the mock-ups (frames C1 to C4 and E1) instead. Everything else in section 7 stands: one navigation stack per tab, no split views, a feed's article list is still pushed within the Feeds tab with the tab bar showing.

- **Opening.** Tapping a row in any article list (Stories, Coverage Gaps, Search, a feed, a folder, a smart feed) presents the article full screen over the whole window, tab bar and iPad sidebar included, with the system zoom transition: the article grows out of the row that was tapped. With Reduce Motion the system substitutes its own simpler transition. One tap; there is no intermediate state.
- **The article screen.** Its own navigation bar and toolbar, nothing of the tabs:
  - Top leading: a close button, the system close item (a round `xmark` on iOS 26). VoiceOver: "Close".
  - Top trailing: the previous and next article arrows, as today, and whatever else is in the top bar today at that width (Share at compact width).
  - Bottom: the article's toolbar with the same items and order as today, alone.
- **Closing.** The close button; dragging the page down when it is scrolled to the top; swiping from the leading edge; the keyboard's Escape and the existing "back to list" arrow key. The article shrinks back to its row if that row is still on screen (after Next or Previous, to the row of the article now showing, if visible), otherwise the system's default dismissal.
- **Underneath.** The list stays where it was. Moving to the next or previous article, or Next Unread crossing into another feed, updates the list underneath without closing the cover. Switching tabs requires closing the article first.
- **Sheets from an article** (AI Summary, Coverage Gap panel, Share, Get Info, Settings) are presented over the article, as before.
- **Links into an article** (a widget, a notification, Handoff) select the tab, set up its list, and present the article over it.
- **iPad.** The same cover over the whole window. The article's text is held to a readable width in the centre.
- **No longer needed:** pushing the article onto the tab's stack, and giving the tab bar the article's scroll view. The article's own action bar and the tab bar's bottom-accessory experiment were dropped; the article's toolbar is simply its own.
