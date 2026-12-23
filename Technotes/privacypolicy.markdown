# Wireloom Privacy Policy

Wireloom is a news reader for Mac, iPhone and iPad, based on NetNewsWire. This policy says what data the app handles and where it goes.

The short version: Wireloom keeps your data on your device, unless you turn on iCloud or a sync service. The people who make Wireloom do not receive any of it.

## What the makers of Wireloom receive

Nothing. Wireloom has no accounts, no analytics, no advertising and no tracking. It does not send crash reports or usage data to anyone. It does not check a server for updates.

The Mac app includes a crash-reporting library inherited from NetNewsWire. If the app crashes, the library may save a crash report on your Mac. Wireloom never sends it anywhere.

If you install Wireloom from the App Store or through TestFlight, and you allow your device to share analytics with app developers, Apple may pass crash reports and usage statistics to the developer. That sharing is Apple's, and you turn it on or off in your device's privacy settings.

## What stays on your device

- Your subscriptions, articles, read and starred status, and settings. If you turn on iCloud or a sync service, it also stores what it syncs (see Where the app connects).
- Stories, lean labels and Coverage Gaps. Grouping articles into stories, and working out coverage, happens on your device.
- Lean labels are stored with each account's feed settings, on this device only.

## Where the app connects

Wireloom connects to other servers only to do what you asked:

- **Feeds.** To refresh, the app downloads each feed you subscribe to from that feed's server. It also downloads feed icons, and images in articles, from the sites they come from. Those servers see your IP address and the app's user agent, which names Wireloom.
- **Article content.** Articles are shown as web pages. Some feeds include images or embedded content that load from third-party sites, which may count views. See those sites' privacy policies.
- **Sync services.** If you add an account with a sync service (such as Feedbin, Feedly, Inoreader, NewsBlur, Miniflux, FreshRSS or another Reader API service), the app sends that service what it needs to sync: your sign-in details, your subscriptions and your read and starred status. Lean labels are not sent. That service's privacy policy applies.
- **iCloud.** If you turn on iCloud, with **Use iCloud** in the introduction or by adding an iCloud account in Settings, the app stores your feed list and folders, your read and starred status, and the content of your starred articles in the private database of your own iCloud account. It also stores the topics you follow, the topics you create with their keywords, and the stories you save (the titles, dates and feed addresses of a few of each story's articles) in your own iCloud account. If you do not turn on iCloud, the app does not use iCloud at all. Lean labels, your AI summary choice and your API key are not synced; they stay on your device. Apple encrypts your iCloud data in transit and on its servers. Apple holds the keys for this data, so it is not end-to-end encrypted. The makers of Wireloom run no server for this and do not receive this data. iCloud is Apple's service, under Apple's terms, and Apple's privacy policy applies. (Builds made without a paid Apple developer account do not offer iCloud.)
- **Reader view.** When you turn on reader view for an article, or open an article from a feed set to always use it, the app downloads that article's web page from the article's own address, following any redirects the site sends, and finds the article's text on your device with Mozilla's Readability. Only that site is contacted: none of the page's images, scripts or other resources are downloaded at this step, no cookies are sent or kept, and nothing is sent to Wireloom or any other service. The site sees your IP address and a browser-style user agent that names Wireloom, as when you open the article in a browser. The reader view then shows the article like any other, so images in it load from the sites they come from (see Article content).
- **Links you open.** Help menu items, and links in articles, open in your web browser.

## AI summaries

Wireloom can summarize the article you are reading, or a whole story across its sources. In the Stories settings you choose how: **Apple Intelligence (Local)**, **Claude** or **Disabled**. Until you choose, Wireloom uses Apple Intelligence (Local) on a device whose on-device model is ready to use, and Claude on any other device. That preselected choice sends nothing by itself: a summary is made only when you press Summarize (the toolbar button, or a command or link named Summarize Article or Summarize Story), and Claude also needs your own API key, which Wireloom does not have until you enter it. Opening an article never starts a summary.

- **Reading the pages.** Unless you turn on Use Reader View Text in the Stories settings, which first asks you to accept a disclaimer, no pages are loaded: summaries use only the text in each feed. With it on, when you press Summarize the app downloads the article's web page from the article's own address and finds its text on your device, exactly as reader view does (see Reader view above). For a story summary it does this for one article from each source, up to 12 by default and up to 20 if you raise the limit, so it loads publishers' pages that you have not opened yourself. Each site sees your IP address and a browser-style user agent that names Wireloom. With Low Data Mode on, no pages are loaded and the feed's own text is used.
- **Apple Intelligence (Local).** The summary is written on your device by Apple's on-device model (part of Apple Intelligence, on devices and system versions that have it). The text, with source names and lean labels, is given to the model on the device and is not sent to any AI service. If the on-device model cannot be used, Wireloom tells you why and makes no summary. It never uses Claude instead.
- **Claude.** Nothing is sent to Anthropic until you have entered your own Anthropic API key and you press Summarize. The app then sends the text of the article, or of each source's article for a story (feed text, or reader text if Use Reader View Text is on), with headlines, source names and your lean labels for them, to Anthropic's API, using your API key. For a story with a coverage gap, the request also says how many of your sources from each lean covered it, as counts only (for example, 0 of 3 Center sources); Compare Coverage with AI in the Coverage Gap panel sends this same story summary request. The Reading Limits in the Stories settings cap how much text is sent. What you send is covered by your agreement with Anthropic and by Anthropic's privacy policy. Usage is billed to your API account. If you chose Claude in an earlier version, which sent only headlines and excerpts, Wireloom tells you about this change once before the first request.
- **Disabled.** No summaries are made, no pages are loaded for them, and nothing is sent.

Your API key is stored in the system keychain on your device. Summaries are kept on your device, each with a note of what wrote it and from which sources, so an article or story is not summarised again unless you ask for a new summary.

## Exporting and deleting your data

You can export your subscriptions, with their lean labels, as an OPML file at any time. Deleting the app deletes its data from your device. Data held by a sync service or by iCloud is managed in that service.

## Children

Wireloom does not collect data from anyone, including children.

## Changes

This policy is kept in the Wireloom repository at `Technotes/privacypolicy.markdown`, where every change to it is recorded.

## Questions

Open an issue at https://github.com/friedITguy/Wireloom/issues.
