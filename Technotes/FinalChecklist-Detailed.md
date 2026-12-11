# Wireloom: final checklist

> Superseded on 2026-12-07 by the short list in `FinalChecklist.md`. Kept as a reference for the exact steps and wording behind each item. Some steps describe layouts that have since changed.


Everything from Phases 5 and 6 landed on `wireloom` on 2026-12-05 without being compiled, linted or run. This is the one list of things for the owner to check. Work top to bottom; stop and report at the first failure in part 1.

Branch `finish/on-device-summaries` (2026-12-06, not merged) adds on-device summaries, the choice of Local, Claude or Disabled, and the AI Summaries screen of the introduction. The summary steps below describe that branch. It has not been compiled, linted or run either.

Branch `finish/reader-view` (2026-12-06, not merged) replaces the reader view's call to Feedbin's parser with extraction on the device, using Mozilla's Readability, and makes the reader view available in every build. Its checks are in part 3c. It has not been compiled, linted or run.

## 1. Build check

```bash
git checkout wireloom && git pull
buildscripts/wireloom-verify.sh
```

Paste `verify-report.txt` back. Three leads' work meets the compiler here for the first time, so one or two fix rounds are likely. The first run is slow, because the script now builds in its own folder.

## 2. Mac walkthrough

Run the `NetNewsWire` scheme from Xcode (Product > Clean Build Folder first). The Debug bundle identifier is `io.lionsharetech.Wireloom-DEBUG`.

0. **It launches.** The app now uses Apple's Foundation Models framework, which does not exist on macOS 15. If the app quits at launch with "Library not loaded: FoundationModels" in the crash report, stop and report it: the framework was linked strongly, and the fix is one linker setting in `Modules/StorySummarizer/Package.swift`.
1. **Introduction.** A "Welcome to Wireloom" sheet appears once on the main window, on a fresh install. Try "Label Feeds…" and "Continue". After it, the "AI Summaries" sheet of step 8 appears. To see both again: Debug > Show Introduction.
2. **Stories order.** Select Stories, sorted by date. Stories with the newest article come first.
3. **Column layout.** Choose View > Use Column Layout. The article list moves above the article and becomes a table with column headers, like Mail. The thing to check is the table itself: there should be a "Coverage" column at the right, showing the bar, the source count and any flag for rows in a multi-source story, and empty for other rows. Select a row; make the column narrower.
4. **Tooltip.** In the standard layout, hover a coverage line for the breakdown in words.
5. **Show and hide.** Settings > Stories: untick "Show Coverage Gaps", check the sidebar, tick it again.
6. **Mark All as Read** in Stories or Coverage Gaps: the badge clears, every source's unread article in the listed stories is marked too, and Undo restores them all.
7. **Help menu.** The Forum item is gone, and Wireloom Help opens Wireloom's user guide.
8. **AI Summaries sheet.** Because you have already seen the introduction, a sheet titled "AI Summaries" appears by itself, once, at the first launch of this branch. It offers Local, Claude and Disabled. On this Mac (Intel, macOS 15) Local cannot be chosen, and "Local is not available. Local summaries need macOS 26 or later." is under the choices. Claude is preselected, unless you had used the old switch: on carries over as Claude, off as Disabled. Select each choice: Claude shows the API key field, the model and the notice; Disabled shows "Summaries are off."; the sheet keeps one size. The last line reads "You can change these settings at any time in Wireloom > Settings > Stories." Click Done with Claude selected and no key: the sheet closes. It does not appear at the next launch. To see it again: Debug > Show Introduction, then Continue; or quit and run `defaults delete io.lionsharetech.Wireloom-DEBUG storySummaryIntroductionWasShown`.
9. **Settings, three choices.** Settings > Stories has "Summaries:" with three radio buttons: Local, Claude, Disabled. Local is dimmed, with "Local summaries need macOS 26 or later." under it. Select Disabled: the API key and model rows go away, the window gets shorter, and the note reads "Summaries are off." Open a multi-source article: the Coverage section has no summary block. Select Claude: the rows come back and the window grows downward, with its top edge in place.
10. **Claude, no key.** With Claude selected and the key field empty, "Summarize" appears in the Coverage section; choosing it shows a message that there is no key. Nothing has been sent.
11. **Claude, with a key.** Paste an Anthropic API key and press Return. Choose Summarize: "Summarizing…", then the summary under "AI-Generated Summary", with the line "Written by Claude Opus 5.5 from these sources' headlines and excerpts. It can contain mistakes." This is the first real request the app has ever made to the API, and it costs a few cents on your key with the default model. Quit and relaunch: the summary is still there with no new request.
12. **Wrong key, and Disabled.** Enter a wrong key and choose Summarize Again: a bad-key message appears. Then select Disabled: the summary block disappears. Select Claude again: the stored summary is back.
13. **Performance.** If you have a large set of feeds, note how long the first launch after a fresh install takes and whether the app stays responsive. Steps for measuring are in `StoryPipelinePerformance.md`.
14. **VoiceOver** (optional): a row with a coverage line is read once, and the Stories settings popups have names.

