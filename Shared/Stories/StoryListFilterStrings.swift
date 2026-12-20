//
//  StoryListFilterStrings.swift
//  Wireloom
//
//  Every word of the Stories and Coverage Gaps list filter
//  (Technotes/Wireloom11Design.md 3 and 4): the Filter menu, the
//  “Filtered by” line, the screens for a filtered list with nothing in it,
//  and the Your Feeds by Lean card at the top of the Coverage Gaps list.
//  Typographic apostrophes as in the rest of the app.
//

import Foundation
import StoryKit

enum StoryListFilterStrings {

	// MARK: - Symbols

	static let filterSymbolName = "line.3.horizontal.decrease"
	static let todaySymbolName = "calendar"
	static let unreadSymbolName = "circle.inset.filled"
	static let followedTopicsSymbolName = "number"
	static let chooseTopicsSymbolName = "chevron.right"

	// MARK: - Menu

	/// The Filter button, for VoiceOver and the large content viewer.
	static var filterTitle: String {
		NSLocalizedString("Filter", comment: "Stories and Coverage Gaps lists: the Filter button, which opens the filter menu")
	}

	static var todayTitle: String {
		NSLocalizedString("Today", comment: "Stories and Coverage Gaps list filter: only stories with an article from today")
	}

	static var unreadTitle: String {
		NSLocalizedString("Unread", comment: "Stories and Coverage Gaps list filter: only unread stories")
	}

	static var followedTopicsTitle: String {
		NSLocalizedString("Followed Topics", comment: "Stories and Coverage Gaps list filter: only stories in a topic the reader follows")
	}

	static var chooseTopicsTitle: String {
		NSLocalizedString("Choose Topics", comment: "Stories and Coverage Gaps list filter: opens the Topics screen")
	}

	/// The names of the options that are on, in the menu’s order.
	static func optionNames(_ filter: StoryListFilter) -> [String] {
		var names = [String]()
		if filter.contains(.today) {
			names.append(todayTitle)
		}
		if filter.contains(.unread) {
			names.append(unreadTitle)
		}
		if filter.contains(.followedTopics) {
			names.append(followedTopicsTitle)
		}
		return names
	}

	/// "Today and Followed Topics"; "Today, Unread and Followed Topics".
	static func optionList(_ filter: StoryListFilter) -> String {
		CoverageGapStrings.listJoined(optionNames(filter))
	}

	// MARK: - Filtered-by line

	/// "Filtered by Today and Followed Topics".
	static func filteredBy(_ filter: StoryListFilter) -> String {
		let format = NSLocalizedString("Filtered by %@", comment: "Stories and Coverage Gaps lists: the line above a filtered list, such as “Filtered by Today and Followed Topics”")
		return String.localizedStringWithFormat(format, optionList(filter))
	}

	static var clearTitle: String {
		NSLocalizedString("Clear", comment: "Stories and Coverage Gaps lists: button on the Filtered by line that turns every filter option off")
	}

	// MARK: - Empty states

	static var noFollowedTopicsTitle: String {
		NSLocalizedString("No Followed Topics", comment: "Stories and Coverage Gaps lists, filtered by Followed Topics while no topic is followed: title")
	}

	static var noFollowedTopicsMessage: String {
		NSLocalizedString("Follow a topic to see only its stories here.", comment: "Stories and Coverage Gaps lists, filtered by Followed Topics while no topic is followed: message")
	}

	static var clearFiltersTitle: String {
		NSLocalizedString("Clear Filters", comment: "Stories and Coverage Gaps lists, filtered and empty: button that turns every filter option off")
	}

	static var noStoriesMatchTitle: String {
		NSLocalizedString("No Stories Match", comment: "Stories list, filtered and empty: title")
	}

	static var noCoverageGapsMatchTitle: String {
		NSLocalizedString("No Coverage Gaps Match", comment: "Coverage Gaps list, filtered and empty: title")
	}

	/// The sentence under “No Stories Match”, which names the options that are on.
	static func noMatchesMessage(_ filter: StoryListFilter) -> String {
		let isToday = filter.contains(.today)
		let isUnread = filter.contains(.unread)
		let isTopics = filter.contains(.followedTopics)
		switch (isToday, isUnread, isTopics) {
		case (true, true, true):
			return NSLocalizedString("Nothing unread from today is in a topic you follow.", comment: "Filtered and empty list: Today, Unread and Followed Topics are on")
		case (true, false, true):
			return NSLocalizedString("Nothing from today is in a topic you follow.", comment: "Filtered and empty list: Today and Followed Topics are on")
		case (false, true, true):
			return NSLocalizedString("Nothing unread is in a topic you follow.", comment: "Filtered and empty list: Unread and Followed Topics are on")
		case (true, true, false):
			return NSLocalizedString("Nothing from today is unread.", comment: "Filtered and empty list: Today and Unread are on")
		case (true, false, false):
			return NSLocalizedString("Nothing here is from today.", comment: "Filtered and empty list: Today is on")
		case (false, true, false):
			return NSLocalizedString("Nothing here is unread.", comment: "Filtered and empty list: Unread is on")
		default:
			return NSLocalizedString("Nothing here is in a topic you follow.", comment: "Filtered and empty list: Followed Topics is on")
		}
	}

	// MARK: - Your Feeds by Lean card

	/// "15 of 17 feeds labelled".
	static func feedsLabelled(labelled: Int, total: Int) -> String {
		let format = total == 1
			? NSLocalizedString("%1$lld of %2$lld feed labelled", comment: "Your Feeds by Lean card: the reader follows one feed, such as “0 of 1 feed labelled”")
			: NSLocalizedString("%1$lld of %2$lld feeds labelled", comment: "Your Feeds by Lean card: how many of the reader’s feeds have a lean label, such as “15 of 17 feeds labelled”")
		return String.localizedStringWithFormat(format, labelled, total)
	}

	/// One count for VoiceOver: "Lean Left: 4".
	static func leanCount(name: String, count: Int) -> String {
		let format = NSLocalizedString("%1$@: %2$lld", comment: "VoiceOver, Your Feeds by Lean card: the number of feeds with one lean, such as “Lean Left: 4”")
		return String.localizedStringWithFormat(format, name, count)
	}

	/// The feeds with no label, for VoiceOver: "No label: 2".
	static func unlabelledCount(_ count: Int) -> String {
		let format = NSLocalizedString("No label: %lld", comment: "VoiceOver, Your Feeds by Lean card: the number of feeds with no lean label")
		return String.localizedStringWithFormat(format, count)
	}
}
