# Wireloom user guide

Wireloom is a news reader for Mac, iPhone and iPad. It is built on NetNewsWire and works the same way: you subscribe to feeds, and it shows you their articles. For subscribing to feeds, reading, accounts, themes and everything else the two apps share, see [NetNewsWire's help](https://netnewswire.com/help/).

This guide covers what Wireloom adds:

- **Stories**: articles from different feeds about the same event are grouped together.
- **Lean labels**: each feed can carry a label on a five-point scale from Left to Right.
- **Coverage Gaps**: stories that your sources from one lean covered much less than the rest of your sources did.
- **Choosing sources**: a list of well-known news outlets to subscribe to, in the introduction and in Add Feed.
- **Feed health**: how each of your feeds is doing, and whether it carries enough text for AI summaries.

All of these work on your device, from the feeds you chose. Wireloom does not add feeds for you and does not rate articles.

## Getting around on iPhone and iPad

On iPhone and iPad, Wireloom has four tabs:

- **Stories**: the Stories list. The tab shows the list's unread count, the same way the sidebar would.
- **Coverage Gaps**: the Coverage Gaps list, with its unread count.
- **Feeds**: your accounts, folders and feeds, with Starred (and Today and All Unread, when you show them) at the top. **+** has **Browse Sources**, **Add Feed by Address** and **Add Folder**. The filter button beside it shows feeds by health: see Subscriptions and feed health.
- **Search**: searches every article.

Settings is not a tab. Open it with the gear button at the top left of the Feeds tab.

The app opens on Stories, and each tab remembers where you were. Pull down a list to refresh it. If you turn off Show Stories or Show Coverage Gaps in Settings > Tabs and Smart Feeds, that tab is hidden.

The tab bar stays on screen in every list. An article opens over everything, with a close button at the top left; you can also drag it down or swipe from the left edge to close it. On iPhone the tab bar shrinks as you scroll a list down and returns as you scroll back up. Tapping the tab you are already on goes back to that tab's first screen, or, if you are already there, scrolls its list to the top.

On iPad the tabs are at the top of the screen. You can show them as a sidebar with the system's sidebar button. In the sidebar, a **Feeds** section lists Starred (and Today and All Unread, when you show them), then each account with its folders, so you can open one directly.

With a keyboard, Command-1 to Command-5 open Stories, Coverage Gaps, Starred, Today and All Unread, and Command-6 opens the Feeds tab.

## Marking as read

The **Mark as Read** setting decides when articles are marked as read without you marking them. It is in Settings > General, on the Mac and on iPhone and iPad.

- **When opened or shown in the Timeline** (the default). An article is marked as read when you open it. An unread row is also marked as read once at least half of it has been visible in the Timeline for one second, and its unread dot fades out. The row stays in the Timeline. A row that leaves the screen before the second is up starts again when it comes back.
- **When opened.** An article is marked as read when you open it.
- **Manually only.** Articles are marked as read only when you mark them.

In Stories and Coverage Gaps, a story marked as read by being shown, or by being opened, has every source's article in that story marked as read. In other lists only the row's own article is marked. **Mark All as Read** in Stories and Coverage Gaps also marks every source's article in the stories it lists.

## Stories

When new articles arrive, Wireloom compares each one with recent articles from your other feeds. If it finds one about the same event, it puts the new article in that story. Otherwise the article starts a story of its own.

How it decides:

- It compares the headline and the opening of each article: the words they share, and the names they share (people, places, organisations).
- It only compares articles from different feeds. Two articles from one feed are never grouped with each other directly.
- It only compares articles in the same language, or where the language is unknown.
- It only compares articles published within a set time of each other. This is the grouping window, three days unless you change it.
- After each batch of new articles, stories that turn out to be about the same event are merged.

A story with articles from two or more feeds is a **multi-source story**. Only these appear in the Stories list and get a coverage line.

The grouping is automatic and can be wrong. It may put two different events together when their headlines share many words and names, or keep one event apart when outlets word it very differently. The thresholds were set using a test set of invented headlines, not measured on real feeds, so expect some mistakes.

The first time Wireloom runs, it groups the articles you already have from inside the window. With a very large library it groups the newest 20,000 of them.

### The Stories list

**Stories** lists one article for each multi-source story: the story's most recent article. On the Mac it is in the sidebar; on iPhone and iPad it is a tab. Sorted by date, a story that is still growing stays near the top, and it shows as unread again when a new source covers it. Select it to read it; the other sources are in its Coverage section (see below).

A story needs the same event from at least two of your sources. While you follow fewer than two feeds, the Stories list shows **Stories Needs at Least Two Sources** instead, with a **Browse Sources** button that opens the list of sources to choose from. When you follow two or more feeds and none of them have reported the same event recently, the list shows **No Stories**; this also shows when the only stories are ones you have read and read articles are hidden.

On the Mac, Stories comes first among the smart feeds in the sidebar, then Coverage Gaps, Starred, Today, All Unread and Subscriptions. On iPhone and iPad, Stories and Coverage Gaps are tabs, and Starred, Today and All Unread are at the top of the Feeds tab. On a new install Today and All Unread are hidden. To show them, use Settings > Appearance on the Mac, or Settings > Tabs and Smart Feeds on iPhone and iPad.

On the Mac, the Go menu has **Stories** (Command-1), **Coverage Gaps** (Command-2), **Starred** (Command-3), **Today** (Command-4), **All Unread** (Command-5) and **Subscriptions** (Command-6). On iPhone and iPad with a keyboard, Command-1 to Command-5 go to the same five lists, and Command-6 opens the Feeds tab.

A row in Stories, and in Coverage Gaps, stands for the whole story, so it names no source and shows no source's icon. It shows the coverage line and the date together on one line (the coverage where a feed name would be, the date at the other end), the headline and the story's image:

- The image comes from the feed's own data for the listed article, chosen the same way as the thumbnail in any other list. Nothing is fetched from the article's web page.
- If that article has no image, Wireloom uses the first image among the story's other articles, most recent first. If none has one, the row has no image and the text uses the space.
- Whether a row has a picture, and where, follows the Thumbnails setting (Settings > Timeline on the Mac, Settings > Article Lists on iPhone and iPad), as in every list: see How rows look, below.

The source is named where you read: at the top of the article, as always.

### How rows look

Three settings in Settings > Timeline (Settings > Article Lists on iPhone and iPad) decide what a row of the article list shows beside its text: **Thumbnails** (None, Small or Large), **Feed Icons** (Automatic, Always or Never) and **Feed Icon Size** (Small, 36 points; Medium, 48; Large, 76). On a new install Thumbnails is Small, Feed Icons is Automatic, and Feed Icon Size is Large on the Mac and Medium on iPhone and iPad.

In ordinary lists (Today, All Unread, Starred, folders, search results and single feeds):

- **Thumbnails None.** No pictures. With Feed Icons on Always or Automatic, the feed's logo is at the top left at the Feed Icon Size, level with the first line, and all the text is beside it. Otherwise the row is text only.
- **Thumbnails Small.** The article's picture, 76 points square, is at the left, where a logo would be, from the top of the row, with all the text beside it. An article with no picture has its feed's logo in the same place, on a faint background, at the Feed Icon Size and never enlarged beyond what is sharp, so the text lines up from row to row. With Feed Icons on Never there is no stand-in, and such a row is text only.
- **Thumbnails Small with Feed Icons Always.** The logo is at the top left at the Feed Icon Size, and the article's picture is at the right, directly under the date. A coverage line stops short of the picture.
- **Thumbnails Large.** The picture is below the text, across the whole row, on a faint background. The feed's logo is at the top left only with Feed Icons on Always.

Feed Icons on Automatic shows logos only when Thumbnails is None, in every list including a single feed's. With Always they show whatever Thumbnails is set to, and with Never they do not show at all.

Stories and Coverage Gaps never show a logo. With Thumbnails on None a story row has no picture; with Small the story's picture is at the left with the text beside it; with Large it is below the text. A story with no picture in any source is text only.

The Mac's column layout shows no pictures. At accessibility text sizes on iPhone and iPad a row is stacked: the logo, if the list shows logos, above the text, and the picture below it.

### The coverage line

In the article list, an article that belongs to a multi-source story gets one extra line under the feed name and date. In Stories and Coverage Gaps, which show no feed name, the same line sits on the date's line instead, in the feed name's place; in a narrow list its text is cut short so the date stays whole. The line has:

- a coverage bar, with one segment for each lean position, sized by the number of sources at that position. Sources with no label are drawn as a hollow segment;
- the number of sources;
- for a story with an open coverage gap, while Coverage Gaps is unlocked, the gap symbol and the lean, such as "◐ Right". It is the first thing to go when the line is short.

In **Coverage Gaps** the line says the gap instead: one dot per source you follow from the thinner lean, filled if it covered the story (a bar above 8 sources), then the lean and its count, such as "Right 0 of 5". When there is room it adds a second thin lean or the best-covered lean ("· Left 4 of 6"). A gap that has since closed says "later". The lean and the count are never cut short; at the largest text sizes the line is stacked under the date.

The bar never relies on colour alone: the text beside it says the same thing, and VoiceOver reads it out.

### The Coverage section

Below an article that belongs to a multi-source story, Wireloom adds a **Coverage** section:

- **The plot.** The five positions from Left to Right, with each source that covered the story standing on its own position, so you can see at a glance whether coverage is level or lopsided. Under the scale are the totals for Left, Center and Right. In a wide window each source is shown with its name. Sources with no lean label have no place on the scale; the plot says how many there are.
- **Summarize Story**, or **Show Story Summary** when a summary is stored (see AI summaries).
- **All, Left, Center, Right.** Choose a lean to list only its sources; **All** lists every lean. Each button shows its number of sources.
- **The sources**, grouped by lean, each with its icon, name, lean label, when it reported and its headline. The article you are reading is marked **Reading now**. Sources with no label are listed under **No Label**. A lean with more than three sources shows the first three and "and 2 more".
- A note when a lean has no coverage, such as "No source you follow on the Right has covered this story."

Select a source to open its article in Wireloom. The section takes its text colour from your article theme, so it works with every theme, and it follows the article text size. Lean is never shown by colour alone: every source has its position on the scale and its label in words, and VoiceOver reads the counts.

When the story has a coverage gap, the section also shows the gap: see Finding out more about a gap.

What selecting a source does depends on the list you are in:

- **In Stories and Coverage Gaps**, the source's article opens in the article pane and nothing else moves. The sidebar stays where it is, and the story's row stays selected with the same headline and image. The top of the article shows which source you are now reading, and its own Coverage section lists the other sources, including the one you came from, so you can go from source to source.
- While you read another source this way, the commands for the article act on the article you are reading, not on the row: Reader View, Share, Open in Browser, Copy Article URL, Mark as Read or Unread, and Star. Opening a source marks its article as read. The row's unread dot and star still describe the row's own article.
- Everything about the list carries on from the selected row: the arrow keys, Next Unread, and on iPhone and iPad the swipe to the previous or next article. Select another row to read another story. To go back to the row's own article, choose its source in the Coverage section, or select the row again (on the Mac, click it; on iPhone, go back to the list and tap it).
- **In any other list**, such as Today or a feed, selecting a source goes to that article: it is selected in the list if the list has it, and otherwise Wireloom switches to the article's feed.

If you quit while reading another source, the story's row is selected when you come back, with its own article.

### Settings

On the Mac, open Settings from the Wireloom menu (Command-comma) and choose Stories. On iPhone and iPad, open Settings from the gear button at the top left of the Feeds tab. There the settings are on three screens: Stories, Coverage Gaps and AI Summaries.

- **Group articles published within**: 1 day, 2 days, 3 days (the default), 5 days or 1 week. A longer window joins follow-up articles to the original story, but also joins more unrelated ones. Changing it regroups recent articles.
- **Coverage gap sensitivity** and **Include Closed Gaps**: see Coverage Gaps below. On iPhone and iPad they are in Settings > Coverage Gaps.
- **Label Feeds**: opens Feed Lean Labels (see below). On iPhone and iPad it is **Feed Lean Labels**, in Settings and in Settings > Coverage Gaps.

### The number on the icon

**Badge Count** chooses the list whose unread items are counted on Wireloom's icon (the Dock icon on the Mac): Stories (the default), Coverage Gaps, Today or All Unread. It is in Settings > General, below Unread Counts. The list is counted even when it is hidden from the sidebar. With Stories chosen and no unread stories, there is no number. The Unread Counts setting still applies: if it hides counts, the icon shows none.

## Lean labels

A lean label says where a feed sits on a five-point scale: **Left**, **Lean Left**, **Center**, **Lean Right**, **Right**. A feed can also have no label.

Labels describe a source's general reputation, not each article. They say nothing about whether a source is accurate. The scale is a US-style left-right scale, and it fits some outlets badly (for example libertarian or populist ones).

### Suggested labels

Wireloom comes with a starter list of about 85 well-known news outlets, each with a suggested position. When you subscribe to one of them, its feed gets that position as a **suggested** label. Wireloom matches the feed by the domain of its home page, or else of its feed address.

- A suggestion is marked as such ("Suggested by Wireloom. Not confirmed yet.") until you confirm or change it.
- A suggestion never replaces a label you set, and never comes back after you clear a label.
- Feeds that are not on the list get no suggestion. Label them yourself if you want them counted.

The list was compiled for Wireloom from each outlet's general public reputation, and the project owner reviewed it. It is a starting point you can disagree with. How it was made, and its limits, are in [SourceLeanSuggestions.md](SourceLeanSuggestions.md).

### Setting a label

- **One feed**: select the feed and open the inspector. On the Mac, choose a position in the lean control; a suggestion has a dashed outline until you confirm it. On iPhone and iPad, tap **Lean** and choose a position.
- **All feeds**: open **Feed Lean Labels** from the Stories settings on the Mac, or from Settings on iPhone and iPad. It lists every feed with its label. You can confirm suggestions one at a time or with **Confirm All Suggestions**, change any label, or clear it.

Coverage updates as soon as you change a label.

### Labels, OPML and other devices

Labels are stored on your device, in each account's feed settings. They are not sent to sync services (Feedbin, Feedly and the others) or to iCloud, so your other devices do not see them.

To move labels to another device or account, export your subscriptions as OPML and import the file there. Wireloom writes each label into the OPML file as extra attributes (`wireloom_leanAxis`, `wireloom_leanPosition`, `wireloom_leanSource`). Other feed readers ignore them. On import, a label you set wins over a suggestion.

If a sync service removes a feed and adds it back, the feed's settings are cleared, and its label goes with them.

## Coverage Gaps

Coverage Gaps compares each multi-source story with the sources **you** follow. For each lean (Left, Center and Right; Left and Lean Left count as the Left lean, Lean Right and Right as the Right lean), it looks at how many of your labelled sources from that lean were publishing at the time, and how many of them covered the story, and compares that with your sources from the other two leans together. When your sources from one lean covered the story much less than the rest, that is a **coverage gap**, such as "Coverage Gap on the Right" or "Coverage Gap in the Center". Its strength is **Strong**, **Clear** or **Slight**.

A Coverage Gap says something about **the feeds you follow**, not about the news media as a whole, and nothing about why a source did not cover a story. Wireloom waits 12 hours after a story's first report before calling a gap, needs at least 3 labelled sources on the story, and tests only a lean with at least 2 of your sources publishing at the time. Feeds with no label are listed but not counted.

### Unlocking Coverage Gaps

Coverage Gaps compares leans, so it needs **2 labelled feeds in each of at least 2 leans**. Until then its list is replaced by an explanation with a chart of your feeds by lean, what is missing, and **Label Feeds…** and **Add Feed…**. While it is locked there is no count, no gap marks anywhere in the app, and no badge. If you later drop below the bar (unsubscribing, relabelling), it locks again at once. Suggested labels count.

**Your Feeds by Lean** shows the same chart when Coverage Gaps is unlocked. Open it from the Coverage Gap panel, on the Mac from the Coverage Gaps item's context menu in the sidebar, or on iPhone and iPad from the button at the top left of the Coverage Gaps tab.

### Finding out more about a gap

- The article's **Coverage** section shows the gap in one place, below the article. Above the plot are the lean, the strength and one sentence. In the plot, each source you follow that has not covered the story is a ring, the totals read "4 of 5", and the thin lean has a dashed outline and an outlined number. In the list, the thin lean comes first and names your sources that have not covered the story. **Show Details** opens the Coverage Gap panel.
- An open gap is shown this way in every list. A gap that has since closed is shown only in an article opened from **Coverage Gaps**.
- **Show Coverage Gap** opens the same panel from a row's context menu (and as its VoiceOver action), and on the Mac from Article > Show Coverage Gap.

The panel (a sheet on iPhone, a popover on iPad and the Mac) shows your sources from each lean, when each lean reported, the headlines by lean, words and names one lean's sources used that another's did not, the sources that covered the story and the ones that have not, **Search for This Story**, and a footnote on what the comparison can and cannot say.

With AI summaries on, **What the Coverage Emphasises** compares the coverage in one sentence. **Compare Coverage with AI** starts a story summary with that comparison, as Summarize Story does; it replaces a stored story summary that was written without one. Nothing is sent unless you press it, and the usual privacy rules for summaries apply.

### Sensitivity and closed gaps

**Coverage gap sensitivity** chooses which gaps are listed: **Low** lists strong gaps only; **Standard** (the default) clear and strong gaps; **High** also slight gaps, some of which can be chance.

**Include Closed Gaps** (on by default) keeps a story in Coverage Gaps for a day after sources from the thin lean cover it, marked "later". Closed gaps never get the badge in other lists.

## Sync with iCloud

The introduction has four pages, each shown once: Welcome to Wireloom, AI Summaries, Sync with iCloud and Choose Your Sources. **Sync with iCloud** keeps your feeds and what you have read the same on your iPhone, iPad and Mac. It is shown only when Wireloom has no iCloud account yet.

Showing the page turns nothing on. Under **What to know** it says:

- Apple encrypts your iCloud data in transit and on its servers. Apple holds the keys for this data, so it is not end-to-end encrypted.
- Your feed list, your read and starred status, your starred articles, your topics and your saved stories are stored in your own iCloud account, not on any Wireloom server.
- iCloud is Apple’s service. Apple controls it and its terms, and can change either at any time.
- Lean labels, your AI summary choice and your API key are not synced. They stay on this device.

Below that, while the account on your device is on, is a switch, **Turn Off “On My iPhone”** (“On My Mac” on the Mac). With it on, once the iCloud account is added, the account on your device is turned off and new feeds go to iCloud. It is on to begin with when that account has no feeds. When it has feeds, the switch is off to begin with, and the page says those feeds stay on the device and are not moved to iCloud. You can turn the account back on in Settings.

**Use iCloud** adds the iCloud account. **Not Now** goes on without it. If iCloud cannot be used on the device, the page says "Sign in to iCloud in Settings to sync with iCloud." (System Settings on the Mac), with a button that opens Settings, and **Continue** goes on.

You can also add an iCloud account later in Settings, as in NetNewsWire.

## Choosing sources

Wireloom comes with a list of about 150 well-known news outlets and their feeds, so you can subscribe without typing addresses. The list is part of the app: showing it sends no request to anyone. It has only feeds that the publishers offer on their own sites. Being listed says nothing about an outlet's quality or accuracy.

You see the list in two places:

- **Choose Your Sources**, the last page of the introduction, after AI Summaries and Sync with iCloud. Everyone sees it once, including people who used an earlier version. **Skip for Now** leaves it without subscribing. Wireloom adds no feeds by itself when you first open it: the sources you choose here are your first feeds.
- **Add Feed**, which has two parts at the top: **Browse Sources** shows the list, and **Enter Address** is for a feed's address. Add Feed opens on Enter Address when you have copied a web address, and on Browse Sources otherwise. On iPhone and iPad, **+** in the Feeds tab also has **Browse Sources**.

### Using the list

- Choose a category: All, National, World, Politics, Business, Technology, Science & Health, Local & Regional, or Opinion & Analysis.
- Narrow the list with the two buttons above the categories. **Lean** has All Leans, Left, Center, Right and Unlabelled; Left includes Lean Left, and Right includes Lean Right. **Feed Text** has Any Length, Full text, Partial text and Short excerpts. Each button shows its current choice, such as "Lean: Left".
- Type in the search field to find a source by name or web address. The search, the category and the filters all apply together.
- When nothing matches, the list says "No sources match." **Clear Filters** goes back to All, All Leans and Any Length, and empties the search field.
- Filters only change what is shown. They never change what you have selected.
- Each source shows its lean label (or "Unlabelled") and how much text its feed carries: **Full text**, **Partial text** or **Short excerpts**. Sources you already follow say **Subscribed**.
- Some sources have more than one feed, such as World or Politics. Use the arrow beside the source to see them and choose.
- Select as many sources as you like, then press **Subscribe to 8 Sources** (the number is how many you chose). If some cannot be added, Wireloom lists them with the reason when it finishes; the others are kept.

### The balance strip

Above the list, a coverage bar shows the sources you have chosen and the ones you already follow, by lean, with a line such as "3 Left · 1 Center · 0 Right".

A second line, and a symbol at the end of the strip, say what those sources are enough for:

- A red cross: fewer than two sources, so no stories can form. The line says how many to add, such as "Add 2 sources to start seeing Stories."
- A yellow warning triangle: enough for Stories, not yet for Coverage Gaps. The line says what is missing, such as "Add 2 more sources on the Right to unlock Coverage Gaps."
- A green checkmark: "Enough for Stories and Coverage Gaps."

The lean labels in the list are the suggestions from Wireloom's starter list (see Suggested labels), not ratings. A feed you subscribe to gets its suggestion as a suggested label, which you can confirm, change or clear. The **?** button explains lean labels.

## Subscriptions and feed health

Wireloom shows how each of your feeds is doing: when it last published, how much text it carries, and how Reader View went the last time it ran for that feed. It works this out from what it already has. Wireloom never loads pages just to test a feed.

### On the Mac

**Subscriptions** is the last of the smart feeds in the sidebar, with no unread count (also Go > Subscriptions, Command-6). Select it to see a table of your feeds in place of the article list, with the columns **Feed**, **Health**, **Last Article**, **Feed Text**, **Reader View**, **Lean** and, when you have more than one account, **Account**. Sort by any column; it starts with the worst health first. Choose **All**, **Needs Attention**, **Limited** or **Healthy** at the top to show only those feeds; the **?** button explains the levels.

Select one or more feeds and use the context menu for **Get Info**, **Open Home Page**, **Copy Feed URL**, **Show in Sidebar** and **Unsubscribe…**.

### On iPhone and iPad

Health is shown in the Feeds tab:

- A feed that is not Healthy shows a symbol before its unread count: an orange triangle for Needs Attention, a yellow circle with a minus for Limited. Healthy feeds show nothing extra. A collapsed folder shows the worst symbol among its feeds.
- The filter button, to the left of **+**, has **All Feeds**, **Needs Attention** and **Limited**, each with its count. With a filter on, the list shows only those feeds, by name, each with its activity, feed text and Reader View status. **Show All** goes back to the full list. Tap a feed to read it; the info button opens Get Info.
- **Get Info** starts with a **Health** section: the level, a sentence saying why when it is not Healthy, then **Activity**, **Feed Text** and **Reader View**, each with a note.

### What the levels mean

- **Needs Attention**: the feed has published nothing for 30 days (shown as Stale), its address returns an error (such as "Feed error (404)"), or it has no articles. A feed with no articles says why: "No articles", "Waiting to sync", "Could not be fetched" or "Not fetched yet".
- **Limited**: the feed is publishing, but carries only short excerpts, and Reader View is blocked on its site or has not been tried yet. AI summaries and Coverage Gap analysis then have little text to work from.
- **Healthy**: everything else.

**Feed Text** is the average length of the feed's recent articles (those from the last 48 hours, or the ten newest when there are fewer than three): **Full text** (1,500 characters or more), **Partial text** (600 or more), **Short excerpts** (less than 600), or **No recent articles**. It is shown with a rough word count, such as "About 250 words per article".

**Reader View** is the result of the last time Reader View ran for one of the feed's articles: **Works**, **Blocked** (the site refused, or gave less than 600 characters, as a paywall teaser does) or **Not tried yet**. It is recorded only when Reader View runs anyway: when you use Reader View, or when an AI summary or Coverage Gap analysis reads pages because Use Reader View Text is on. A network failure records nothing. Many feeds will say Not tried yet.

## AI summaries (optional)

Wireloom can summarize the article you are reading, or a whole story across its sources. A **Summarize** button sits in the article toolbar directly after Reader View, on the Mac, iPhone and iPad. It opens the **AI Summary** panel: a sheet on iPhone, a popover on iPad and the Mac.

### Choosing how summaries are written

You choose in the Stories settings (on the Mac, Wireloom > Settings > Stories; on iPhone and iPad, Settings > AI Summaries), and the introduction asks you the first time:

- **Apple Intelligence (Local)** (on this device). Wireloom uses each article's text from its feed, or from its page in Reader View if you turn on Use Reader View Text, and writes the summary on your device with Apple's on-device model. The text is not sent to any AI service, and there is no key and no cost. It needs a device that supports Apple Intelligence, running iOS 26, iPadOS 26 or macOS 26 or later; elsewhere the choice is dimmed, with the reason. Its summaries are plainer, and it reads at most 6 sources of a story.
- **Claude** (your own Anthropic API key). When you press Summarize, Wireloom uses each article's text from its feed, or from its page in Reader View if you turn on Use Reader View Text, and sends that text, with source names and your lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you press Summarize.
- **Disabled.** No summaries. The Summarize button is hidden on iPhone and iPad and dimmed on the Mac, and the Coverage section has no summary button.

Until you choose, Wireloom uses Apple Intelligence (Local) where the on-device model is ready and Claude elsewhere. Claude does nothing without a key.

With Claude, the settings also show:

- **Anthropic API Key.** Stored in the system keychain.
- **Model for Stories** (Claude Opus 5.5 unless you change it) and **Model for Articles** (Claude Sonnet 5.5). More capable models write better summaries and cost more for each one.
- **Reading Limits**: **Sources per Story** (2 to 20, normally 12), **Text per Source** and **Article Length**. Higher limits give fuller summaries and use more of your Anthropic credit. **Reset to Defaults** puts all three back.

### Pressing Summarize

- From **Stories** or **Coverage Gaps**, the panel opens on the **story** summary. From any other list (Today, All Unread, Starred, a feed, a folder, search results) it opens on the **article** summary.
- If no summary is stored for that scope, writing starts at once. The panel shows the text as it is written. **Stop** cancels. With Use Reader View Text on, the panel first reads the page or pages; while pages are still being read, nothing has been sent.
- If a summary is stored, it is shown and nothing is sent. The Summarize button takes the accent colour when a summary exists for the article or its story.
- When the article's story has two or more sources, the panel has an **Article | Story** switch. Switching only shows the other side; it never starts a summary. The other side has its own Summarize Article or Summarize Story button.
- The setting **“Start Summarizing Immediately when the AI Summary button is pressed.”** (on unless you turn it off) decides whether the toolbar button starts writing. With it off, the panel opens and waits for you to press Summarize Article or Summarize Story. Opening an article never starts a summary.

Other ways in, which name their scope and always start it when nothing is stored:

- Mac: Article > **Summarize Article** (Command-Y) and **Summarize Story** (Shift-Command-Y); the same two in an article row's context menu.
- iPhone and iPad: long-press the Summarize button, or an article row, for the same two commands; with a keyboard, Command-Y and Shift-Command-Y.
- The button under the plot in an article's Coverage section: **Summarize Story**, or **Show Story Summary** when one is stored.

### What a summary shows

- An **article summary**: one lead sentence, then **Key Points**.
- A **story summary**: what happened, **Sources Agree**, **How Coverage Differs** with a row for each of Left, Center and Right that was read, and **Sources**, a list of the sources with their lean labels. Choosing a source opens its article.
- The last lines say that AI wrote it, with which model, from what text, and when. AI summaries can contain mistakes.
- Notices appear above a summary when it is out of date (a source joined the story, or the article was updated) with an **Update** button. With Use Reader View Text off, each source says **Feed text**, and the Limited source text warning (see Source text, below) tells you when that text is short. With it on, a notice appears when some pages could not be read in full: a source then says **Excerpt only** (its feed excerpt was used) or **Not read** (it was left out).
- The More menu has **Summarize Again**, **Copy Summary**, **Share Summary…** and **Stories Settings…**.

Summaries are kept on your device. People who chose Claude in an earlier version are told once, before the first request, that summaries now send each article's text.

### Source text

By default, AI summaries and Coverage Gap analysis use only the text in each feed. Wireloom loads no web pages for them. Your own Reader View button is separate and works as before.

Many feeds carry only a few sentences per article. When the feed text is short (under 600 characters of text for an article), the panel shows a warning, before anything is written and again with the result:

> **Limited source text.** Wireloom is working only from the text in the feed, which is short for 3 of 5 sources. This summary may be incomplete.

For one article it says "…which is short for this article." The Coverage Gap panel's AI section shows the same warning, ending "This analysis may be incomplete." When a feed has no text at all for an article, the panel says **No Text in the Feed** and offers **Open in Browser**.

To hide the warning, press its close button. **Just This One** hides it for that article or story. **For All Articles and Stories** turns off **Warn About Limited Source Text** in Settings > Stories (Settings > AI Summaries on iPhone and iPad); turn that switch on to see the warning again.

### Use Reader View Text

The warning's **Use Reader View Text…** button, and the **Use Reader View Text** switch in Settings > Stories (Settings > AI Summaries on iPhone and iPad), let AI summaries and Coverage Gap analysis use each article's full text from its web page. Before it is turned on, Wireloom asks:

> **Use Reader View Text for AI Summaries?**
>
> Wireloom will load each article’s web page on this device and use its full text to write AI Summaries and Coverage Gap analysis, instead of only the text in the feed.
>
> Some publishers’ terms of service do not allow their pages to be read or processed by automated tools or AI. Turning this on could violate the terms of service of some of your feeds. You are responsible for checking the terms of the sources you subscribe to.
>
> You can turn this off at any time in Settings > Stories.

On iPhone and iPad the last line names Settings > AI Summaries.

With Claude chosen, the first paragraph ends "That text is sent to Anthropic with your API key." **Cancel** leaves the setting off. **I Understand, Turn On** turns it on. Turning it off in Settings needs no confirmation.

Nothing is rewritten by itself. A summary written from feed text stays as it is; once Use Reader View Text is on, it shows "This summary was written only from the text in the feed." with an **Update** button, which writes it again from the full text.

## Reader view

Reader view shows an article's full text from its web page, without the rest of the page. Turn it on with the Reader View button in the article toolbar (on the Mac, also Article > Show Reader View, Shift-Command-R). To use it for every article in a feed: on the Mac, choose "Always Use Reader View" in the feed's context menu, or tick "Always use Reader view" in the feed's inspector; on iPhone and iPad, turn on "Always Use Reader View" in the feed's Get Info screen.

Wireloom finds the article on your device, with Mozilla's [Readability](https://github.com/mozilla/readability). It downloads only the article's web page, from the article's own site, and sends nothing to any other service. It works in every build of Wireloom; it needs no keys.

It does not work for every page:

- **Sites that build their pages with JavaScript.** Wireloom reads the page as the site sends it and does not run the site's scripts, so on these sites it finds no article. The Reader View button shows that it failed, and the article stays as the feed provided it.
- **Paywalls and sign-ins.** Wireloom sends no cookies and is not signed in to the site, so it gets what a visitor who is not signed in gets: often only the opening paragraphs, or nothing.
- **Very large pages** (over 8 MB), pages that are not web pages (such as PDFs), and pages that take longer than 45 seconds.

When the reader view fails for a feed set to always use it, the article is shown as the feed provided it.

## Privacy

Stories, labels and Coverage Gaps are worked out on your device. See the [privacy policy](privacypolicy.markdown).
