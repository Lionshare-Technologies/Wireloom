//
//  StoryNotificationUIStrings.swift
//  Wireloom
//
//  Every word the Notifications list and the Notifications settings show
//  (Technotes/Wireloom12Design.md, sections 2, 4 and 7). What a notification
//  itself says is in StoryNotificationStrings.swift. Typographic quotes and
//  apostrophes as in the rest of the app.
//

import Foundation
import StoryKit

enum StoryNotificationUIStrings {

	// MARK: - The list

	static var title: String {
		NSLocalizedString("Notifications", comment: "Notifications: title of the list of notifications, and of the Notifications settings")
	}

	static var done: String {
		NSLocalizedString("Done", comment: "Done")
	}

	static var today: String {
		NSLocalizedString("Today", comment: "Notifications list: header of the notifications sent today")
	}

	static var yesterday: String {
		NSLocalizedString("Yesterday", comment: "Notifications list: header of the notifications sent yesterday")
	}

	/// The time of a notification sent less than a minute ago.
	static var now: String {
		NSLocalizedString("Now", comment: "Notifications list: the time shown for a notification sent less than a minute ago")
	}

	// MARK: - The empty list

	static var emptyTitle: String {
		NSLocalizedString("No Notifications", comment: "Notifications list: title shown when there are no notifications")
	}

	static var emptyMessage: String {
		NSLocalizedString("Wireloom tells you about stories in topics you follow, big stories, strong coverage gaps, and updates to stories you save.", comment: "Notifications list: explains what notifies, when there are no notifications")
	}

	static var notificationsAreOff: String {
		NSLocalizedString("Notifications are turned off for Wireloom in Settings.", comment: "Notifications: shown when the system has notifications turned off for the app")
	}

	static var chooseTopics: String {
		NSLocalizedString("Choose Topics", comment: "Notifications list: button that opens the Topics screen")
	}

	static var notificationSettings: String {
		NSLocalizedString("Notification Settings", comment: "Notifications list: button that opens the Notifications settings, and the name of the gear button")
	}

	static var openSettings: String {
		NSLocalizedString("Open Settings", comment: "Open Settings button")
	}

	// MARK: - A notification's actions

	static var open: String {
		NSLocalizedString("Open", comment: "Notifications list: command that opens a notification’s story, or shows its stories")
	}

	static var markAsRead: String {
		NSLocalizedString("Mark as Read", comment: "Notifications list: command and swipe action that marks a notification read")
	}

	static var markAsUnread: String {
		NSLocalizedString("Mark as Unread", comment: "Notifications list: command and swipe action that marks a notification unread")
	}

	static var delete: String {
		NSLocalizedString("Delete", comment: "Notifications list: command and swipe action that deletes a notification")
	}

