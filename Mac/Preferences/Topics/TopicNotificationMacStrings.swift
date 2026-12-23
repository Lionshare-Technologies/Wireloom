//
//  TopicNotificationMacStrings.swift
//  Wireloom
//
//  Every string of a topic's notification setting on the Mac
//  (Technotes/Wireloom12Design.md, section 7): the three settings, their
//  symbols and footers, and the Topics… sheet of the Notifications pane.
//

import Foundation
import StoryKit

enum TopicNotificationMacStrings {

	// MARK: The setting

	static let notifications = NSLocalizedString("Notifications", comment: "Topics: accessibility label of the pop-up with a topic’s notification setting")
	static let notificationsLabel = NSLocalizedString("Notifications:", comment: "Topics settings: label of the pop-up with a topic’s notification setting")

	static func notificationsAccessibilityLabel(_ name: String) -> String {
		let format = NSLocalizedString("Notifications for %@", comment: "Topics: tooltip and accessibility label of a topic’s notification setting; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	static func name(for level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			return NSLocalizedString("None", comment: "Topics: a topic’s notification setting: it does not notify")
		case .bigStories:
			return NSLocalizedString("Big Stories", comment: "Topics: a topic’s notification setting: its big stories notify")
		case .allStories:
			return NSLocalizedString("All Stories", comment: "Topics: a topic’s notification setting: all its stories notify")
		}
	}

	static func symbolName(for level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			return "bell.slash"
		case .bigStories:
			return "bell"
		case .allStories:
			return "bell.and.waves.left.and.right"
		}
	}

	static func footer(for level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			return NSLocalizedString("This topic is only in the Followed Topics filter.", comment: "Topics: explains the notification setting None")
		case .bigStories:
			return NSLocalizedString("Notifies you when a story in this topic is covered by at least half of your sources.", comment: "Topics: explains the notification setting Big Stories")
		case .allStories:
			return NSLocalizedString("Notifies you about every story in this topic that three of your sources are covering.", comment: "Topics: explains the notification setting All Stories")
		}
	}

	// MARK: Notifications pane

	static let topicsEllipsis = NSLocalizedString("Topics…", comment: "Notifications settings: button that opens the list of followed topics and their notification settings")
	static let chooseTopicsAccessibilityLabel = NSLocalizedString("Choose Which Followed Topics Notify", comment: "Notifications settings: accessibility label of the Topics… button")
	static let sheetTitle = NSLocalizedString("Stories in Followed Topics", comment: "Notifications settings: title of the sheet with the followed topics and their notification settings")
	static let sheetExplanation = NSLocalizedString("For each topic separately. The first story in a topic notifies at once; more in that topic within this time arrive together.", comment: "Notifications settings: explains the waiting time of Stories in Followed Topics")
	static let noFollowedTopics = NSLocalizedString("You follow no topics.", comment: "Notifications settings: shown in place of the followed topics when there are none")

	/// The three lines under the list of followed topics.
	static let levelExplanations = [
		NSLocalizedString("None: the topic is only in the Followed Topics filter.", comment: "Notifications settings: explains the notification setting None"),
		NSLocalizedString("Big Stories: stories covered by at least half of your sources.", comment: "Notifications settings: explains the notification setting Big Stories"),
		NSLocalizedString("All Stories: every story three of your sources are covering.", comment: "Notifications settings: explains the notification setting All Stories")
	]

	/// How many followed topics notify: "None", "1 topic", "3 topics".
	static func notifyingTopicCount(_ count: Int) -> String {
		switch count {
		case 0:
			return NSLocalizedString("None", comment: "Notifications settings: no followed topic notifies")
		case 1:
			return NSLocalizedString("1 topic", comment: "Notifications settings: one followed topic notifies")
		default:
			let format = NSLocalizedString("%lld topics", comment: "Notifications settings: how many followed topics notify; %lld is the number, 2 or more")
			return String.localizedStringWithFormat(format, count)
		}
	}
}
