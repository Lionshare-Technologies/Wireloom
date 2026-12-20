# Wireloom 1.1: design

What 1.1 changes on iPhone and iPad, as approved by the owner on 20 December 2026. The Mac keeps its windows and Settings in 1.1; it gets the new story linking (`StoryLinking.md`), the Topics engine (`Topics.md`) and topic sync underneath, and must keep compiling and behaving as it does today.

Built with Xcode 26.2 against the iOS 26 SDK, deployment target iOS 18.0. Nothing that exists only in the iOS 27 SDK. User-facing text says Lean, never Side.

## 1. Introduction (onboarding)

Flow and state are in `iOSNavigation.md`, "Introduction: flow and state" (`StoryIntroductionFlow`). This section is how it looks.

**Order:** Welcome, AI Summaries, iCloud (left out while an iCloud account exists), Choose Your Sources, Follow Topics.

**One frame for every page.**

- Top bar, 44 pt high, under the status bar, 16 pt from each side:
  - Leading: a round Back button (chevron.left; glass on iOS 26, plain before) from the second page on. Nothing on the first page.
  - Centre: the progress bar. One capsule per page in this run (`flow.pageCount`), each 22 pt wide and 5 pt high, 6 pt apart; capsules up to and including the current page are the accent colour, the rest the quaternary fill. It is one accessibility element: "Step 2 of 5".
  - Trailing: Skip (a text button in a glass capsule on iOS 26) on Choose Your Sources and Follow Topics only. AI Summaries has no Skip: Continue keeps the selected choice.
- The system navigation bar is hidden on every page; this bar replaces it. The edge swipe still goes back one page.
- Content scrolls between the top bar and the bottom area. Side margins 28 pt on iPhone; on iPad the content is at most 520 pt wide, centred.
- Bottom area, pinned above the safe area and above the keyboard: one primary button (capsule, 52 pt high, full width up to 520 pt, accent fill, `.glassProminent` on iOS 26 and `.borderedProminent` before, as `StoryIntroductionPrimaryButton` is today). Where the page has a real second choice, one plain text button under it. Content scrolls under the bottom area, which has the bar material behind it only when content is under it.
- A page's header, when it has one: a 72 pt rounded square (corner radius 20) filled with the accent colour at 14% holding an SF Symbol at 38 pt in the accent colour; under it the title (30 pt bold, centred, a header for VoiceOver); under it one or two lines of secondary text at body size, centred. 26 pt below the header before the page's content.
- Dynamic Type: everything scales; at accessibility sizes the content scrolls and the bottom button keeps its place. Dark mode: system colours throughout. Reduce Motion: pages cross-fade.

**Pages.**

1. **Welcome.** The app icon (84 pt), "Welcome to Wireloom", "Your news, woven together.", then the three points (Stories, Coverage Gaps, Feeds) as today: a 28 pt accent symbol in a 36 pt column, a headline-weight title and secondary text. Wording unchanged. Button: Continue.
2. **AI Summaries.** Header symbol `sparkles`, title "AI Summaries", the existing introduction sentence. Then one card per choice this build offers, in the existing order. A card: corner radius 20, quaternary fill, 14 pt by 16 pt padding; the choice's name (semibold) and its subtitle (14 pt, secondary) leading; a 26 pt circle trailing. The selected card has a 2 pt accent outline, an accent fill at 11%, and its circle is a filled accent check (`checkmark.circle.fill`); the others show `circle` in the tertiary colour. Cards are 10 pt apart. A choice that is not available on this device shows its reason as the subtitle and is dimmed, as today. When Claude is selected, the API key field opens under its card (a rounded field in the same card style, secure entry, with the existing label and help text). Under the cards, centred footnote: the existing "change this later in Settings" note, pointing at Settings > AI Summaries. Button: Continue (saves the key and confirms the choice; stays on the page when the key cannot be saved). No Skip.
   - Subtitles (these replace the old ones everywhere the choices are listed): Apple Intelligence (Local): "Runs on this iPhone. Nothing leaves the device." (iPad and Mac name their own device); Claude: "Anthropic’s Claude, with your own API key."; Disabled: "Turns off all AI features and removes the Summarize button."
