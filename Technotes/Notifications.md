# Story notifications

Local notifications about stories, new in 1.2 (`Wireloom12Design.md` 2; topic levels and read records: section 7). There is no server: everything is decided on the device, after stories change, and nothing here uses iCloud. Settings, bookkeeping and the list are per device.

Per-feed article notifications (Feeds That Always Notify) are separate and unchanged: `UserNotificationManager` sends one for every new unread article of a feed whose switch is on, with no cooldown, as before.

## Where the code is

- **StoryKit** (pure, tested in `StoryNotificationTests.swift`): `StoryNotificationKind`, `TopicNotificationLevel`, `StoryNotificationCooldown`, `StoryNotificationRecord` and `StoryNotificationRecords` (`StoryNotificationKind.swift`); `StoryNotificationTopic`, `StoryNotificationItem`, `StoryNotificationDraft` and `StoryNotificationWording` (`StoryNotificationDraft.swift`); `StoryNotificationCooldownState` (`StoryNotificationCooldownState.swift`); `StoryNotificationEngine`, its inputs (`StoryNotificationCandidate`, `StoryNotificationSettings`, `StoryNotificationContext`), the bookkeeping (`StoryNotificationState`) and the file format (`StoryNotificationArchive`) (`StoryNotificationEngine.swift`).
- **App** (`Shared/Stories/Notifications/`): `StoryNotificationCenter` gathers the stories, runs the engine, sends and schedules system notifications, keeps the records (seen, read, deleted), the badge and the settings (each followed topic's level among them), clears read notifications from Notification Center, and tells the app delegates where a tapped notification goes. `StoryNotificationStrings` has every user-facing string.
- **Delegates**: the iOS and Mac `AppDelegate` start the center after `StoryCoordinator`, pass their badge updates to it, and show story notifications quietly while the app is in front. A tapped story notification goes to `SceneRouter.open(_:)` (iOS, `iOS/Stories/SceneRouter+StoryNotifications.swift`) or `MainWindowController.open(_:)` (Mac).

## Kinds and what qualifies

A story is a candidate when it is a multi-source story or a saved story. Sources are feeds, counted once per feed URL (`StoryCoordinator.sourceID(for:)`).

| Kind | Qualifies when | Default cooldown | Cooldown per |
|---|---|---|---|
| Updates to Saved Stories (`savedStoryUpdate`) | A saved story with Notify Me of Updates on has a source it did not have when it was saved, or at its last update | 1 hour | story |
| Stories in Followed Topics (`followedTopics`) | The story has a followed topic that notifies (below) and meets that topic's level | 2 hours | topic |
| Strong Coverage Gaps (`coverageGap`) | Coverage Gaps is unlocked and the story's listed gap (`StoryCoordinator.coverageGap(for:)`) is open and Strong | 6 hours | kind |
| Big Stories (`bigStory`) | The story has at least 5 sources, and at least half as many as the reader's feeds that published in the last 7 days (`SourceActivityIndex.didPublish`) | 3 hours | kind |
| Morning Digest (`digest`) | See below | none | — |

**Topic levels.** Following a topic only puts it in the Followed Topics filter. Each followed topic has a `TopicNotificationLevel`, per device: `none` (the default for every topic, including topics followed before this arrived: nothing is carried over from 1.2's "every followed topic notifies"), `bigStories` (the story has the topic and meets the Big Stories rule) or `allStories` (the story has the topic and at least 3 sources). `StoryNotificationEngine.qualifyingTopics` gives the topics a story qualifies for, in the store's order (followed topics by name, `localizedStandardCompare`, then ID); the story notifies under the first of them that it newly qualifies for. Unfollowing a topic forgets its level (`TopicsDidChange`), and a level kept for a topic not followed is left out of what the engine sees. A big story in no topic that notifies is left to the Big Stories kind. The Stories in Followed Topics switch still turns the whole kind off, levels and all.

The cooldown choices are 30 minutes, 1, 2, 3, 4 and 6 hours, and once a day (24 hours), in that order (`StoryNotificationCooldown.allCases`); a setting stores the choice's raw value.

**Newly qualifies.** A kind notifies about a story only when the story starts to qualify for it: `StoryNotificationState.observed` keeps, per kind (per topic for Followed Topics, under `observedKey(forTopicID:)`), every story seen qualifying, whether it notified or not. A story that qualified once and stops (a big story whose share falls) never notifies again under that kind. Time alone can make a story qualify: a gap reaches Strong when its hold ends, and `StoryCoordinator` posts `StoriesDidChange` then.

**One story, one kind.** Of followed topic, coverage gap and big story, a story notifies under the first, in that order, that it newly qualifies for and that is on; then it never notifies under another (`StoryNotificationState.claims`). A kind that is off does not claim: the story can notify under the next one. Saved-story updates are outside this rule: they repeat, and a story that notified as a big story still sends updates once saved.

**Opened stories.** A story the reader has opened (`StoryCoordinator.isOpened`) never notifies under followed topic, coverage gap or big story, and a held one is dropped when it is opened. Saved-story updates are about stories the reader has usually opened, so they notify all the same.

**Not news.** These are recorded as qualifying without notifying:
- everything, at the first evaluation after the stories have been restored on a launch with no bookkeeping (the first launch after updating, or after the file could not be read): `StoryNotificationState.isSeeded`;
- everything, while `StoryCoordinator.isRestoring` (restoring stories from the database, or backfilling after a longer window);
- Followed Topics at the next evaluation after `TopicsDidChange` (a topic followed or unfollowed, edited or synced);
- a topic's stories at the next evaluation after its level changes (`baselineTopicIDs`): raising a topic to Big Stories or All Stories notifies only about stories that qualify later, and other topics are not affected;
- Coverage Gaps at the evaluation that finds Coverage Gaps newly unlocked;
- a saved story's sources when it is saved, when Notify Me of Updates is turned on, or while Updates to Saved Stories is off (so turning it on sends nothing old).

Before the stories have been restored at all (`StoryCoordinator.snapshotVersion` is 0), and until the read statuses have been loaded after launch (`StoryOpenedState.hasLoaded`; until then every story looks unopened), an evaluation only ends cooldowns and delivers the digest; nothing about stories changes. While only the read statuses are missing, the center looks again a second later, since their loading posts nothing.

## When it runs

- After `StoriesDidChange` and `SavedStoriesDidChange`, coalesced: one evaluation a second after the first of a burst.
- After `TopicsDidChange` (with the Followed Topics baseline), and at once after a topic's level changes (with that topic's baseline).
- When the app becomes active (`appDidBecomeActive`), with the permission status refreshed.
- At the end of a background refresh (iOS): `refreshDidFinish()` waits until the new articles are in stories (`StoryCoordinator.waitUntilIdle`), then evaluates, before the widgets are encoded and the app is suspended. Also before the app is suspended after going to the background (`waitToComplete`).
- When a setting changes, and when a scheduled notification's time comes while the app runs (a timer to a second after the earliest pending one).

## Cooldown

Each kind has one cooldown, except Updates to Saved Stories, which has one per story, and Stories in Followed Topics, which has one per topic (`StoryNotificationCooldownState`, keyed by `storyID` or `topicID`). The waiting time chosen for Stories in Followed Topics (`cooldown(for: .followedTopics)`) is the length of each topic's cooldown.

- **Free.** Items that qualify outside a cooldown are sent at once, as one notification, and start a cooldown of the kind's current length. Items that qualify at the same evaluation go together (a combined notification at once) rather than one at once and the rest later. For topics, "together" is within one topic: two topics' stories at the same evaluation are two notifications.
- **During.** Items are held. Their combined notification is a pending `UNNotificationRequest` with a time-interval trigger for the cooldown's end, so the system delivers it even when the app is not running. Each held item replaces the request (same identifier, new content and badge). Each topic has its own pending request. For a saved story, its held updates fold into one: the sources it gained since the last update.
- **One held story** is worded, and opens, like a single-story notification; two or more make a combined one.
- **End.** At the cooldown's end the combined notification is delivered, and it starts the next cooldown. When the app next evaluates (or at once, if it is in front then), it becomes a record dated the cooldown's end. If the app evaluates after the next cooldown would also have ended, there is no cooldown left.
- **Changing the length** applies to the next cooldown; the current one ends when it was due.
- **Turning a kind off** removes its cooldowns, held items and pending notifications. **Turning a topic to None**, or unfollowing it, does the same for that topic alone. Lowering a topic from All Stories to Big Stories keeps what it holds.
- Nothing held is dropped, except stories opened in the meantime.

**Worked timeline** (Economy and Health at All Stories, 2-hour waiting time; `StoryNotificationCooldownTests.workedTimeline`):

| Time | Event | Result |
|---|---|---|
| 9:00 | A in Economy | "Economy" sent at once; Economy's cooldown to 11:00 |
| 9:30 | B in Health | Health has no cooldown: "Health" sent at once; Health's cooldown to 11:30 |
| 9:40 | C in Economy | Held; Economy's pending for 11:00, worded as C alone ("Economy") |
| 10:30 | D in Economy, E in Health | Economy's request replaced: "Economy · 2 New Stories" (D, then C: most sources first). E held; Health's pending for 11:30 ("Health") |
| 11:00 | Economy's ends | The system delivers it; Economy's next cooldown to 13:00 |
| 11:30 | Health's ends | E delivered; Health's next cooldown to 13:30 |
| 11:40 | App runs | Both become records, dated 11:00 and 11:30 |
| 12:00 | F in Economy | Held; Economy's pending for 13:00 |
| 13:00 | Economy's ends | F delivered; Economy's cooldown to 15:00 |
| 14:00 | G in Health | Health's cooldown ended at 13:30: sent at once |

## Pending notifications

Every story notification, pending or sent at once, is a request whose identifier is `story.` and its record's ID (kept on the record as `requestIdentifier`), in the category `STORY_NOTIFICATION_CATEGORY` (registered with the article category by `UserNotificationManager`; that call replaces every category). A combined notification keeps its ID while items are added, so adding a request replaces it. After each evaluation the center makes the pending requests match the bookkeeping: changed ones are added again, unwanted ones removed. At launch, pending story requests the bookkeeping does not know are removed.

Each request carries the badge it will bring: the unseen count plus the pending notifications due before it. They are rescheduled when the unseen count changes.

## Morning Digest

Off by default; on exactly when it has a time (`digestTime`; turning it on with `setEnabled(true, for: .digest)` sets 7:00). A repeating calendar trigger cannot carry fresh content, so at each evaluation the center builds a one-off for the next digest time and schedules it (replacing the last). Content: the multi-source stories not opened whose first article is within the 24 hours before the digest time, most sources first. The title is "Morning Digest", the subtitle "N stories since yesterday", the body the top three headlines, one per line; the record lists the top ten stories. When there are none, nothing is scheduled. Once its time has passed it becomes a record, and the next day's is scheduled. Its content is what the last evaluation before its time saw: on iOS, the last refresh, in the app or in the background.

## Wording

`StoryNotificationWording` says what to say; `StoryNotificationStrings` says it. The notification's title, subtitle and body are the record's why line, headline and context line.

| Notification | Title | Subtitle | Body |
|---|---|---|---|
| Followed topic (All Stories or Big Stories) | the topic it notified under ("Economy") | headline | "6 of your sources are covering this." |
| Followed topic, combined | "Economy · 3 New Stories" | the leading story's headline | "Plus 2 more stories." |
| Coverage gap | "Coverage Gap" | headline | "Not covered by your Right sources.", or "Only 1 of your 5 Right sources is covering this." |
| Big story | "Big Story" | headline | "9 of your sources are covering this." |
| Saved story | "Saved Story · 4 More Sources" | headline | "Capitol Ledger, Harbor Standard and 2 more." |
| Combined | "Coverage Gaps · 3 New Stories", "Big Stories · …" | the stories' topics as a list (at most 3, most common first) | the leading story's headline |
| Combined, no topics | as above | the leading story's headline | "Plus 2 more stories." |
| Digest | "Morning Digest" | "12 stories since yesterday" | the top three headlines |

"Followed Topics · 3 New Stories" is no longer made, except once for a combined notification 1.2 was holding when the app updated (below). Records keep the text they were made with.

A story's headline is the title of the article the lists show for it (its most recent in an active account), or the start of its text.

## Records and the list

`records`: every notification delivered in the last 30 days, newest first. A pending combined notification and the pending digest are not records until their time. Kept with the bookkeeping in `Notifications.json` in the app's data folder, next to `Stories.sqlite3` and `Topics.json`. A file that cannot be read is moved aside as `Notifications-unreadable.json`; the bookkeeping starts again (seeded silently) and the list is empty. Claims and observations of stories that are gone are forgotten after 30 days.

Each record has `topicID` (the topic of a followed-topic notification, else nil), `requestIdentifier`, and two states:

- **Seen** (`isSeen`): `markAllSeen()` (the list calls it when it opens) marks every record seen; tapping a notification marks its record seen. `unseenCount` is the badge.
- **Read** (`isRead`; `unreadCount`): a record becomes read when
  - the UI calls `setRead(true, recordID:)` (swipe, context menu, expanding a combined row) or `markAllRead()`;
  - its story is opened from the record: `SceneRouter.open(_:)` and `MainWindowController.open(_:)` mark the record read once they have the story's article, which covers a tap on the system notification and a tap on the row;
  - its story is opened anywhere: the center observes `StatusesDidChange`, the same signal `StoryOpenedState` uses, and when a story's lead article becomes read (and the story is now opened) every unread record of that story alone becomes read. A record of several stories (combined, digest) becomes read when each of its stories is opened or gone (`StoryNotificationRecords.recordIDsRead(byOpening:in:isOpened:)`), checked when one of them is opened. This is on the change, not the state, so a saved-story update about a story already opened is unread until the story is opened again.

  A record marked read is also seen. `setRead(false, …)` marks it unread and leaves it seen.
- **Delete**: `delete(recordID:)` and `deleteAll()` remove records. A pending notification cannot be deleted; it becomes a record at its time.

**Notification Center.** Marking a record read, and deleting it, removes its delivered notification (`removeDeliveredNotifications(withIdentifiers:)` with its request identifier). `markAllRead()` and `deleteAll()` remove every delivered story notification (identifiers starting `story.`); per-feed article notifications, which belong to `UserNotificationManager`, stay. So reading a story in the app takes its notification out of Notification Center even when the list was never opened.

## Badge

The app icon badge (iOS, `UNUserNotificationCenter.setBadgeCount`) and the Dock badge (Mac, `NSApp.dockTile.badgeLabel`) are `unseenCount`. `StoryNotificationCenter.updateBadge()` is the one place that sets them; the app delegates' old badge functions call it. Notifications sent while the app is not running carry the badge they bring.

## While the app is in front

A notification that qualifies while the app is active is recorded (the bell shows it) and not sent to the system at all: no banner, no sound, nothing in Notification Center. A pending one whose time comes while the app is active is shown with no presentation options (`willPresent` returns none for identifiers starting `story.`), and becomes a record at once. On the Mac, "active" is `NSApp.isActive`; while Wireloom is open but not frontmost, notifications are sent.

## Opening one

The delegates tell story notifications from article notifications by the `story.` identifier prefix (`StoryNotificationCenter.isStoryNotification(identifier:)`); article notifications keep their handling. `target(for:)` gives:
- a single-story record: `.story`; once the open path has the story's article, the record is marked read. `destination(forStoryID:kind:)` waits for the stories to be restored (a launch from the notification; at most 15 seconds) and gives the story's listed article and whether to show it in Coverage Gaps (a gap notification whose story still has a gap) or Stories. iOS: `SceneRouter.show` selects the tab, then `showPinnedList(articleUserInfo:)` selects the article once the list has loaded, as Handoff does; a hidden tab gives way to Feeds, which opens the article in its feed. Mac: the sidebar selects the list, then the timeline selects the article; a hidden list opens the article in its feed. If the story is gone, the list opens at the record.
- a combined notification or the digest: `.list`, which calls `openNotificationsList` (set by the UI) with the record's ID.

## Settings

In `UserDefaults.standard`, per device and not synced: `storyNotificationsEnabled.<kind>` (absent: on, except the digest), `storyNotificationsCooldown.<kind>` (the cooldown's raw value; absent: the default), `storyNotificationsDigestHour` and `storyNotificationsDigestMinute` (absent: digest off), `storyNotificationsTopicLevels` (topic ID to a `TopicNotificationLevel` raw value; a topic not there is None; not in `Topics.json`). `notificationLevel(forTopicID:)` is None for a topic not followed, `setNotificationLevel(_:forTopicID:)` does nothing for one, and `notifyingTopicCount` counts the followed topics not at None. Changing a level posts `StoryNotificationsDidChange`. `feedsThatAlwaysNotify` lists the feeds in active accounts whose per-feed switch is on, by name.

## Permission and notifications off in the system

No new prompt at launch: the existing first-launch request stays where it is (iOS: after the introduction; Mac: at launch). `requestAuthorizationIfNeeded()` asks only while the status is undetermined, for the UI to call when the reader turns a kind on. `authorizationStatus` is refreshed at start, on activation and after a request.

With notifications off in the system (or alerts off), everything runs the same: records are made, the bell shows them and the list fills; the system simply shows nothing, and the badge shows nothing without badge permission (the Mac's Dock badge is set all the same). A pending combined notification is then not delivered by the system; it becomes a record when the app next evaluates after its time.

## Screens: the list and Stories in Followed Topics

The design is `Wireloom12Design.md`, section 7. Written 22 December 2026 without a compiler; not built or run.

**The list** (`Shared/Stories/Notifications/UI/StoryNotificationsListView.swift`, both platforms; strings in `StoryNotificationUIStrings.swift`).

- A row is unread while `!record.isRead`: the dot and a semibold headline. Read, the headline is regular and the text is at 62%. The list still calls `markAllSeen()` when it shows and when the unseen count changes; that does not read anything.
- Tapping a notification of one story calls `setRead(true, recordID:)` and then `onOpenStory`. Opening one of several in place reads it, also when the list opens at it (`highlightedRecordID`).
- Swipes: trailing Delete (`delete(recordID:)`, a full swipe deletes); leading Mark as Read or Mark as Unread (`setRead`). The context menu has Open, Mark as Read or Unread, Save Story or Remove from Saved for one story (`SavedStories`), Delete, and, when the record has a `topicID` whose topic exists, Turn Off Notifications for the topic (`setNotificationLevel(.none, forTopicID:)`).
- The picture: only for a notification of one story. The row looks up `listedArticle(for:)` and then `StoryRowImageProvider.imageURL(for:mode: .small)`, the same choice as the Stories list, once per row (`task(id:)`). `StoryNotificationPicture` asks `ThumbnailDownloader.thumbnail(url:mode:feedName:articleTitle:)` and asks again on `.thumbnailDidBecomeAvailable` for its URL; on `.thumbnailDownloadDidFail` the row drops the picture. A story with no picture takes no room; one whose picture is loading has its place filled.
- The menu: `StoryNotificationsListActions` (observable) has `markAllRead()`, `deleteAll()`, `canMarkAllRead`, `canDeleteAll` and `isConfirmingDeleteAll`. Whoever shows the list makes one, passes it as `actions:`, and calls it from its menu button; `StoryNotificationsListMenuItems(actions:)` is the two items for a SwiftUI `Menu`. `deleteAll()` only asks: the list shows the confirmation and calls `StoryNotificationCenter.deleteAll()`. On iOS the sheet (`SceneCoordinator+Notifications.swift`) puts the `ellipsis` menu before the gear.

**Settings › Notifications › Stories in Followed Topics** (iOS, `iOS/Settings/FollowedTopicsNotificationSettingsView.swift`; the other kinds keep `NotificationKindSettingsView`). Notify Me; At Most, a menu of the seven waiting times; every followed topic with a menu of the three settings (`TopicNotificationLevelRow`), disabled while the kind is off; Choose Topics, which pushes `TopicsScreen()`. The row in `NotificationsSettingsView` shows `notifyingTopicCount` ("3 topics", "1 topic", "None"), or "Off". Both follow `StoryNotificationsDidChange`.

## Limits

- **Background refresh timing** is up to iOS: notifications made from articles that arrive in the background come only when the system runs a refresh (at the earliest an hour after the last). A Strong gap that appears only because time passed (the hold ending) is found at the next evaluation, which may be the next refresh.
- The digest's content is as of the last evaluation before its time; if the app has not run or refreshed since the day before, it may be thin, or absent if nothing was scheduled.
- After a digest is delivered while the app is not running, the next one is scheduled only when the app next runs or refreshes.
- A combined notification due in the same second as an evaluation may become a record before the system delivers it; it is then listed but its banner is not shown.
- iOS keeps at most 64 pending local notifications per app; there are at most a few story ones (one per kind, one per notifying topic and per saved story in a cooldown, and the digest).

## Loading 1.2's file

`Notifications.json` from 1.2 loads without loss:

- **Records** have no `isRead`: one already seen loads as read, one not seen as unread. They have no `topicID` and no `requestIdentifier`; their request identifier is `story.` and the ID, as it always was, so marking them read clears them from Notification Center too. Their stored text, "Followed Topics · 3 New Stories" included, is kept.
- **The one Followed Topics cooldown** (a cooldown with no `topicID`, `isSharedTopicCooldown`) carries what it was holding through once: its pending request keeps its identifier and is delivered at its end as "Followed Topics · N New Stories" (or as a single story), and then it ends, with no next cooldown. With nothing held it is dropped at the first evaluation. New stories meanwhile go to their topics' own cooldowns, though with every topic at None after updating there are none until the reader chooses a level. Turning the kind off drops it, as before.
- **Observations** 1.2 kept under `followedTopics` stay until pruned and are not used; claims are kept, so a story that notified under 1.2 does not notify again.

## On the Mac

The settings are the Notifications pane of the Settings window (`Mac/Preferences/Notifications/`), after Topics; `NotificationsPreferences.show()` opens it from anywhere. The pane is a SwiftUI form in a hosting controller at a fixed size. It has a checkbox and a waiting-time pop-up for each kind, the Morning Digest with its time field (7:00 when first turned on), and Feeds That Always Notify, chosen in a sheet that lists every feed by account. Turning a feed on there checks the permission first, as the feed inspector does. When the system has notifications off for Wireloom, the pane's first row says so and has a button to System Settings. The pane reads the settings again on `StoryNotificationsDidChange` and asks the system for the permission again whenever the app becomes active. Its strings are in `NotificationsPreferencesStrings.swift`. The choice of which new stories light the sidebar's dot is in the Stories pane.

A followed topic's notification setting (`Wireloom12Design.md` 7) is in three places on the Mac, all changing `StoryNotificationCenter` at once and reading it again on `StoryNotificationsDidChange`:

- **Settings › Topics, the list**: a followed topic's row has a bell between its name and its story count (`TopicNotificationBellMenu` in `Mac/Preferences/Topics/TopicNotificationControls.swift`), with a menu of None, Big Stories and All Stories. Topics that are not followed have none.
- **Settings › Topics, the detail**: under Follow, in a Wireloom topic and in the editor, a Notifications pop-up enabled while the topic is followed, with the sentence for the current setting under it (`TopicNotificationDetailControl`). Like Follow, it is not part of the editor's draft.
- **Settings › Notifications**: the Stories in Followed Topics row says how many topics notify and has a Topics… button, enabled while the kind is on, that opens a sheet with every followed topic and a pop-up each (`NotifyingTopicsSheetView`).

Choosing Big Stories or All Stories asks for the permission while the reader has not answered yet. The strings are in `TopicNotificationMacStrings.swift`.

The Notifications popover's bar has a menu with Mark All as Read and Delete All…. Delete All… closes the popover and asks in a sheet on the main window.