## 3. iOS walkthrough

The iOS app has never been launched. Run the `NetNewsWire-iOS` scheme on the iPhone 17 simulator. The Debug bundle identifier is `io.lionsharetech.Wireloom.iOS-DEBUG`.

1. **It launches**, with the Wireloom icon, and the introduction sheet appears. Open "Feed Lean Labels", go back, tap Continue. The "AI Summaries" screen follows. In the simulator on this Mac, Local is dimmed with a reason under it (expected: "This device does not support Apple Intelligence.", or "Local summaries need iOS 26 or later." on an older simulator) and Claude has the checkmark. Tap Disabled, then Claude: with Claude, a second group has the API key field and the Model row, and the notice is under the choices. The line under the first paragraph reads "You can change these settings at any time in Settings > Stories." Tap Done with Claude chosen and no key: the sheet closes.
2. **Add feeds** (or import the OPML you exported from the Mac, which carries the lean labels) and refresh.
3. **Sidebar.** Stories and Coverage Gaps are under Smart Feeds.
4. **Article list.** Rows in a multi-source story show the bar, the source count and possibly the flag.
5. **Article.** Open one, scroll to Coverage, tap a source headline.
6. **Feed inspector, the highest-risk screen.** Long-press a feed > Get Info. Scroll, tap every row, tap Lean, pick a position, go back and confirm the row updated. If the Lean row is missing, tell me: that is the built-in safety fallback, not a crash, and it logs "Lean row left out".
7. **Settings > Stories.** Both pickers, Feed Lean Labels and How Stories Work (which opens the introduction again; Continue leads to the AI Summaries screen). Under "Summaries" there are three rows, Local, Claude and Disabled, with a checkmark on the chosen one; Local is dimmed with its reason in the simulator. Then the same steps as Mac items 9 to 12: Disabled removes the summary block; Claude without a key gives the no-key message; with a key, a summary; a wrong key, the bad-key message.
8. **Settings > Sidebar.** Toggle Show Stories and Show Coverage Gaps.
9. **Large text.** In the simulator's Settings app, raise the text size to an accessibility size. The coverage line should stack and wrap.
10. **Dark mode.**
11. **Widget.** Send the app to the background, long-press the Home Screen, +, Wireloom, Top Stories, medium and large. In a Debug build on a free personal team the widget may show only its empty state, because Debug builds skip the shared container. That is expected, and means the widget cannot be fully checked until there is a signed non-Debug build.

## 3b. Local summaries on a real iPhone

Local summaries can only run on a device that supports Apple Intelligence, so this part needs the iPhone 17, with Apple Intelligence turned on in the Settings app and its model downloaded. Run the `NetNewsWire-iOS` scheme on the phone.