3. **iCloud.** Header symbol `icloud`, the existing title and text, the existing points. Buttons: the existing primary (Use iCloud) and, under it, the existing Not Now. No Skip.
4. **Choose Your Sources.** The source picker in onboarding mode inside the frame: its own title and explanation at the top of the content (28 pt bold, leading-aligned), then its search field, filters and list, unchanged. The picker's own bottom bar and close controls are replaced by the frame's: the primary button reads "Add N Sources" (singular for 1) while N sources are selected and adds them, and "Continue Without Sources" when none is; Skip in the top bar does the same as the latter. While sources are being added the button shows its spinner. Failures keep their existing sheet.
5. **Follow Topics.** Header symbol `number`, title "Follow Topics", text "Pick the subjects you care about. Stories can then be filtered to just these." Then Wireloom's topics as chips in a centred wrapping layout, 8 pt apart: each chip a capsule 36 pt high with 14 pt side padding and the topic's name at 15 pt medium; not followed: tertiary fill, primary text; followed: accent fill, white text, with a small checkmark before the name. Tapping toggles following at once (`TopicStore.setFollowed`). VoiceOver: a button per chip with the selected trait. Footnote: "You can follow more, or make your own, in Settings › Topics." Primary button: "Follow N Topics" (singular for 1) when at least one is followed, else "Done". Skip does the same as Done and leaves what was followed as it is.

The replay from Settings (Help > Welcome Tour) shows every page in the same frame as an ordinary sheet that can be swiped away; its last button reads Done.

## 2. Settings

Root list, in order:

