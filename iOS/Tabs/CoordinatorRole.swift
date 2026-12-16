//
//  CoordinatorRole.swift
//  Wireloom
//
//  What a SceneCoordinator is for: there is one per article tab
//  (Technotes/iOSNavigation.md).
//

import Foundation

@MainActor enum CoordinatorRole {

	/// The Feeds tab: the feeds list, a feed’s timeline and the article.
	case feeds

	/// The Stories or Coverage Gaps tab: the list of this one smart feed, then the article.
	case pinned(SmartFeed)

	/// The Search tab: the search results, then the article.
	case search

	var isFeeds: Bool {
		if case .feeds = self {
			return true
		}
		return false
	}

	var isSearch: Bool {
		if case .search = self {
			return true
		}
		return false
	}

	var pinnedSmartFeed: SmartFeed? {
		if case .pinned(let smartFeed) = self {
			return smartFeed
		}
		return nil
	}

	/// For the Navigation diagnostics.
	var logName: String {
		switch self {
		case .feeds:
			return "Feeds"
		case .pinned(let smartFeed):
			return smartFeed.nameForDisplay
		case .search:
			return "Search"
		}
	}

	/// Only the Feeds role writes what launch restores: the selection, the column widths and display mode,
	/// the expanded folders, the article’s scroll position and Reader View state, and the hide-read state.
	var writesSavedState: Bool {
		isFeeds
	}
}
