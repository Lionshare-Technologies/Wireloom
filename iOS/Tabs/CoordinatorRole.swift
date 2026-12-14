//
//  CoordinatorRole.swift
//  Wireloom
//
//  What a SceneCoordinator is for. The classic layout has one coordinator,
//  in the Feeds role. The tab layout has one per article tab
//  (Technotes/iOSTabBarWiring.md).
//

import Foundation

@MainActor enum CoordinatorRole {

	/// The storyboard’s three columns: the whole window in the classic layout, the Feeds tab in the tab layout.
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
