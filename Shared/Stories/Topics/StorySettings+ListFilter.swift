//
//  StorySettings+ListFilter.swift
//  Wireloom
//
//  The Stories and Coverage Gaps list filters: Today, Followed Topics and
//  Saved, one setting for each list. Hide Opened (`.unread`) is not stored
//  here: it is the list's existing hide-read state. Technotes/Topics.md
//  describes the filter.
//

import Foundation
import StoryKit

extension Notification.Name {
	/// Posted on the main actor when either list filter changes, and when the
	/// day changes while a filter has Today on.
	static let StoriesListFilterDidChange = Notification.Name("StoriesListFilterDidChange")
}

extension StorySettings {

	private static let storiesListFilterKey = "storiesListFilter"
	private static let coverageGapsListFilterKey = "coverageGapsListFilter"

	/// The options a list filter setting stores.
	static let storedListFilterOptions: StoryListFilter = [.today, .followedTopics, .saved]

	/// The Stories list's filter. Empty by default; never contains `unread`.
	static var storiesListFilter: StoryListFilter {
		get {
			listFilter(forKey: storiesListFilterKey)
		}
		set {
			setListFilter(newValue, forKey: storiesListFilterKey)
		}
	}

	/// The Coverage Gaps list's filter. Empty by default; never contains `unread`.
	static var coverageGapsListFilter: StoryListFilter {
		get {
			listFilter(forKey: coverageGapsListFilterKey)
		}
		set {
			setListFilter(newValue, forKey: coverageGapsListFilterKey)
		}
	}

	private static func listFilter(forKey key: String) -> StoryListFilter {
		StoryListFilter(rawValue: UserDefaults.standard.integer(forKey: key)).intersection(storedListFilterOptions)
	}

	private static func setListFilter(_ filter: StoryListFilter, forKey key: String) {
		let stored = filter.intersection(storedListFilterOptions)
		guard stored != listFilter(forKey: key) else {
			return
		}
		UserDefaults.standard.set(stored.rawValue, forKey: key)
		NotificationCenter.default.post(name: .StoriesListFilterDidChange, object: nil)
	}
}
