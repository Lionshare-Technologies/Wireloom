//
//  TimelineViewController+StoryListFilter.swift
//  Wireloom
//
//  The Stories and Coverage Gaps lists follow their list filter
//  (StorySettings, Technotes/Topics.md). The Mac has no controls for it yet;
//  an empty filter, the default, lists every story as before.
//

import AppKit

extension TimelineViewController {

	/// Refetches a story list whose filter changed; with Followed Topics on,
	/// whose stories' topics or the followed topics changed; with Saved on,
	/// whose saved stories changed.
	@objc func handleStoryListFilterInputsDidChange(_ notification: Notification) {
		let kinds = (representedObjects ?? []).compactMap { SmartFeedsController.shared.storyFeedKind(of: $0) }
		let isListAffected: Bool
		if notification.name == .StoriesListFilterDidChange {
			isListAffected = !kinds.isEmpty
		} else if notification.name == .SavedStoriesDidChange {
			isListAffected = kinds.contains { $0.isListFilteredBySaved }
		} else {
			isListAffected = kinds.contains { $0.isListFilteredByTopics }
		}
		guard isListAffected else {
			return
		}
		handleStoriesDidChange(notification)
	}
}
