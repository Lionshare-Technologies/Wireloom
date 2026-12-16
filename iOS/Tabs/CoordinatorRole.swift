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

	/// The Stories or Coverage Gaps tab: the list of this one smart feed, and the article, in two columns.
	case pinned(SmartFeed)

	/// The Search tab: the search results and the article, in two columns.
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

	/// Only the Feeds role writes what launch restores: the selection, the column widths and display mode,
	/// the expanded folders, the article’s scroll position and Reader View state, and the hide-read state.
	var writesSavedState: Bool {
		isFeeds
	}
}
