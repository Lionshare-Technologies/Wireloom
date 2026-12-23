//
//  StoryTopicAssignments.swift
//  StoryKit
//

import Foundation

/// The topics of every article in a set of stories, and of each story: the
/// union of its articles' topics. Articles are matched on their title and
/// lead text, as the story members carry them.
///
/// Recomputing with the same matcher reuses the topics of articles already
/// matched, so only new articles cost anything. A matcher with another
/// fingerprint starts over.
public struct StoryTopicAssignments: Sendable {

	/// The fingerprint of the matcher these were computed with.
	public let fingerprint: String
	/// Topic IDs by article. Every article of every story is here, with an
	/// empty set when it has no topic.
	public let topicIDsByArticle: [ArticleKey: Set<String>]
	/// Topic IDs by story ID. Stories without topics are left out.
	public let topicIDsByStoryID: [String: Set<String>]

	public static let empty = StoryTopicAssignments(fingerprint: "", topicIDsByArticle: [:], topicIDsByStoryID: [:])

	public init(fingerprint: String, topicIDsByArticle: [ArticleKey: Set<String>], topicIDsByStoryID: [String: Set<String>]) {
		self.fingerprint = fingerprint
		self.topicIDsByArticle = topicIDsByArticle
		self.topicIDsByStoryID = topicIDsByStoryID
	}

	/// Assignments for `stories`. Articles in `previous` are not matched again
	/// when its fingerprint is the matcher's. Returns nil when the calling
	/// task is cancelled part way.
	public static func compute(stories: [Story], matcher: TopicMatcher, reusing previous: StoryTopicAssignments?) -> StoryTopicAssignments? {
		let reusable = previous?.fingerprint == matcher.fingerprint ? previous?.topicIDsByArticle : nil
		var topicIDsByArticle = [ArticleKey: Set<String>]()
		var topicIDsByStoryID = [String: Set<String>]()

		for (index, story) in stories.enumerated() {
			if index.isMultiple(of: 256) && Task.isCancelled {
				return nil
			}
			var storyTopicIDs = Set<String>()
			for member in story.members {
				let memberTopicIDs: Set<String>
				if let reused = reusable?[member.id] {
					memberTopicIDs = reused
				} else {
					memberTopicIDs = topicIDs(of: member, matcher: matcher)
				}
				topicIDsByArticle[member.id] = memberTopicIDs
				storyTopicIDs.formUnion(memberTopicIDs)
			}
			if !storyTopicIDs.isEmpty {
				topicIDsByStoryID[story.id] = storyTopicIDs
			}
		}
		return StoryTopicAssignments(fingerprint: matcher.fingerprint, topicIDsByArticle: topicIDsByArticle, topicIDsByStoryID: topicIDsByStoryID)
	}

	/// The topics of one story member: its title and lead text.
	public static func topicIDs(of member: StoryMember, matcher: TopicMatcher) -> Set<String> {
		matcher.topicIDs(title: member.title, text: member.leadText)
	}

	/// How many of `stories` have each topic, by topic ID.
	public func storyCountsByTopicID(among stories: [Story]) -> [String: Int] {
		var counts = [String: Int]()
		for story in stories {
			guard let topicIDs = topicIDsByStoryID[story.id] else {
				continue
			}
			for topicID in topicIDs {
				counts[topicID, default: 0] += 1
			}
		}
		return counts
	}

	/// How many of `stories` have at least one article that `matcher` matches
	/// to any topic. For previewing a draft topic. Returns nil when the
	/// calling task is cancelled part way.
	public static func matchingStoryCount(among stories: [Story], matcher: TopicMatcher) -> Int? {
		var count = 0
		for (index, story) in stories.enumerated() {
			if index.isMultiple(of: 128) && Task.isCancelled {
				return nil
			}
			if story.members.contains(where: { !topicIDs(of: $0, matcher: matcher).isEmpty }) {
				count += 1
			}
		}
		return count
	}
}