1. **It launches on the phone**, and the introduction (or, if this copy has shown it before, the AI Summaries screen by itself) appears. On a fresh install, Local has the checkmark, is not dimmed, and the text under the choices says summaries are written on this device and nothing is sent anywhere. No key field is shown. Tap Done.
2. **Settings > Stories** shows the same: Local chosen, no API key field, no Model row.
3. **First local summary.** Add feeds (or import the Mac's OPML), refresh, open a multi-source article, scroll to Coverage and tap Summarize. "Summarizing…" shows, then two short paragraphs under "AI-Generated Summary" and the line "Written on this device by Apple's on-device model from these sources' headlines and excerpts. It can contain mistakes." Note how long it took.
4. **Nothing is sent.** Turn on Airplane Mode and summarize another story: it still works. (Turn Airplane Mode off afterwards.)
5. **Quality.** Read three or four summaries against their sources. Check that the first paragraph has only facts from the headlines and excerpts, that the second compares the sources by your lean labels, that there are two paragraphs and no headings or lists, and whether a story about violence or crime is summarised or declined. Try one story in another language if you follow any.
6. **Cache.** Quit and reopen the app: the summaries are still there, with the same line under them.
7. **Unavailable, no fallback.** In the Settings app, turn Apple Intelligence off (iOS 26 only; from iOS 27 it cannot be turned off, so skip this step there). Back in Wireloom, Settings > Stories shows Local dimmed, still checked, with "Apple Intelligence is turned off. Turn it on in Settings." Tap Summarize on a story with no summary: the Coverage section says "Wireloom could not summarize on this device. Apple Intelligence is turned off. Turn it on in Settings." with Try Again. Nothing is sent to Anthropic, even if a key is stored. Turn Apple Intelligence back on; while its model downloads the reason is "Apple's on-device model is still downloading. Try again later."
8. **Switching.** Choose Claude, enter a key, and tap Summarize Again on a story with a local summary: the new summary's line names the Claude model. Choose Local again: that summary stays, still saying Claude wrote it, until Summarize Again.
9. **See the screen again.** Settings > Stories > How Stories Work, then Continue. To make it appear by itself at launch again, delete the app and reinstall, or clear `storySummaryIntroductionWasShown` from the app's defaults.

Report any message that reads "The on-device model could not summarize this story.": it means the system reported an error the app did not recognise, and the Xcode console line "a summary request failed" says which.

## 3c. Reader view (branch `finish/reader-view`)

The reader view now downloads the article's page itself and finds the article on the device with Mozilla Readability 0.6.0, in a hidden web view. It should work in this Debug build with no keys. Use `git checkout finish/reader-view`, run `buildscripts/wireloom-verify.sh`, then run the apps from Xcode.

**Mac**

1. **Available.** Select any article that has a link. The Reader View button in the toolbar is enabled (it was dimmed before), and Article > Show Reader View (Shift-Command-R) is enabled.
2. **A normal article.** Pick an article from a site that serves plain pages, such as the NetNewsWire Blog feed or a BBC News or Guardian article. Click Reader View. The button animates for a second or two, then the article's full text appears in the current theme, with its images, and the button shows as on. The menu item has a checkmark. Click a link in the text: it opens in the browser. Click the button again: the feed's version comes back. Click it once more: the reader view comes back at once, without the animation (the extracted article is kept).
3. **Right to left** (optional). If you follow a site in Arabic, Persian or Hebrew, its reader view reads right to left.
4. **A site that needs JavaScript.** Use an article from a site that builds its pages with scripts (if none of your feeds is one, subscribe to a YouTube channel's feed; its articles link to youtube.com watch pages). Click Reader View. Expected: within a few seconds the button shows its failed state and the feed's version of the article stays. Some such sites instead give a short reader view that only says JavaScript is needed, or the page's description; that is also expected. Click the button again to retry: it fails the same way. A hang longer than 45 seconds, or a crash, is a bug.
5. **A paywalled article** (for example from the New York Times, Wall Street Journal or Financial Times feeds). Expected: either the opening paragraphs only, or the failed state. The app never shows a sign-in page and never uses your browser's sign-in.
6. **Always use reader view.** Right-click a feed whose articles worked in step 2 and choose Always Use Reader View; it gets a checkmark, and the feed inspector (Command-I) shows "Always use Reader view" ticked and enabled. Select its articles one by one: each shows the loading page briefly, then the reader view. Move quickly up and down the list with the arrow keys: the article shown always matches the selected row. Do the same for the feed from step 4: the loading page is replaced by the feed's version of the article, and the button shows the failed state (before this branch the loading page stayed). Untick the setting in the inspector, and the context menu checkmark goes.
7. **Relaunch.** With a reader view showing, quit and relaunch: the same article comes back in reader view.
8. **Offline.** Turn off Wi-Fi and click Reader View on an article not opened yet: the button shows the failed state promptly. Turn Wi-Fi back on.
9. **Nothing left behind** (optional). In Activity Monitor, search for "Wireloom": after a few extractions, there is no growing list of web content processes. Hidden web views are released after each extraction.
10. **Only the article's site** (optional, needs LuLu or Little Snitch). Clear the firewall's log, click Reader View on an article whose page has many images and ads: while the button is animating, the only new connection is to the article's own host (and any host it redirects to). Images in the reader view load once it is shown, from their own hosts, as for any article.
11. **Credits.** Wireloom > About Wireloom: the credits say "Reader view uses Readability by Mozilla, copyright 2010 Arc90 Inc, used under the Apache License, Version 2.0.", with a link.

**iOS**

1. **Available.** Open an article: the Reader View button in the toolbar is enabled. Tap it: it animates, then the reader view appears. Tap again for the feed's version.
2. **Menu and keyboard.** Long-press in the article: "Show Reader View" is in the menu and works. On an iPad with a keyboard, Shift-Command-R toggles it.
3. **The failing and paywalled articles** from Mac steps 4 and 5: the button shows the failed state and the feed's version stays.
4. **Always use reader view.** Long-press a feed > Get Info: "Always Use Reader View" is enabled (it was dimmed before). Turn it on, go back and open its articles: each opens in reader view. Turn it off again.
5. **Relaunch.** With a reader view showing, send the app to the background, stop it from Xcode and run it again: the article comes back in reader view.
6. **About.** Settings > About: the Readability line, with a link, under the NetNewsWire line.

## 3d. Stories list (branch `finish/stories-list`)

Two changes to Stories and Coverage Gaps: rows are not branded with one source, and choosing another source in the Coverage section keeps you in the list. Use `git checkout finish/stories-list`, run `buildscripts/wireloom-verify.sh`, then run the apps from Xcode. Not compiled, linted or run.

**Mac, the rows**

1. **No source on the row.** Select Stories. No row shows a feed name or a feed icon. Each has one line with the coverage (bar, source count, and the flag if any) at the left and the date at the right, then the headline (and summary). There is no separate coverage line under it and no empty first line. Settings > Timeline, untick the feed name and date above the title: that line, coverage and date together, moves below the text. Make the list as narrow as it goes: the date stays whole, the bar shrinks and then the coverage text is cut short with an ellipsis, and the two never overlap. The same in Coverage Gaps. Select Today, All Unread and a feed: they look exactly as before, with names and icons.
2. **Images, whatever the Thumbnails setting.** With Settings > Timeline > Thumbnails at None (a new install), story rows whose story has an image show it small, at the left of the row where the feed icon used to be, with the coverage and date line, the headline and the summary to its right, and the unread dot where it always is. The image is 76 points square with rounded corners, the size small thumbnails have everywhere (the feed icon it replaces was 24, 36 or 48 points, by the Feed Icon Size setting). A story row with no image has its text start further left, at the full width. Today, All Unread and feeds show no images. Go back and forth between Stories and Today several times, scrolling each: Stories always has its images and rows tall enough for them, Today never has images or rows with empty space, and no row's text is clipped or overlaps. Choose Small: Stories looks the same, and the other lists now show thumbnails too, at the right as before. Choose Large: in every list the image is below the text, and behind every image there is a faint fill as wide as the widest images, with the same rounded corners, so a square or tall image sits centred on it instead of in empty space. Wide images look as before. Check it in light and dark mode and on a selected row, and scroll quickly: while an image loads the fill alone shows, and the row does not change height or shade when the image arrives. Choose None again: only Stories and Coverage Gaps keep their images. The setting's pop-up always shows what you chose. Open a story's article with None: its picture appears as usual. Rows whose story has no image anywhere have none, and their text uses the full width. No row shows an outlet's logo.
3. **The image is the article's own.** Pick a story row with an image and open the article: the image is one the feed supplied for it (usually the picture at the top of the feed's version). Compare with the same article's row in its feed's list: the same image.
4. **Another source's image.** Find a story whose listed article has no image in its own feed's list (a text-only feed helps) while another source's article has one: the story row shows that other image. This is the least likely step to turn up by chance; say if you cannot find one.
5. **Feed Icons setting.** Settings > Timeline > Feed Icons, Always: Stories and Coverage Gaps still show no icons, and other lists do. Put it back.
6. **Other settings.** Change text size, number of lines, full titles, and "feed name and date above title": story rows follow each one, and the row heights are right (no clipped or overlapping text, no gap where an icon was). In Today and in a feed, the coverage line is still on its own line under the feed name and date.
7. **Column layout.** View > Use Column Layout, in Stories: the Feed column is empty, with no icon; Title, Date and Coverage are filled. In Today the Feed column is filled as before. Switch between Stories and Today a few times in both layouts: names and icons never leak into Stories, and never go missing from Today.

7a. **Icon slot, Small thumbnails.** Settings > Timeline > Thumbnails, Small. In Today, All Unread, a folder, a search and a single feed's list, each row has: a 76-point slot at the left holding the feed's icon on a faint background, its top level with the top of the first line; the first line to its right, with the feed name at the left of the text and the date at the right edge; the article's image, also 76 points, at the right, directly under the date; and the headline and summary between the two. The image is one line lower than the icon. A row with a coverage line has it under the feed name, above the headline, and it stops short of the image: the image is at the same height as in rows without a coverage line, and in a narrow list the coverage text is cut short, never drawn over the image. A row with no article image still has the icon slot, and its text and coverage line run to the right edge. Text longer than either slot stays in its column; it does not wrap under the icon or the image. Rows with little text are taller than before; none is clipped or overlapping, also after resizing the window and after switching lists. Icons are sharp, not enlarged: a large enough icon fills the slot, a smaller one sits centred at its own size (icons the app stored earlier stay small until they are fetched again; see Known Issues). Untick "feed name and date above title": both slots start at the top of the row, level. Check a selected row and dark mode.
7b. **Icon slot, the settings.** Feed Icons, Never: no icon slot; the article image is directly under the date, and here too a coverage line no longer pushes it down but stops short of it (before this branch the image moved down with the text). Automatic and Always: the slot, in a single feed's list too. Feed Icon Size: no effect while Thumbnails is Small. Thumbnails None or Large: icons at their set size at the top of the row, as before, and a large image still sits below the text and its coverage line. Column layout: unchanged. Stories and Coverage Gaps: unchanged, no icon, image at the left from the top of the row.

**Mac, another source**

8. **It stays in Stories.** In Stories, select a row and scroll to Coverage. Click another source. The article pane shows that source's article, with its own source name, icon, title and date at the top. The sidebar is still on Stories, the list has not moved, and the same row is still selected with the same headline and image.
9. **Round trip.** In the new article's Coverage section, the first source is listed. Click a third source, then the first one: each opens, and the last shows the row's own article again.
10. **Commands act on the article shown.** With another source showing: Reader View shows that source's page; Share and Copy Article URL give its link; Open in Browser opens its page; the toolbar's read button and star change it (check in that source's own feed afterwards), and the row's dot and star do not change. Undo works for read and star.
11. **Marked read.** Before step 8, note a source that is unread in its own feed. After opening it from Coverage, it is read there.
12. **Back to the row.** With another source showing, click the selected row: the pane shows the row's article again. Select another row: its own article shows. Arrow keys and Next Unread move from the selected row, not from the other source.
13. **Updates underneath.** With another source showing, refresh. The pane keeps the article; its Coverage section updates if the story gains a source. Choose Summarize there: the summary appears in that page.
14. **Relaunch.** With another source showing, quit and relaunch: Stories is selected, the same row is selected, and the pane shows the row's own article from the top.
15. **Elsewhere, unchanged.** In Today, open an article in a multi-source story and click a source: as before, it is selected in the list if it is there, and otherwise the sidebar switches to its feed.

**iOS**

16. **Rows.** Stories and Coverage Gaps rows show no feed name and no icon, and the coverage is on the date's line, at the left, as on the Mac (also with the line set below the title). In Today the coverage line is still under the feed name and date. With Settings > Timeline > Thumbnails at None, story rows show the image small at the left, with the text beside it, and other timelines show none; go between Stories and Today a few times and check both stay right. With Small and Large every timeline follows the setting: other timelines keep the small image at the right, and with Large every timeline has the faint fill behind the image (check light, dark and a selected row). At an accessibility text size the story image stays below the text, as before.
16a. **Icon slot.** With Thumbnails at Small, Today, a folder and a single feed's timeline show the same row as on the Mac (step 7a): icon slot at the left from the top, article image at the right under the date and one line lower, coverage line stopping short of the image. Feed Icons set to Never removes the icon slot. At an accessibility text size the stacked layout is unchanged, with the icon at its usual size.
17. **Large text.** At an accessibility text size, story rows stack the date, then the coverage (bar, count, flag, each on its own line), then the headline, with the image (if thumbnails are on) below the text. There is no empty line where the feed name was.
18. **VoiceOver** (optional): a story row is read without a feed name.
19. **Another source, iPhone.** In Stories, open a story, scroll to Coverage, tap another source. The article view changes to that source in place, with its name and icon at the top. Back returns to the Stories list, not to a feed.
20. **Another source, iPad.** The same in three columns: the sidebar stays on Stories and the row stays selected. Tap the selected row: its own article comes back.
21. **Commands.** With another source showing: the read and star buttons, Reader View, the share sheet and Open in Browser act on it. Previous, Next and swiping move to the stories before and after the selected row.
22. **Elsewhere, unchanged.** In Today, tapping a source switches to its feed and opens the article, as before.

## 4. Decisions that need approval

Built in the plainest standard way and waiting for a yes, a no or a change.

**Still pending from Phase 4 (iOS)**
- The iOS lean picker: a list of the five positions with a colour dot per row.
- The iOS Feed Lean Labels screen.

**Summaries: Local, Claude or Disabled (branch `finish/on-device-summaries`)**
- The three names, as given: "Local", "Claude", "Disabled". On the Mac they are radio buttons after "Summaries:"; on iOS, three rows with a checkmark under the header "Summaries".
- The text under the choice. Local: "Summaries are written on this device by Apple's on-device model. Nothing is sent anywhere. Summaries are written by AI and can contain mistakes." Claude: "Choosing Summarize in an article's Coverage section sends that story's headlines and article excerpts, with their source names and lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you choose Summarize. Summaries are written by AI and can contain mistakes." (the earlier notice, without "When this is on" and "while this is off"). Disabled: "Summaries are off."
- Why Local cannot be chosen, shown dimmed under or beside it: "This device does not support Apple Intelligence."; "Local summaries need macOS 26 or later." / "Local summaries need iOS 26 or later."; "Apple Intelligence is turned off. Turn it on in System Settings." (Mac) / "Apple Intelligence is turned off. Turn it on in Settings." (iOS); "Apple's on-device model is still downloading. Try again later."; "Apple's on-device model is not available right now."
- The line under a local summary: "Written on this device by Apple's on-device model from these sources' headlines and excerpts. It can contain mistakes."
- Messages in the summary block with Local chosen: "Wireloom could not summarize on this device." followed by the reason above; "This story is too long for the on-device model to summarize."; "The on-device model does not support this story's language."; "The on-device model declined to summarize this story."; "The on-device model is busy. Try again in a minute."; "The on-device model did not return a complete summary."; "The on-device model could not summarize this story."
- The preselected choice: Local where the on-device model is ready, Claude elsewhere, and it follows the device until the user chooses in the settings or finishes the AI Summaries screen, which stores the choice showing.
- A summary written by one provider stays, with its own line, after the user switches to the other.
- The Mac Stories pane hides the API key and model rows unless Claude is chosen, and the Settings window changes height.
- The on-device model's limits: up to 6 sources, headlines cut at 150 characters and excerpts at 400, one more try with shorter text if the model reports that the request did not fit.
- The on-device instructions (`SummaryPrompt.onDeviceInstructions`): the same task and rules as the Claude prompt, in fewer words.
- The on-device model runs with Apple's guardrail setting for turning supplied text into other text (`permissiveContentTransformations`), which Apple documents for summarising news. With the default setting, stories about violence or crime are often refused.

**AI Summaries screen of the introduction (branch `finish/on-device-summaries`)**
- Title "AI Summaries". First paragraph: "Wireloom can write a short summary of a story when you choose Summarize in an article's Coverage section. Choose how summaries are written."
- "You can change these settings at any time in Wireloom > Settings > Stories." (Mac) and "You can change these settings at any time in Settings > Stories." (iOS). On the Mac it is the last line of the sheet; on iOS it is the small text under the first paragraph.
- Mac: a second sheet after the introduction's, the same width (480 points), with radio buttons, the details for the chosen option, and Done. The sheet keeps the size of its largest state (Claude), so there is empty space with Local or Disabled. "Local is not available." and the reason appear under the radio buttons when it applies. The Claude details reuse "Anthropic API key:", "Paste your API key" and "Model:".
- iOS: a second screen pushed in the same form sheet, with the same rows as Settings > Stories, and Done.
- The introduction's first screen now ends with "Continue" instead of "Done", on both platforms.
- Done, Return and Esc on the Mac, and Done or swiping the sheet away on iOS, all store the choice showing and any key typed.
- People who had seen the introduction get the AI Summaries screen by itself, once, at the next launch.

**Summaries with Claude**
- Default model: Claude Opus 5.5 (a few cents per summary). Claude Haiku 5.5 is about 40 times cheaper and probably good enough for two short paragraphs. The user can choose either way; this is only which is preselected.
- Refusal fallback: if the chosen model declines a story, the request lets Anthropic's API retry on another model in the same call.
- The notice text: see the Claude text under "Summaries: Local, Claude or Disabled" above.
- The summary block: placed after the bar and count line and above the columns; heading "AI-Generated Summary"; a dimmed note naming the model; links "Summarize", "Summarize Again" and "Try Again".
- Control labels: "Anthropic API key:", "Model:" (the switch "Summarize stories with Claude" is replaced by the three choices).
- The prompt sent to the model (in `Modules/StorySummarizer/Sources/StorySummarizer/SummaryPrompt.swift`).

**Introduction**
- Title "Welcome to Wireloom", three topics with system symbols, and this text:
  - Stories: "When several of your feeds report the same event, Wireloom groups their articles into one story. The article list shows how many sources cover it, and each article has a Coverage section that lists the others."
  - Lean Labels: "A feed can carry a label from Left to Right. Wireloom suggests labels for some well-known outlets, but they are only suggestions. You decide: confirm, change or clear any label."
  - Coverage Gaps: "A coverage gap is a story that your feeds on one side have covered and your feeds on the other side have not. Wireloom flags these stories and lists them under Coverage Gaps."
- On the Mac it can be reopened only from the Debug menu.

**Widget**
- Name "Top Stories"; medium shows 3 stories and large shows 7; each row is a headline over the bar, the source count and the flag.
- Ranking: stories with an article in the last 24 hours, most sources first.
- Empty text: "There are no stories with two or more sources yet."

**Other interface additions**
- Mac column layout: a "Coverage" column, always present, 150 points wide, not sortable.
- Stories ordering: each story is listed by its most recent article, so the date shown is the date sorted by. A read story shows as unread again when a new source covers it.
- Mark All as Read in Stories and Coverage Gaps marks every source's unread article in the listed stories (owner's decision, 2026-12-06).
- Settings: a "Sidebar:" row on the Mac with "Show Stories" and "Show Coverage Gaps"; the same two toggles on iOS; a "How Stories Work" row on iOS.
- The forum item is removed from the Mac Help menu and iOS Settings.

**Stories list (branch `finish/stories-list`)**
- Stories and Coverage Gaps show the story image even when Thumbnails is None, as Small (owner's decision, 2026-12-06). Still to approve: nothing in the Timeline settings mentions the exception, and with None these two lists download images while no other list does.
- In story rows the small image is at the left, where the feed icon was (owner's decision, 2026-12-06). Still to judge by eye: a row with no image starts its text further left, which gives a ragged left edge; the image is 76 points against the icon's 24 to 48; and its top lines up with the top of the row's text. The layouts are not mirrored for right-to-left languages, here or anywhere else in the article list, so the image is at the left there too. At accessibility text sizes on iOS it stays below the text.
- The feed icon slot with Small thumbnails (owner's design, 2026-12-06, positions revised the same day: icon at the top of the row, article image directly under the date and never moved by a coverage line). Still to approve or judge by eye: the two slots are a line apart in height; the coverage line is narrower beside an image and is cut short sooner; the same image position now applies with Feed Icons set to Never, which changes that existing layout; small icons sit centred on the slot's background and the generic feed icon fills it; with the feed name and date below the title both slots start at the top of the row; and the iOS Timeline settings previews do not show the slot.
- Large thumbnails get a faint fill behind the image in every list (owner's decision, 2026-12-06). The fill is the colour the app already uses for a thumbnail that has not loaded: the system's tertiary fill on the Mac and quaternary fill on iOS. Still to judge by eye: how faint it is, and how it looks on a selected row.
- In a story row the coverage line is on the date's line, in the feed name's place (owner's decision, 2026-12-06). Still to judge by eye: how the bar and count line up with the date, and how the line looks when cut short in a narrow list. At accessibility text sizes on iOS the coverage stays stacked under the date.
- Feed Icons set to Always shows no icon in these two lists.
- The Mac column layout keeps its Feed column in these two lists, empty, and shows no images (it never does).
- When the listed article has no image, the other articles are tried most recent first.
- VoiceOver on iOS reads a story row without a feed name.
- With another source in the article pane, the row's unread dot and star go on describing the row's article while the toolbar describes the article shown.
- Going back to the row's article: choose its source in Coverage, or select the row again (a click on the selected row on the Mac).
- A relaunch shows the row's own article, not the other source.
- AppleScript's current article and selected articles are the article in the pane.
- The row's context menu and swipe actions act on the row's article and still name its feed.

**Colour contrast, for information**
- Three light-mode lean colours (Lean Left, Center, Lean Right) have less than 3:1 contrast against white. No text is drawn in them and coverage is always available in words. Changing them would change the approved palette, so they are left alone.

## 5. Decisions only the owner can make

- **Distribution channel.** None chosen; the options are in `Releasing.md`. Every one needs a paid Apple Developer Program membership.
- **Version number.** Still upstream's 7.4.
- **GitHub Discussions.** Enable it and restore the forum item, or leave both off.
- **Upstream Help items.** Keep or change "How to Support NetNewsWire" and "Add NetNewsWire News Feed". Wireloom Help now opens Wireloom's own user guide.
- **GitHub Actions.** The workflow is ready to run on `wireloom` with unsigned builds only; turn Actions on for the fork if wanted.
- **Documents to read.** `README.md`, `Technotes/UserGuide.md`, `Technotes/privacypolicy.markdown`, `Technotes/ReleaseNotes-Wireloom.md`, `CONTRIBUTING.md`. They carry the project's name and were not reviewed by the owner.

**Reader view (branch `finish/reader-view`)**
- No new interface. The Reader View button, its loading animation, its failed state and the article display are unchanged; they are now enabled in every build.
- The credit wording: "Reader view uses Readability by Mozilla, copyright 2010 Arc90 Inc, used under the Apache License, Version 2.0." in the Mac credits (under the NetNewsWire line) and the iOS About screen.
- On the Mac, a failed reader view for a feed set to always use it now shows the feed's version of the article instead of leaving the loading page up.
- Limits: 8 MB per page, 30 seconds without data from the server, 45 seconds in all, and at least 140 characters of text.

## 6. Known to be unverified

- Nothing in Phases 5 and 6 has been compiled or run.
- No request has ever been made to Anthropic's API from the app.
- The on-device reader view (branch `finish/reader-view`) has never been compiled or run.
- Branch `finish/stories-list` has never been compiled or run. Its unit tests cover the order in which a story's articles are tried for an image, what choosing a source does, and which article the commands act on; everything on screen is unchecked.
- Branch `finish/on-device-summaries` has not been compiled. Its on-device code was written against Apple's online documentation for the Foundation Models framework, cannot run on the development Mac, and has never produced a summary. Whether the app still launches on macOS 15 and iOS 18 with the framework linked is checked by Mac step 0.
- Performance changes were reasoned from code; nothing was timed. A test checks that the faster clustering path gives the same stories as the old one.
- Clustering thresholds were tuned on invented fixtures. The quality of the groupings on real feeds is for the owner to judge by reading the Stories list.
- The widget cannot be fully exercised in a Debug build on a free personal team.

See also `KnownIssues.md`.
