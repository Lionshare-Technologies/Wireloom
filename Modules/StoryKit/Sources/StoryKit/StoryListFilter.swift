//
//  StoryListFilter.swift
//  StoryKit
//

import Foundation

/// The options of the Stories list filter. Any combination may be on; a
/// story is listed only when it passes every option that is on.
public struct StoryListFilter: OptionSet, Sendable, Hashable, Codable {

	public let rawValue: Int

	public init(rawValue: Int) {
		self.rawValue = rawValue
	}

	/// Stories whose newest article is dated today, in the local calendar.
	public static let today = StoryListFilter(rawValue: 1 << 0)
	/// Hide Opened: stories whose lead article is unread. The name and raw
	/// value are those of the former Unread option, so stored state carries
	/// over. The app applies this with its hide-read state, not with
	/// `filteredStories`.
	public static let unread = StoryListFilter(rawValue: 1 << 1)
	/// Stories with at least one topic the reader follows.
	public static let followedTopics = StoryListFilter(rawValue: 1 << 2)
	/// Stories the reader saved, however old.
	public static let saved = StoryListFilter(rawValue: 1 << 3)

	public static let all: StoryListFilter = [.today, .unread, .followedTopics, .saved]

	/// The stories that pass `today` and `followedTopics` when they are on, in
	/// their original order. `unread` and `saved` are ignored here.
	///
	/// With `followedTopics` on and nothing followed, no story passes.
	public func filteredStories(_ stories: [Story], topicIDsByStoryID: [String: Set<String>], followedTopicIDs: Set<String>, now: Date, calendar: Calendar) -> [Story] {
		subtracting(.saved).filteredStories(stories, topicIDsByStoryID: topicIDsByStoryID, followedTopicIDs: followedTopicIDs, savedStoryIDs: [], now: now, calendar: calendar)
	}

	/// The stories that pass `today`, `followedTopics` and `saved` when they
	/// are on, in their original order. `unread` is ignored here.
	///
	/// With `followedTopics` on and nothing followed, or `saved` on and
	/// nothing saved, no story passes.
	public func filteredStories(_ stories: [Story], topicIDsByStoryID: [String: Set<String>], followedTopicIDs: Set<String>, savedStoryIDs: Set<String>, now: Date, calendar: Calendar) -> [Story] {
		let filtersToday = contains(.today)
		let filtersTopics = contains(.followedTopics)
		let filtersSaved = contains(.saved)
		guard filtersToday || filtersTopics || filtersSaved else {
			return stories
		}
		if filtersTopics && followedTopicIDs.isEmpty {
			return []
		}
		if filtersSaved && savedStoryIDs.isEmpty {
			return []
		}
		let startOfToday = calendar.startOfDay(for: now)
		return stories.filter { story in
			if filtersToday && story.endDate < startOfToday {
				return false
			}
			if filtersSaved && !savedStoryIDs.contains(story.id) {
				return false
			}
			if filtersTopics {
				guard let topicIDs = topicIDsByStoryID[story.id], !topicIDs.isDisjoint(with: followedTopicIDs) else {
					return false
				}
			}
			return true
		}
	}
}
