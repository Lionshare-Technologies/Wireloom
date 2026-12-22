# Wireloom 1.2: design

What 1.2 changes, as approved by the owner on 21 December 2026 (mock-ups: frames R0–R3, N0–N2, S1–S3, X1–X3). 1.2 also brings the Mac the screens that 1.1 gave only to iPhone and iPad (section 6). The iPhone and iPad design of 1.1 is in `Wireloom11Design.md` and still holds except where this note changes it.

Built with Xcode 26.2 against the iOS 26 and macOS 26 SDKs; deployment targets iOS 18.0 and macOS 15.0. Nothing that exists only in the 27 SDKs. User-facing text says Lean, never Side. iCloud is used only while the app has an iCloud account (`AccountManager.shared.hasiCloudAccount`).

## 1. New, not unread (Stories and Coverage Gaps)

- **No unread counts.** The Stories and Coverage Gaps tabs (iOS), sidebar rows (Mac) and lists stop showing unread counts and the blue unread dot.
- **The dot.** A tab (sidebar row on the Mac) shows a dot, and no number, while its list has a *new* story. A story is new for a list when it first entered that list after the list's marker. The marker moves to now when the reader is on that list, scrolled to the top, with the app active ("a visit"); it also moves if stories arrive while the reader is there at the top. A story the reader has already seen gaining another source is not new.
- **Scope of the dot** (`StorySettings.storyDotScope`, one setting for both lists): The Current Filter (default; only new stories that pass the list's filter count, and changing the filter takes effect at once), Followed Topics, All Stories.
- **Rows.** A story the reader has opened is dimmed (its title, excerpt, meta line and image at reduced opacity, as Fade Read Articles does today, always on in these two lists). A story is *opened* when its lead article is read.
- **Reading.** Only opening a story marks it, and every article in it, read. Scrolling past marks nothing in Stories and Coverage Gaps, whatever the Mark as Read setting. In Feeds the setting still applies; its default becomes When Opened (readers who chose a value keep it).
- **Where you left off (iOS).** While the list has both new and seen stories, a line "New since your last visit" (12 pt semibold, uppercase, secondary, with hairlines either side) sits above the first seen story. It is fixed for the visit: it goes when the list is next opened with nothing new.
- **Stories arriving while scrolled down (iOS).** A capsule at the top of the list, under the bar: an up arrow and "N new stories" (accent fill, white, 36 pt high). Tapping scrolls to the top. The list never jumps by itself.
- **Bars (iOS).** Mark All as Read leaves Stories and Coverage Gaps. Trailing items are Filter, then the bell (`bell`; a 9 pt red dot at its top right while any notification is unseen). ⇧⌘K and the menu command do nothing in these lists.
- **Filter.** Unread is renamed Hide Opened (same stored state). New option Saved (`bookmark`): only saved stories, including ones older than the clustering window. Order: Today, Hide Opened, Followed Topics, Saved, then Choose Topics. The Filtered-by line and empty states of 1.1 cover the new option ("Nothing here is saved." and its combinations).
- **Feeds** keep unread counts, the unread dot and Mark All as Read.

## 2. Notifications

Local notifications only; there is no server. They are made when a refresh (in the app, or the system's background refresh) changes the stories.

**Kinds, and what qualifies.**

| Kind | Qualifies | Default cooldown | Cooldown applies |
|---|---|---|---|
| Updates to Saved Stories | A saved story with Notify Me of Updates on gains an article from a source it did not have | 1 hour | per story |
| Stories in Followed Topics | A story with a followed topic reaches 3 of the reader's sources | 2 hours | all topics together |
| Big Stories | A story covered by at least half of the reader's feeds that published in the last 7 days, and by at least 5 | 3 hours | all together |
| Strong Coverage Gaps | A story's coverage gap first reaches Strong (only while Coverage Gaps is unlocked) | 6 hours | all together |

- **One story, one kind, once.** A story notifies under the first kind it qualifies for in this order: saved, followed topic, coverage gap, big story; and then never again under another kind. Saved-story updates repeat, under their cooldown.
- **Cooldown.** The first item of a kind (of a story, for saved stories) is sent at once and starts the cooldown. Items qualifying during it are held; when it ends they are sent as one combined notification, which starts the next cooldown. Nothing is dropped. The combined notification is scheduled for the cooldown's end as a pending local notification and replaced as more items are held, so it arrives on time even if the app is not running. Choices: 30 minutes, 1, 2, 3, 4, 6 hours, once a day.
- **Wording.** Title: why ("Economy", "Coverage Gap", "Big Story", "Saved Story · 4 More Sources", "Followed Topics · 3 New Stories"). Subtitle: the headline, or for several stories the topics. Body: one line of context ("6 of your sources are covering this.", "Not covered by your Right sources.", "Capitol Ledger, Harbor Standard and 2 more.").
- **Opening one** shows its story in Stories (Coverage Gaps for a gap); a combined one opens the Notifications list at that row.
- **Morning Digest.** Off by default. At the chosen time, one notification "N stories since yesterday" naming the top ones (most sources first), built at the last refresh before that time. No cooldown.
- **Feeds That Always Notify.** The per-feed switch is unchanged: every new article notifies, no cooldown.
- **The list.** Every notification sent in the last 30 days, newest first, grouped Today, Yesterday, then by date. A row: a 36 pt tinted symbol tile for the kind, the why line with the time trailing, the headline, an optional context line, and a blue dot while unseen. Tapping opens the story; a combined row expands to its stories. Opening the list marks everything seen. Empty state: `bell`, "No Notifications", "Wireloom tells you about stories in topics you follow, big stories, strong coverage gaps, and updates to stories you save.", Choose Topics, Notification Settings (or Open Settings when the system has notifications off for the app).
- **Badge.** The Home Screen and Dock badge is the number of unseen notifications in the list. The Badge Count setting is removed.

## 3. Saving stories

- **Save.** In Stories and Coverage Gaps, Save (`bookmark`, filled when saved) replaces Star: in the article's toolbar when the article was opened from one of those lists, as a swipe action and in the row's context menu. Saving records the story as saved; it stars nothing, and a star never saves a story. A saved story never expires and keeps its articles and summary, unless the reader unsubscribes from their feeds; a story saved on another device has the articles this device has.
- **After saving** from the article, a message above the toolbar for 4 seconds: a filled bookmark, "Story saved", and a button Notify Me of Updates.
- **Holding Save** (iOS), or its menu (Mac): Saved (checkmark), Notify Me of Updates (checkmark), then Star This Article, which stars only the article showing.
- **Rows.** A saved story shows a small filled bookmark (accent) at the row's trailing bottom corner. In any list, a saved story that gained a source since the reader last opened it shows an Updated tag (11 pt bold uppercase, accent on accent at 14%) in its meta line.
- **Elsewhere** Star is unchanged. The Starred list is unaffected by saves: it shows starred articles only.

## 4. Settings (iOS)

- **Notifications** (new; first group, under General; also from the gear in the Notifications list): "Notify me about" with one row per kind showing its cooldown ("Every hour", "Every 2 hours"; "Off" when off), each opening a screen with a Notify Me switch and the seven cooldown choices and a footer explaining them. Footer under the group: "The first notifies at once. Anything more within that time arrives together as one notification." Then Morning Digest (Off or a time). Then Feeds That Always Notify (count; opens the list of feeds with their switches).
- **Stories**: adds "The tab’s dot shows new stories in": The Current Filter, Followed Topics, All Stories.
- **General**: Badge Count removed. Footer: "Mark as Read and Unread Counts apply to the Feeds tab. Stories and Coverage Gaps mark a story read when you open it."

## 5. Sync

Saved stories sync through iCloud key-value storage while the app has an iCloud account, as followed and custom topics do; without one they stay on the device. Markers, whether updates are on, the notification list and notification settings stay on each device.

## 6. The Mac

The Mac gets everything above and the 1.1 features it lacked, in the Mac's own forms.

- **Settings window**: two new panes, **Topics** and **Notifications**, after Stories.
  - **Topics**: a list at the left (260 pt; a search field above it; sections My Topics and Wireloom Topics; each row a follow checkbox and the name, with the story count trailing in secondary text; + and − under the list for the reader's topics) and the selected topic at the right. A Wireloom topic: its name, a Follow checkbox, its keywords as wrapping chips, the managed-by-Wireloom sentence, Duplicate to My Topics. One of the reader's: Name field, a keywords list with + and −, the "An Article Must Mention" pop-up, the "Matches N current stories." line, Follow, Delete Topic, and Revert and Save at the bottom right (Save is the default button).
  - **Notifications**: a form: one row per kind with a checkbox and a cooldown pop-up, the explanatory sentence, Morning Digest (checkbox and a time field), Feeds That Always Notify (a list of feeds with checkboxes in a sheet), and a line saying whether notifications are allowed for Wireloom with a button to System Settings.
  - **Stories pane**: adds the dot choice as a pop-up. **General pane**: Badge Count removed.
- **Sidebar**: Stories and Coverage Gaps show an accent dot (8 pt) where the unread count was while they have new stories, and nothing otherwise.
- **Timeline** for Stories and Coverage Gaps: opened stories dimmed; the leading indicator where the unread dot was now marks stories new since the last visit (there is no "new since your last visit" line or new-stories capsule on the Mac); the saved bookmark and the Updated tag as on iOS. A bar above the list while a filter is on: "Filtered by …" and Clear. The filter empty states as on iOS.
- **Toolbar**: the read filter item becomes a menu in Stories and Coverage Gaps (Today, Hide Opened, Followed Topics, Saved, Choose Topics…), filled while any option is on; the same items in the View menu. Mark All as Read is disabled in those lists. A new Notifications item (`bell`, with a red dot while any is unseen), in the default toolbar after the filter, opens a popover (360 by 480) with the list and a Notification Settings… button. The Star item becomes Save (`bookmark`) while a story from those lists is showing, with a menu holding Notify Me of Updates and Star This Article; the Article menu has the same commands.
- **Introduction**: gains the Follow Topics sheet.
- **Article**: clicking a topic chip opens Settings on Topics with that topic selected.
- **Dock badge**: unseen notifications.

## 7. Topic notifications and the Notifications list (approved 22 December 2026)

This section replaces what sections 2 and 4 say about Stories in Followed Topics and about seen notifications. Mock-ups: frames T1–T3, N1–N3, L1–L3.

**Following and notifying are separate.** Following a topic puts it in the Followed Topics filter and nothing more. Each followed topic has a notification setting (`TopicNotificationLevel`): **None** (default for a newly followed topic, and for every topic already followed when this arrives), **Big Stories**, **All Stories**. The setting is per device and is not synced. Unfollowing a topic forgets its setting.

- **All Stories:** a story with that topic reaches 3 of the reader's sources (the old followed-topics rule).
- **Big Stories:** a story with that topic meets the Big Stories rule (at least half of the reader's active feeds, and at least 5).
- **One story, one notification.** A story in several topics that notify goes to the topic that comes first by name. Order of kinds is unchanged: saved, followed topic, coverage gap, big story. The global Big Stories kind stays for big stories in no topic that notifies.
- **Waiting time per topic.** The Stories in Followed Topics waiting time (default 2 hours, the same seven choices) applies to each topic by itself: the first story in a topic is sent at once; more in that topic within the time are combined into one notification when it ends. Titles: the topic's name for one story; "Economy · 3 New Stories" for several.
- The Stories in Followed Topics switch still turns the whole kind off.

**Where the setting is.**

- **Topics screen:** each followed topic's row has a bell button (23 pt) before the follow control: `bell.slash` in the tertiary colour for None, `bell` in the accent colour for Big Stories, `bell.badge` … use `bell.and.waves.left.and.right` (accent) for All Stories. Tapping it opens a menu of the three settings with a checkmark on the current one. Topics that are not followed have no bell. VoiceOver: "Notifications for Economy", value the setting.
- **A topic's page and the editor:** under Follow, a row "Notifications" with the setting as its value and the same menu, shown while the topic is followed. Footer for the current setting: None: "This topic is only in the Followed Topics filter."; Big Stories: "Notifies you when a story in this topic is covered by at least half of your sources."; All Stories: "Notifies you about every story in this topic that three of your sources are covering."
- **Settings › Notifications:** the Stories in Followed Topics row's value is "N topics" (the number that notify), "None" when 0, "Off" when the kind is off. Its screen: the Notify Me switch; "At Most" with the waiting time and the footer "For each topic separately. The first story in a topic notifies at once; more in that topic within this time arrive together."; then "Followed topics": every followed topic by name with its setting as the value, each a menu of the three settings; footer "None: the topic is only in the Followed Topics filter. Big Stories: stories covered by at least half of your sources. All Stories: every story three of your sources are covering."; then Choose Topics (opens the Topics screen). With no followed topics, the list is replaced by "You follow no topics." and Choose Topics.
- **Introduction, Follow Topics page:** unchanged; its footnote becomes "You can follow more, make your own, and choose which ones notify you, in Settings › Topics."
- **Mac:** Settings › Topics: a bell pop-up button in each followed topic's row and a Notifications pop-up in the topic's detail. Settings › Notifications: the Stories in Followed Topics row keeps its checkbox and waiting-time pop-up and gains a "Topics…" button opening a sheet with every followed topic and a pop-up of the three settings.

**The Notifications list.**

- **Two states.** *Seen:* opening the list marks everything seen, which clears the bell's dot and the app badge (unchanged). *Read:* a row is unread (headline semibold, blue dot) until read, then quieter (regular weight, text at 62%).
- **Read** when: the reader opens the story from the row; the story is opened anywhere (its lead article becomes read); for a combined notification, when the reader expands it here or every story in it has been opened; or the reader marks it read. Marking read also removes the delivered notification from the system's Notification Center. Opening a story from the system notification marks its record read.
- **Delete:** swipe left (full swipe deletes); removes the record and the delivered system notification. **Swipe right:** Mark as Read / Mark as Unread.
- **Menu** (`ellipsis`, before the gear): Mark All as Read; Delete All (asks first: "Delete All Notifications?" / "Delete All" / "Cancel").
- **Rows** show the story's picture (52 pt, corner radius 9) trailing for a single-story notification whose story has one.
- **Context menu:** Open; Mark as Read / Mark as Unread; Save Story (single story); Delete; and for a topic notification "Turn Off Notifications for <topic>" (sets that topic to None).
- **Mac popover:** the same list; delete and mark read from the context menu and by swipe where the trackpad allows.
