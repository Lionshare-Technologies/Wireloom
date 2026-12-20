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
	/// Stories with an unread article. The app applies this with its hide-read
	/// state, not with `filteredStories`.
	public static let unread = StoryListFilter(rawValue: 1 << 1)
	/// Stories with at least one topic the reader follows.
	public static let followedTopics = StoryListFilter(rawValue: 1 << 2)

	public static let all: StoryListFilter = [.today, .unread, .followedTopics]

	/// The stories that pass `today` and `followedTopics` when they are on, in
	/// their original order. `unread` is ignored here.
	///
	/// With `followedTopics` on and nothing followed, no story passes.
	public func filteredStories(_ stories: [Story], topicIDsByStoryID: [String: Set<String>], followedTopicIDs: Set<String>, now: Date, calendar: Calendar) -> [Story] {
		let filtersToday = contains(.today)
		let filtersTopics = contains(.followedTopics)
		guard filtersToday || filtersTopics else {
			return stories
		}
		if filtersTopics && followedTopicIDs.isEmpty {
			return []
		}
		let startOfToday = calendar.startOfDay(for: now)
		return stories.filter { story in
			if filtersToday && story.endDate < startOfToday {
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
