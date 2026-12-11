//
//  TopStoriesWidgetData.swift
//  Wireloom
//
//  What the app hands the Top Stories widget: the leading stories with two
//  or more sources, with their wording and coverage bar segments worked
//  out, so the widget only has to draw them. WidgetDataEncoder writes them
//  with the rest of the widget data.
//
//  The leading stories are the ones with an article in the last day,
//  those covered by the most sources first. When there are not enough of
//  them, older stories follow, the most recently active first.
//

import Foundation
import Account
import StoryKit

@MainActor enum TopStoriesWidgetData {

	/// The Top Stories widget's kind. The widget target declares the same string.
	static let widgetKind = "io.lionsharetech.Wireloom.TopStoriesWidget"

	/// A story counts as current when its newest article is no older than this.
	static let recentInterval: TimeInterval = 24 * 60 * 60

	private static let maximumHeadlineLengthFromText = 140

	/// The number of stories with two or more sources.
	static var totalStoryCount: Int {
		StoryCoordinator.shared.multiSourceStories.count
	}

	/// Up to `limit` stories, leading stories first.
	static func stories(limit: Int, now: Date = Date()) -> [WidgetStory] {
		guard limit > 0 else {
			return []
		}

		var activeAccountsByID = [String: Account]()
		for account in AccountManager.shared.activeAccounts {
			activeAccountsByID[account.accountID] = account
		}

		var widgetStories = [WidgetStory]()
		for story in ranked(StoryCoordinator.shared.multiSourceStories, now: now) {
			// The same article the Stories smart feed lists: the most recent in an active account, in a feed still subscribed.
			guard let leadMember = story.members.last(where: { activeAccountsByID[$0.accountID] != nil }),
				  let account = activeAccountsByID[leadMember.accountID],
				  account.existingFeed(withURL: leadMember.feedID) != nil else {
				continue
			}
			widgetStories.append(widgetStory(for: story, leadMember: leadMember))
			if widgetStories.count >= limit {
				break
			}
		}
		return widgetStories
	}

	/// `stories` in the widget's order. `stories` must be ordered by latest activity, newest first.
	static func ranked(_ stories: [Story], now: Date) -> [Story] {
		let cutoffDate = now.addingTimeInterval(-recentInterval)

		var recentStories = [(story: Story, sourceCount: Int)]()
		var olderStories = [Story]()
		for story in stories {
			if story.endDate >= cutoffDate {
				recentStories.append((story: story, sourceCount: story.sourceCount))
			} else {
				olderStories.append(story)
			}
		}

		recentStories.sort { lhs, rhs in
			if lhs.sourceCount != rhs.sourceCount {
				return lhs.sourceCount > rhs.sourceCount
			}
			if lhs.story.endDate != rhs.story.endDate {
				return lhs.story.endDate > rhs.story.endDate
			}
			return lhs.story.id < rhs.story.id
		}
		return recentStories.map(\.story) + olderStories
	}
}

private extension TopStoriesWidgetData {

	static func widgetStory(for story: Story, leadMember: StoryMember) -> WidgetStory {
		let summary = StoryCoverageProvider.shared.summary(for: story)
		var segments = [WidgetCoverageSegment]()
		for segment in summary.segments {
			switch segment.kind {
			case .position(let position):
				segments.append(WidgetCoverageSegment(count: segment.count, lightHex: position.lightHex, darkHex: position.darkHex))
			case .unlabelled:
				segments.append(WidgetCoverageSegment(count: segment.count, lightHex: nil, darkHex: nil))
			}
		}
		return WidgetStory(id: story.id,
						   accountID: leadMember.accountID,
						   articleID: leadMember.articleID,
						   headline: headline(for: leadMember),
						   sourceCountText: summary.sourceCountText,
						   gapFlagText: summary.gapFlagText,
						   coverageDescription: summary.accessibilityDescription,
						   segments: segments)
	}

	/// The article's title, or the start of its text when it has no title.
	static func headline(for member: StoryMember) -> String {
		if !member.title.isEmpty {
			return member.title
		}
		if member.leadText.count <= maximumHeadlineLengthFromText {
			return member.leadText
		}
		return String(member.leadText.prefix(maximumHeadlineLengthFromText)) + "…"
	}
}
