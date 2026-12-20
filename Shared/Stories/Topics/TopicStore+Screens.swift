//
//  TopicStore+Screens.swift
//  Wireloom
//
//  What the Topics screens ask of the store beyond its own API.
//

import Foundation
import StoryKit

extension TopicStore {

	/// The current multi-source stories with the topic, newest first, at most
	/// `limit` of them. From the last run of the assignments, as `matchCount(for:)` is.
	func currentStories(for topic: StoryKit.Topic, limit: Int) -> [Story] {
		let topicIDsByStoryID = storyTopicIDsByStoryID
		let stories = StoryCoordinator.shared.multiSourceStories.filter { story in
			topicIDsByStoryID[story.id]?.contains(topic.id) ?? false
		}
		let newestFirst = stories.sorted { lhs, rhs in
			if lhs.endDate != rhs.endDate {
				return lhs.endDate > rhs.endDate
			}
			return lhs.id < rhs.id
		}
		return Array(newestFirst.prefix(max(0, limit)))
	}
}

extension Story {

	/// The story's headline in a list: its lead article's title, or the start
	/// of that article's text when it has no title.
	var listHeadline: String {
		let member = leadMember
		if !member.title.isEmpty {
			return member.title
		}
		let maximumLength = 140
		if member.leadText.count <= maximumLength {
			return member.leadText
		}
		return String(member.leadText.prefix(maximumLength)) + "…"
	}
}
