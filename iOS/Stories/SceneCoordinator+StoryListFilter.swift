//
//  SceneCoordinator+StoryListFilter.swift
//  Wireloom
//
//  The Stories and Coverage Gaps list filter as one value: Today, Followed
//  Topics and Saved are StorySettings, Hide Opened (`.unread`) is the list's
//  hide-read state.
//  The filter's controls use only these, and need not know which is which.
//  Technotes/Topics.md describes the filter.
//

import Foundation
import StoryKit

extension SceneCoordinator {

	/// False in Stories and Coverage Gaps, where only opening a story marks it
	/// read: Mark All as Read and its keyboard commands do nothing there.
	var canMarkAllAsReadInTimeline: Bool {
		!SmartFeedsController.shared.isStoryFeed(timelineFeed)
	}

	/// True for the Stories and Coverage Gaps tabs, false elsewhere.
	var supportsStoryListFilter: Bool {
		pinnedStoryFeedKind != nil
	}

	/// The options that are on for this tab's list. Empty where the filter is not supported.
	var storyListFilter: StoryListFilter {
		guard let kind = pinnedStoryFeedKind else {
			return []
		}
		var filter = kind.listFilter
		if isShowingPinnedStoryList && isReadArticlesFiltered {
			filter.insert(.unread)
		}
		return filter
	}

	/// Turns options on or off. Hide Opened toggles the hide-read state; Today,
	/// Followed Topics and Saved change the setting, whose notification
	/// refetches every story list showing it.
	func setStoryListFilter(_ option: StoryListFilter, isOn: Bool) {
		guard let kind = pinnedStoryFeedKind else {
			return
		}
		if option.contains(.unread), isShowingPinnedStoryList, isReadArticlesFiltered != isOn {
			toggleReadArticlesFilter()
		}

		let storedOptions = option.intersection(StorySettings.storedListFilterOptions)
		guard !storedOptions.isEmpty else {
			return
		}
		var filter = kind.listFilter
		if isOn {
			filter.formUnion(storedOptions)
		} else {
			filter.subtract(storedOptions)
		}
		switch kind {
		case .stories:
			StorySettings.storiesListFilter = filter
		case .coverageGaps:
			StorySettings.coverageGapsListFilter = filter
		}
	}

	// MARK: - Notifications

	/// Today, Followed Topics or Saved was turned on or off, or the day changed.
	@objc func handleStoriesListFilterDidChange(_ notification: Notification) {
		guard SmartFeedsController.shared.storyFeedKind(of: timelineFeed) != nil else {
			return
		}
		refreshTimeline(resetScroll: false)
	}

	/// The followed topics, the topics' definitions or the stories' topics
	/// changed: a list filtered by Followed Topics may list other stories.
	@objc func handleTopicsDidChange(_ notification: Notification) {
		guard let kind = SmartFeedsController.shared.storyFeedKind(of: timelineFeed), kind.isListFilteredByTopics else {
			return
		}
		// The same refetch as when stories change.
		handleStoriesDidChange(notification)
	}

	/// A story was saved or unsaved: a list filtered by Saved may list other stories.
	@objc func handleSavedStoriesDidChange(_ notification: Notification) {
		guard let kind = SmartFeedsController.shared.storyFeedKind(of: timelineFeed), kind.isListFilteredBySaved else {
			return
		}
		handleStoriesDidChange(notification)
	}
}

private extension SceneCoordinator {

	/// The story list this tab is pinned to, if any.
	var pinnedStoryFeedKind: StoryFeedKind? {
		SmartFeedsController.shared.storyFeedKind(of: role.pinnedSmartFeed)
	}

	/// True while the tab's timeline is its pinned list, not a search within it.
	var isShowingPinnedStoryList: Bool {
		guard let pinnedSmartFeed = role.pinnedSmartFeed, let timelineFeed else {
			return false
		}
		return timelineFeed.sidebarItemID == pinnedSmartFeed.sidebarItemID
	}
}
