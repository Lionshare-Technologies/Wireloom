//
//  BadgeCount.swift
//  Wireloom
//
//  The Badge Count setting: which smart feed’s unread count is the number
//  on the app icon (iOS) and on the Dock icon (Mac).
//

import Foundation

extension Notification.Name {
	static let badgeCountSettingDidChange = Notification.Name("BadgeCountSettingDidChangeNotification")
}

/// The smart feed whose unread count is the number on the app’s icon.
/// The cases are in the order the setting lists them.
enum BadgeCount: String, CaseIterable {
	case stories
	case coverageGaps
	case today
	case allUnread

	/// The name of the choice. The same strings as the smart feeds’ own names.
	var title: String {
		switch self {
		case .stories:
			NSLocalizedString("Stories", comment: "Stories smart feed title")
		case .coverageGaps:
			NSLocalizedString("Coverage Gaps", comment: "Coverage Gaps smart feed title")
		case .today:
			NSLocalizedString("Today", comment: "Today pseudo-feed title")
		case .allUnread:
			NSLocalizedString("All Unread", comment: "All Unread pseudo-feed title")
		}
	}

	/// The count for the badge, given each list’s unread count.
	/// Only the chosen list counts: a zero is a zero, never another list’s count.
	func unreadCount(stories: Int, coverageGaps: Int, today: Int, allUnread: Int) -> Int {
		switch self {
		case .stories:
			stories
		case .coverageGaps:
			coverageGaps
		case .today:
			today
		case .allUnread:
			allUnread
		}
	}
}
