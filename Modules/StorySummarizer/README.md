# StorySummarizer

Wireloom's optional AI summaries, of one article or of a whole story across its sources. A summary is written on the device by Apple's on-device model, by Claude through the Anthropic Messages API with the user's own API key, or (designed, not built) by Apple's Private Cloud Compute. See `Technotes/AISummaryDesign.md`.

- `SummaryScope`, `SummaryTrigger`, `SummaryPressRule`: Article or Story, which scope a toolbar press opens on, and what a press does (start, show the stored summary, wait, or ask for the one-time confirmation).
- `SummaryProviderChoice` and `SummaryProvider`: the user's choice (Local, Private Cloud Compute, Claude or Disabled), the choice in effect before they make one, and how the earlier on/off setting carries over. Private Cloud Compute is listed only in builds made with the `WIRELOOM_PRIVATE_CLOUD_COMPUTE` condition.
- `SummaryReadingLimits` and `SummaryLimits`: the three Reading Limits in Settings, and the caps a request is built with for each provider. The on-device model's are fixed.
- `SummarySourceGatherer`: reads pages with the app's Reader View (`SummaryPageReader`), four at a time, and falls back to the feed's text ("Excerpt only") or leaves a source out ("Not read"). Nothing is loaded in Low Data Mode.
- `SummaryArticle`: one article per source, picked from a story within a source limit, keeping every side; with the text read for it.
- `SummaryPrompt`: instructions for each scope and provider, and the user message built from the articles.
- `SummaryOutput` and `SummaryOutputParser`: the line-tagged reply (`LEAD:`, `POINT:`, `AGREE:`, `LEFT:`, `CENTER:`, `RIGHT:`, `NODIFF:`) read into parts as it streams in.
- `StorySummarizer`: checks its input, then streams one request (Claude, Private Cloud Compute) or condenses long text in stages first (on the device).
- `AnthropicMessagesClient`: the Anthropic client (`POST /v1/messages`, streamed with server-sent events; one-piece requests remain).
- `OnDeviceSummaryClient` and `OnDeviceSummaryModel`: the on-device client and its availability, through Apple's Foundation Models framework (iOS 26 and macOS 26, on devices that support Apple Intelligence). It makes no network request.
- `PrivateCloudSummaryClient`: a stub that always fails as unavailable.
- `SummaryFreshness`: whether a story or article has changed since its summary.

Tests use fakes for the clients and the page reader.

The Foundation Models framework is imported only where the SDK has it, and used only inside availability checks, so the package still loads on macOS 15 and iOS 18.

The package never stores the key and never logs it or a request body. The app keeps the key in the keychain and decides when a request may be made (see `StorySummaryController` in `Shared/Stories/`).