	/// "Turn Off Notifications for Economy".
	static func turnOffNotifications(forTopicNamed name: String) -> String {
		let format = NSLocalizedString("Turn Off Notifications for %@", comment: "Notifications list: command on a topic’s notification that sets the topic to notify about nothing; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	// MARK: - The list's menu

	static var markAllAsRead: String {
		NSLocalizedString("Mark All as Read", comment: "Notifications list: command that marks every notification read")
	}

	static var deleteAll: String {
		NSLocalizedString("Delete All", comment: "Notifications list: command that deletes every notification, and the confirmation’s button")
	}

	static var deleteAllConfirmationTitle: String {
		NSLocalizedString("Delete All Notifications?", comment: "Notifications list: title of the confirmation before deleting every notification")
	}

	static var cancel: String {
		NSLocalizedString("Cancel", comment: "Cancel")
	}

	/// The name of the button that opens the list's menu.
	static var moreActions: String {
		NSLocalizedString("More", comment: "Notifications list: accessibility label of the button that opens the menu with Mark All as Read and Delete All")
	}

	// MARK: - VoiceOver

	/// The kind of a notification, read before its row.
	static func accessibilityKind(_ kind: StoryNotificationKind) -> String {
		switch kind {
		case .savedStoryUpdate:
			NSLocalizedString("Saved story", comment: "Notifications list, VoiceOver: the kind of a notification about a saved story")
		case .followedTopics:
			NSLocalizedString("Followed topics", comment: "Notifications list, VoiceOver: the kind of a notification about stories in followed topics")
		case .coverageGap:
			NSLocalizedString("Coverage gap", comment: "Notifications list, VoiceOver: the kind of a notification about a coverage gap")
		case .bigStory:
			NSLocalizedString("Big story", comment: "Notifications list, VoiceOver: the kind of a notification about a big story")
		case .digest:
			NSLocalizedString("Morning digest", comment: "Notifications list, VoiceOver: the kind of the Morning Digest’s notification")
		}
	}

	static var accessibilityUnread: String {
		NSLocalizedString("Unread", comment: "Notifications list, VoiceOver: read for a notification that is not read")
	}

	static var accessibilityExpanded: String {
		NSLocalizedString("Expanded", comment: "Notifications list, VoiceOver: a notification of several stories with its stories showing")
	}

	static var accessibilityCollapsed: String {
		NSLocalizedString("Collapsed", comment: "Notifications list, VoiceOver: a notification of several stories with its stories not showing")
	}

	static var accessibilityNoLongerAvailable: String {
		NSLocalizedString("No longer available", comment: "Notifications list, VoiceOver: read for a notification whose stories no longer exist")
	}

	// MARK: - Settings: the kinds

	static var notifyMeAboutHeader: String {
		NSLocalizedString("Notify me about", comment: "Notifications settings: header of the kinds of notification")
	}

	static var kindsFooter: String {
		NSLocalizedString("The first notifies at once. Anything more within that time arrives together as one notification.", comment: "Notifications settings: explains the time shown beside each kind of notification")
	}

	/// The kind's name in Settings. The digest's is its switch's label.
	static func settingsTitle(_ kind: StoryNotificationKind) -> String {
		switch kind {
		case .savedStoryUpdate:
			NSLocalizedString("Updates to Saved Stories", comment: "Notifications settings: the kind of notification for saved stories that gain sources")
		case .followedTopics:
			NSLocalizedString("Stories in Followed Topics", comment: "Notifications settings: the kind of notification for stories in topics the reader follows")
		case .bigStory:
			NSLocalizedString("Big Stories", comment: "Notifications settings: the kind of notification for stories most of the reader’s sources cover")
		case .coverageGap:
			NSLocalizedString("Strong Coverage Gaps", comment: "Notifications settings: the kind of notification for stories whose coverage gap is strong")
		case .digest:
			morningDigest
		}
	}

	static var off: String {
		NSLocalizedString("Off", comment: "Notifications settings: shown beside a kind of notification that is turned off")
	}

	/// Beside a kind in the Notifications settings: "Every 2 hours".
	static func cooldownValue(_ cooldown: StoryNotificationCooldown) -> String {
		switch cooldown {
		case .thirtyMinutes:
			NSLocalizedString("Every 30 minutes", comment: "Notifications settings: beside a kind that notifies at most every 30 minutes")
		case .oneHour:
			NSLocalizedString("Every hour", comment: "Notifications settings: beside a kind that notifies at most every hour")
		case .twoHours:
			NSLocalizedString("Every 2 hours", comment: "Notifications settings: beside a kind that notifies at most every 2 hours")
		case .threeHours:
			NSLocalizedString("Every 3 hours", comment: "Notifications settings: beside a kind that notifies at most every 3 hours")
		case .fourHours:
			NSLocalizedString("Every 4 hours", comment: "Notifications settings: beside a kind that notifies at most every 4 hours")
		case .sixHours:
			NSLocalizedString("Every 6 hours", comment: "Notifications settings: beside a kind that notifies at most every 6 hours")
		case .oncePerDay:
			NSLocalizedString("Once a day", comment: "Notifications settings: beside a kind that notifies at most once a day")
		}
	}

	// MARK: - Settings: one kind

	static var notifyMe: String {
		NSLocalizedString("Notify Me", comment: "Notifications settings: the switch that turns a kind of notification on")
	}

	static var atMostHeader: String {
		NSLocalizedString("At most", comment: "Notifications settings: header of the choices of how often a kind notifies, such as Every Hour")
	}

	/// A choice under At most: "Every 2 Hours".
	static func cooldownChoice(_ cooldown: StoryNotificationCooldown) -> String {
		switch cooldown {
		case .thirtyMinutes:
			NSLocalizedString("Every 30 Minutes", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .oneHour:
			NSLocalizedString("Every Hour", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .twoHours:
			NSLocalizedString("Every 2 Hours", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .threeHours:
			NSLocalizedString("Every 3 Hours", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .fourHours:
			NSLocalizedString("Every 4 Hours", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .sixHours:
			NSLocalizedString("Every 6 Hours", comment: "Notifications settings: choice of how often a kind notifies at most")
		case .oncePerDay:
			NSLocalizedString("Once a Day", comment: "Notifications settings: choice of how often a kind notifies at most")
		}
	}

	/// Under the choices of a kind. The digest has none.
	static func cooldownFooter(_ kind: StoryNotificationKind) -> String {
		switch kind {
		case .savedStoryUpdate:
			NSLocalizedString("For each saved story. When several sources add articles close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often saved stories notify")
		case .followedTopics:
			NSLocalizedString("For each topic separately. The first story in a topic notifies at once; more in that topic within this time arrive together.", comment: "Notifications settings: explains how often stories in followed topics notify")
		case .bigStory:
			NSLocalizedString("For all big stories together. When several arrive close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often big stories notify")
		case .coverageGap:
			NSLocalizedString("For all strong coverage gaps together. When several appear close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often strong coverage gaps notify")
		case .digest:
			""
		}
	}

	// MARK: - Settings: Stories in Followed Topics

	/// Beside Stories in Followed Topics: how many topics notify. "3 topics", "1 topic".
	static func notifyingTopicCount(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 topic", comment: "Notifications settings: beside Stories in Followed Topics when one followed topic notifies")
		}
		let format = NSLocalizedString("%lld topics", comment: "Notifications settings: beside Stories in Followed Topics, the number of followed topics that notify, such as “3 topics”")
		return String.localizedStringWithFormat(format, count)
	}

	/// Beside Stories in Followed Topics when no followed topic notifies.
	static var noTopicsNotify: String {
		NSLocalizedString("None", comment: "Notifications settings: beside Stories in Followed Topics when no followed topic notifies")
	}

	/// The row that chooses how often a topic notifies at most.
	static var atMost: String {
		NSLocalizedString("At Most", comment: "Notifications settings, Stories in Followed Topics: label of the choice of how often a topic notifies, such as Every 2 Hours")
	}

	static var followedTopicsHeader: String {
		NSLocalizedString("Followed topics", comment: "Notifications settings, Stories in Followed Topics: header of the followed topics with each one’s notification setting")
	}

	static var followedTopicsFooter: String {
		NSLocalizedString("None: the topic is only in the Followed Topics filter. Big Stories: stories covered by at least half of your sources. All Stories: every story three of your sources are covering.", comment: "Notifications settings, Stories in Followed Topics: explains the three notification settings of a followed topic")
	}

	static var noFollowedTopics: String {
		NSLocalizedString("You follow no topics.", comment: "Notifications settings, Stories in Followed Topics: shown when the reader follows no topics")
	}

	// MARK: - Settings: Morning Digest

	static var morningDigest: String {
		NSLocalizedString("Morning Digest", comment: "Notifications settings: the switch that turns the daily digest on")
	}

	static var digestTime: String {
		NSLocalizedString("Time", comment: "Notifications settings: label of the time of day the Morning Digest arrives")
	}

	static var digestFooter: String {
		NSLocalizedString("One notification with the top stories since yesterday, at a time you choose.", comment: "Notifications settings: explains the Morning Digest")
	}

	// MARK: - Settings: Feeds That Always Notify

	static var feedsThatAlwaysNotify: String {
		NSLocalizedString("Feeds That Always Notify", comment: "Notifications settings: row and screen with the feeds whose every new article notifies")
	}

	static var feedsThatAlwaysNotifyFooter: String {
		NSLocalizedString("Every new article from these feeds notifies you, with no waiting time.", comment: "Notifications settings: explains Feeds That Always Notify")
	}
}
