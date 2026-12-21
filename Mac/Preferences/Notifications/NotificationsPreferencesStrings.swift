//
//  NotificationsPreferencesStrings.swift
//  Wireloom
//
//  Every string of the Notifications pane in Settings on the Mac
//  (Technotes/Wireloom12Design.md, sections 2, 4 and 6).
//

import Foundation

enum NotificationsPreferencesStrings {

	static let title = NSLocalizedString("Notifications", comment: "Settings: name of the Notifications pane")

	// MARK: Permission

	static let notificationsOff = NSLocalizedString("Notifications are turned off for Wireloom.", comment: "Notifications settings: shown when the system does not allow Wireloom to send notifications")
	static let openSystemSettings = NSLocalizedString("Open System Settings…", comment: "Notifications settings: button that opens the system's notification settings")
	static let cancel = NSLocalizedString("Cancel", comment: "Cancel")

	// MARK: Kinds

	static let kindsHeader = NSLocalizedString("Notify me about", comment: "Notifications settings: header of the list of kinds of notification")
	static let kindsFooter = NSLocalizedString("The first notifies at once. Anything more within that time arrives together as one notification.", comment: "Notifications settings: explains the waiting time chosen for each kind of notification")

	static func name(for kind: StoryNotificationKind) -> String {
		switch kind {
		case .savedStoryUpdate:
			return NSLocalizedString("Updates to Saved Stories", comment: "Notifications settings: a kind of notification")
		case .followedTopics:
			return NSLocalizedString("Stories in Followed Topics", comment: "Notifications settings: a kind of notification")
		case .bigStory:
			return NSLocalizedString("Big Stories", comment: "Notifications settings: a kind of notification")
		case .coverageGap:
			return NSLocalizedString("Strong Coverage Gaps", comment: "Notifications settings: a kind of notification")
		case .digest:
			return digest
		}
	}

	static func name(for cooldown: StoryNotificationCooldown) -> String {
		switch cooldown {
		case .thirtyMinutes:
			return NSLocalizedString("Every 30 minutes", comment: "Notifications settings: how often a kind of notification may arrive")
		case .oneHour:
			return NSLocalizedString("Every hour", comment: "Notifications settings: how often a kind of notification may arrive")
		case .twoHours:
			return NSLocalizedString("Every 2 hours", comment: "Notifications settings: how often a kind of notification may arrive")
		case .threeHours:
			return NSLocalizedString("Every 3 hours", comment: "Notifications settings: how often a kind of notification may arrive")
		case .fourHours:
			return NSLocalizedString("Every 4 hours", comment: "Notifications settings: how often a kind of notification may arrive")
		case .sixHours:
			return NSLocalizedString("Every 6 hours", comment: "Notifications settings: how often a kind of notification may arrive")
		case .oncePerDay:
			return NSLocalizedString("Once a day", comment: "Notifications settings: how often a kind of notification may arrive")
		}
	}

	// MARK: Morning Digest

	static let digestHeader = NSLocalizedString("Morning digest", comment: "Notifications settings: header of the Morning Digest setting")
	static let digest = NSLocalizedString("Morning Digest", comment: "Notifications settings: checkbox that turns on the Morning Digest notification")
	static let digestTime = NSLocalizedString("Morning Digest time", comment: "Notifications settings: accessibility label of the field with the time of the Morning Digest")
	static let digestFooter = NSLocalizedString("One notification with the top stories since yesterday, at a time you choose.", comment: "Notifications settings: explains the Morning Digest")

	// MARK: Feeds That Always Notify

	static let feeds = NSLocalizedString("Feeds That Always Notify", comment: "Notifications settings: the feeds whose every new article notifies; also the title of the sheet that lists them")
	static let chooseFeeds = NSLocalizedString("Choose…", comment: "Notifications settings: button that opens the list of feeds that always notify")
	static let chooseFeedsAccessibilityLabel = NSLocalizedString("Choose Feeds That Always Notify", comment: "Notifications settings: accessibility label of the Choose… button")
	static let feedsFooter = NSLocalizedString("Every new article from these feeds notifies you, with no waiting time.", comment: "Notifications settings: explains Feeds That Always Notify")
	static let done = NSLocalizedString("Done", comment: "Done")
}
