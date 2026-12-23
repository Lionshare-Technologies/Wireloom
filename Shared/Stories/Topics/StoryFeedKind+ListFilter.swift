//
//  StoryFeedKind+ListFilter.swift
//  Wireloom
//
//  Lets a timeline tell which story list it shows, and whether a topic
//  change can change that list.
//

import Foundation
import StoryKit

extension SmartFeedsController {

	/// `.stories` for the Stories smart feed, `.coverageGaps` for Coverage Gaps, else nil.
	func storyFeedKind(of object: Any?) -> StoryFeedKind? {
		if isStoriesFeed(object) {
			return .stories
		}
		if isCoverageGapsFeed(object) {
			return .coverageGaps
		}
		return nil
	}
}

extension StoryFeedKind {

	/// True when the list depends on topics: Followed Topics is on.
	var isListFilteredByTopics: Bool {
		listFilter.contains(.followedTopics)
	}

	/// True when the list depends on the saved stories: Saved is on.
	var isListFilteredBySaved: Bool {
		listFilter.contains(.saved)
	}
}
