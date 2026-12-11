//
//  SummaryFreshness.swift
//  StorySummarizer
//
//  Whether a stored summary is out of date (decision 6). A summary going
//  out of date never starts a new one; the app shows a notice with Update.
//

import Foundation
import StoryKit

/// How a story has changed since its summary was written.
public enum StorySummaryStaleness: Sendable, Hashable {
	/// The summary still covers the story.
	case current
	/// This many sources joined the story after the summary was written.
	case sourcesJoined(count: Int)
	/// Most of the summarized articles have left the story.
	case storyChanged

	public var isOutOfDate: Bool {
		self != .current
	}
}

public enum SummaryFreshness {

	/// How the story has changed since the summary was made. A source that
	/// joined counts; more articles from sources the summary already covered
	/// do not, and neither does a change of model. When fewer than half of the
	/// articles the story had then are still in it, the story has changed.
	///
	/// `summarizedArticleKeys` is every member the story had when the
	/// summary was made, including any beyond the request's source limit.
	public static func storyStaleness(_ story: Story, since summarizedArticleKeys: Set<ArticleKey>) -> StorySummaryStaleness {
		let remainingMembers = story.members.filter { summarizedArticleKeys.contains($0.id) }
		let coveredSourceIDs = Set(remainingMembers.map(\.feedID))
		let joinedCount = story.feedIDs.subtracting(coveredSourceIDs).count
		if joinedCount > 0 {
			return .sourcesJoined(count: joinedCount)
		}
		if remainingMembers.count * 2 < summarizedArticleKeys.count {
			return .storyChanged
		}
		return .current
	}

	/// True when a source has joined the story since the summary was made,
	/// or when fewer than half of the articles the story had then are still in it.
	public static func storyHasChangedMaterially(_ story: Story, since summarizedArticleKeys: Set<ArticleKey>) -> Bool {
		storyStaleness(story, since: summarizedArticleKeys).isOutOfDate
	}

	/// True when the article was updated after its summary was written: its
	/// modified date is later than the summary's.
	public static func articleWasUpdated(articleDateModified: Date?, since summaryDate: Date) -> Bool {
		guard let articleDateModified else {
			return false
		}
		return articleDateModified > summaryDate
	}
}
