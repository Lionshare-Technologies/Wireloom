//
//  StoryNotificationUIStrings.swift
//  Wireloom
//
//  Every word the Notifications list and the Notifications settings show
//  (Technotes/Wireloom12Design.md, sections 2 and 4). What a notification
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

	static var accessibilityUnseen: String {
		NSLocalizedString("Unseen", comment: "Notifications list, VoiceOver: read for a notification the reader has not seen in the list before")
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
			NSLocalizedString("For all followed topics together. When several stories arrive close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often stories in followed topics notify")
		case .bigStory:
			NSLocalizedString("For all big stories together. When several arrive close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often big stories notify")
		case .coverageGap:
			NSLocalizedString("For all strong coverage gaps together. When several appear close together, you get one notification for the first, and one more when this time has passed, listing the rest.", comment: "Notifications settings: explains how often strong coverage gaps notify")
		case .digest:
			""
		}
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