1. (no header) **General**
2. **News**: Stories; Coverage Gaps; Topics (value: "N followed", nothing when 0); AI Summaries (value: the short name of the current choice: Local, Claude, Off)
3. **Sources**: one row per account; Add Account; Browse Sources (opens the source picker as the Feeds tab's Add menu does); Feed Lean Labels; Import Subscriptions; Export Subscriptions
4. **Appearance**: Appearance; Tabs and Smart Feeds; Article Lists; Articles
5. **Help**: Wireloom Help; Welcome Tour; Release Notes; Themes Gallery; Bug Tracker; Troubleshooting
6. (no header) About Wireloom, with the version line as the footer

Screens:

| Screen | Contains, in order |
|---|---|
| General | Mark as Read; Confirm Mark All as Read; Unread Counts; Badge Count (with its footer); Open Links in Wireloom; then, in its own section, Notifications and System Settings (opens the system's Settings for the app) |
| Stories | Group Articles Published Within (with its footer) |
| Coverage Gaps | Coverage Gap Sensitivity; Include Closed Gaps (with their footers); then Feed Lean Labels (with its footer) |
| Topics | The Topics screen (section 5) |
| AI Summaries | Everything `StorySummaryChoiceSections` shows today |
| Appearance | Color Palette; Show Feed Icons; Grayscale Feed Icons |
| Tabs and Smart Feeds | The five Show switches |
| Article Lists | The Timeline screen, renamed, without Confirm Mark All as Read |
| Articles | Theme; Swipe Between Articles; JavaScript (with its footer) |
| Troubleshooting | Error Log; Activity Log; Account Stats; iCloud Storage Stats (when there is an iCloud account); Dinosaurs |

No setting is removed and no stored key changes. Feed Lean Labels is reachable from Sources and from Coverage Gaps. Settings opened from the AI Summary panel opens on AI Summaries; from the Coverage Gap panel, on Coverage Gaps.

## 3. The buttons on each tab

One rule for the first screen of every tab:

- **Leading: Settings** (`gearshape`), on Stories, Coverage Gaps, Feeds and Search. On Feeds, Current Activity still appears beside it while there is activity.
- **Trailing: the list's filter, then the list's main action.** Stories and Coverage Gaps: Filter, Mark All as Read (Mark All as Read is the trailing-most). Feeds: the health filter, Add. Search: none.
- A feed's or folder's article list inside Feeds keeps Back leading and has its read filter and Mark All as Read trailing, as today.
- **Your Feeds by Lean** is no longer a bar button. It is the first row of the Coverage Gaps list, above the stories, in every state of the list in which the list shows stories: a rounded card (corner radius 20, quaternary fill, 16 pt side margins to the screen, 12 pt by 14 pt padding) with "Your Feeds by Lean" (15 pt semibold), under it a lean bar 8 pt high (one segment per lean that has feeds, Left to Right in the lean colours, widths in proportion to the number of feeds, 2 pt gaps, then an outlined segment for unlabelled feeds), under it "N of M feeds labelled" (12 pt, secondary), and a chevron trailing. Tapping it calls `showFeedsBySide`, as the button did. It scrolls with the list. One accessibility element, a button, whose value reads the counts per lean. It is not shown while Coverage Gaps is locked (the locked screen already shows the mix) or while searching.

## 4. The filter on Stories and Coverage Gaps

The Filter button (`line.3.horizontal.decrease`) opens a menu; it no longer toggles Unread.

- Three items with checkmarks, any combination: **Today** (`calendar`), **Unread** (`circle.inset.filled` or the nearest symbol available on iOS 18), **Followed Topics** (`number`). The menu stays open while items are ticked (`.keepsMenuPresented`).
- Under a divider: **Choose Topics** (opens the Topics screen as a sheet).
- The button is the filled symbol in the accent colour while any option is on (as the read filter is today); its accessibility value lists the options that are on.
- Stories and Coverage Gaps remember their options separately (`StorySettings.storiesListFilter`, `coverageGapsListFilter`; Unread is the existing hide-read state). The logic is `SceneCoordinator.storyListFilter` and `setStoryListFilter(_:isOn:)`.
- ⇧⌘H still toggles Unread.
- **Filtered-by line.** While any option is on and the list has rows, the first thing in the list (under the Your Feeds by Lean card on Coverage Gaps) is a rounded line (corner radius 18, quaternary fill, 16 pt side margins): "Filtered by Today and Followed Topics" (15 pt; "Filtered by" secondary, the names semibold primary; two names joined by "and", three by commas and "and") and a Clear text button trailing, which turns every option off.
- **Empty states** (centred, like the app's other empty lists: a 54 pt tertiary symbol, a 22 pt bold title, a secondary sentence, a prominent button):
  - Followed Topics is on and no topic is followed: `number`, "No Followed Topics", "Follow a topic to see only its stories here.", Choose Topics; under it a plain Clear Filters.
  - Otherwise, any option on and nothing matches: the filter symbol, "No Stories Match" ("No Coverage Gaps Match" there), a sentence naming the options that are on, Clear Filters.
  - With no option on, the existing empty states.
- The tab's badge and the "N Unread" line count every unread story, whatever the filter. Mark All as Read marks the stories listed.
- Story rows are unchanged: they show no topics.

## 5. Topics

`Topics.md` has the engine. `TopicStore` is the model.

**Topics screen** (`TopicsScreen`): from Settings > Topics (pushed), from Choose Topics in the filter menu and from a topic on an article (a sheet with Done). Large title "Topics", a search field that filters both sections by name.

- **My Topics**: first row New Topic (`plus`, accent). Then the reader's topics by name: name; under it "N keywords · M stories"; trailing the follow control. Swipe to delete, with a confirmation.
- **Wireloom Topics**: Wireloom's topics by name: name; under it "M stories"; trailing the follow control.
- Follow control: a 26 pt button, `plus.circle` in the tertiary colour when not followed, `checkmark.circle.fill` in the accent colour when followed; it toggles at once with a light haptic. Tapping the rest of the row opens the topic.
- A topic with no current stories shows "No stories now".

**A Wireloom topic** (read-only): large title = its name. A Follow switch. Keywords as wrapping chips (28 pt high, 13 pt text, tertiary fill), the first 14 and then a "N more" chip that shows the rest. Footer: "An article gets this topic when it mentions at least N of these. Wireloom manages this topic, so its keywords cannot be changed." Then Duplicate to My Topics (opens the editor with a copy named "<name> Copy"). Then "Stories Now": up to five current stories by their headline, newest first; tapping one closes the sheet and opens the story where that is possible, otherwise the rows are not tappable.

**One of the reader's topics** (editor; also New Topic): a sheet with Cancel and Save (Save disabled until the topic is valid and changed; validation messages come from `TopicValidationError`). Name field. Keywords: one row per keyword with a delete control, and a last row with a text field "Add a keyword or phrase" (Return adds it and keeps the keyboard up; pasted text with commas or line breaks is split; duplicates ignoring case are dropped; at most `TopicStore.maximumKeywordsPerTopic`). Footer: "Words and phrases, one at a time. Accents are ignored, and so are capitals unless the keyword is short and all capitals, like US." Then a picker "An Article Must Mention" with Any keyword, At least 2 keywords, At least 3 keywords (options greater than the number of keywords are not offered); Any keyword is the default for a new topic. Its footer counts matches as the draft changes: "Matches N current stories." (from `previewMatchCount`, debounced). For an existing topic: a Follow switch, and Delete Topic (destructive, confirmed) at the end. A new topic is followed when saved.

**On an article.** After the article's text and above the Coverage section: a line above it as the Coverage section has, the small heading "Topics", then the article's topics as chips (28 pt high, 13 pt text); followed topics have the accent fill with a checkmark, the others the tertiary fill. Tapping a chip opens that topic in the Topics sheet. An article with no topics shows nothing. An article that is not part of a story shows the Topics block by itself. It follows the article theme's light and dark colours as the Coverage section does.

## 6. Sync

Followed topics and the reader's own topics sync between the reader's devices through iCloud key-value storage (`Topics.md`).
