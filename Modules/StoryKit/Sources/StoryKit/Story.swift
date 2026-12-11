//
//  Story.swift
//  StoryKit
//

import Foundation

/// A group of articles, from one or more feeds, about the same event.
///
/// A story always has at least one member. Members are kept in order of date,
/// then article key.
public struct Story: Sendable, Hashable, Identifiable {

	public let id: String
	public private(set) var members: [StoryMember]

	/// Returns nil when `members` is empty. Use this to rebuild stories from storage.
	public init?(id: String, members: [StoryMember]) {
		guard !members.isEmpty else {
			return nil
		}
		self.id = id
		self.members = members.sorted(by: StoryMember.isOrderedBefore)
	}

	init(id: String, founder: StoryMember) {
		self.id = id
		self.members = [founder]
	}

	/// The earliest member.
	public var leadMember: StoryMember {
		members[0]
	}

	public var startDate: Date {
		members[0].date
	}

	public var endDate: Date {
		members[members.count - 1].date
	}

	/// The distinct feeds that cover this story.
	public var feedIDs: Set<String> {
		Set(members.map(\.feedID))
	}

	public var sourceCount: Int {
		feedIDs.count
	}

	public func contains(_ articleKey: ArticleKey) -> Bool {
		members.contains { $0.id == articleKey }
	}

	/// How the story's sources are spread across `axis`. Each feed counts once.
	/// `labels` maps feed ID to that feed's label; feeds missing from it, or
	/// labelled on another axis, count as unlabelled.
	public func coverage(on axis: LeanAxis, labels: [String: LeanLabel]) -> CoverageDistribution {
		let sourceLabels = feedIDs.map { labels[$0] }
		return CoverageDistribution(axis: axis, sourceLabels: sourceLabels)
	}
}

extension Story {

	mutating func insert(_ member: StoryMember) {
		members.append(member)
		members.sort(by: StoryMember.isOrderedBefore)
	}

	mutating func absorb(_ other: Story) {
		members.append(contentsOf: other.members)
		members.sort(by: StoryMember.isOrderedBefore)
	}

	/// Removes the members with the given keys. Returns false when nothing was removed.
	mutating func removeMembers(_ keys: Set<ArticleKey>) -> Bool {
		let countBefore = members.count
		members.removeAll { keys.contains($0.id) }
		return members.count != countBefore
	}
}
