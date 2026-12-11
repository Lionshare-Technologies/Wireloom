//
//  SummaryArticle.swift
//  StorySummarizer
//

import Foundation
import StoryKit

/// One article as a summary request sees it: its source, the source's lean
/// label, its headline, the feed's excerpt, and the text read for it.
public struct SummaryArticle: Sendable, Hashable {

	/// The story member this article is, when it came from a story.
	public let articleKey: ArticleKey?
	public let sourceName: String
	public let leanLabel: LeanLabel?
	public let headline: String
	/// The feed's short excerpt.
	public let leadText: String
	public let date: Date
	/// The text the summary is written from: the page's reader text, or the
	/// feed's own text when the page could not be read. Empty until read.
	public let bodyText: String
	/// How `bodyText` was obtained.
	public let readStatus: SummarySourceReadStatus

	public init(articleKey: ArticleKey? = nil, sourceName: String, leanLabel: LeanLabel?, headline: String, leadText: String, date: Date, bodyText: String = "", readStatus: SummarySourceReadStatus = .notRead) {
		self.articleKey = articleKey
		self.sourceName = sourceName
		self.leanLabel = leanLabel
		self.headline = headline
		self.leadText = leadText
		self.date = date
		self.bodyText = bodyText
		self.readStatus = readStatus
	}

	/// This article with the text read for it.
	public func withBody(_ text: String, readStatus status: SummarySourceReadStatus) -> SummaryArticle {
		SummaryArticle(articleKey: articleKey, sourceName: sourceName, leanLabel: leanLabel, headline: headline, leadText: leadText, date: date, bodyText: text, readStatus: status)
	}

	/// The English name of the label's position, such as "Lean Left", as
	/// sent to the model. Nil when the source has no label, or a label on an
	/// axis or position that does not exist.
	public var leanName: String? {
		position?.name
	}

	/// Left, center or right: Left and Lean Left are left, Lean Right and
	/// Right are right. Nil for an unlabelled source.
	public var side: LeanSide? {
		position?.side
	}

	private var position: LeanPosition? {
		guard let leanLabel, let axis = LeanAxis.builtInAxis(withID: leanLabel.axisID) else {
			return nil
		}
		return axis.position(withID: leanLabel.positionID)
	}
}

public extension SummaryArticle {

	/// The articles to summarize a story from: one per source (its earliest),
	/// in order of publication. When the story has more sources than `limit`,
	/// sources are taken in turn from each lean position (and from the
	/// unlabelled sources), so that every side the story has stays in.
	///
	/// For a story with a coverage gap, `gapSides` names the gap side or
	/// sides (Technotes/CoverageGapsDesign.md 9.4): every source on them is
	/// kept, and so is at least one source on each side that has articles;
	/// the rest are taken in turn as above.
	///
	/// `sourceNames` and `leanLabels` are keyed by a member's `feedID`. A
	/// source missing from `sourceNames` is named by its URL's host.
	static func articles(for story: Story, sourceNames: [String: String], leanLabels: [String: LeanLabel], limit: Int = SummaryReadingLimits.defaults.sourcesPerStory, gapSides: [LeanSide] = []) -> [SummaryArticle] {
		guard limit > 0 else {
			return []
		}

		// Members are in date order, so the first member seen for a source is its earliest.
		var representatives = [StoryMember]()
		var seenSourceIDs = Set<String>()
		for member in story.members where !seenSourceIDs.contains(member.feedID) {
			seenSourceIDs.insert(member.feedID)
			representatives.append(member)
		}
		representatives.sort(by: isOrderedBefore)

		let chosen: [StoryMember]
		if representatives.count <= limit {
			chosen = representatives
		} else if gapSides.isEmpty {
			chosen = balancedSelection(of: representatives, leanLabels: leanLabels, limit: limit)
		} else {
			chosen = gapSelection(of: representatives, leanLabels: leanLabels, limit: limit, gapSides: gapSides)
		}

		return chosen.map { member in
			SummaryArticle(
				articleKey: member.id,
				sourceName: sourceName(for: member, sourceNames: sourceNames),
				leanLabel: leanLabels[member.feedID],
				headline: member.title,
				leadText: member.leadText,
				date: member.date
			)
		}
	}
}

private extension SummaryArticle {

	static func isOrderedBefore(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		if lhs.date != rhs.date {
			return lhs.date < rhs.date
		}
		return lhs.id < rhs.id
	}

	/// Takes the earliest source of each lean group in turn until `limit` are
	/// taken, then puts them back in date order. `members` is in date order.
	static func balancedSelection(of members: [StoryMember], leanLabels: [String: LeanLabel], limit: Int) -> [StoryMember] {
		var groupKeys = [String]()
		var membersByGroupKey = [String: [StoryMember]]()
		for member in members {
			let groupKey = leanLabels[member.feedID].map { "\($0.axisID)/\($0.positionID)" } ?? ""
			if membersByGroupKey[groupKey] == nil {
				groupKeys.append(groupKey)
			}
			membersByGroupKey[groupKey, default: []].append(member)
		}

		var selection = [StoryMember]()
		var round = 0
		while selection.count < limit {
			var tookAny = false
			for groupKey in groupKeys {
				guard selection.count < limit, let groupMembers = membersByGroupKey[groupKey], round < groupMembers.count else {
					continue
				}
				selection.append(groupMembers[round])
				tookAny = true
			}
			if !tookAny {
				break
			}
			round += 1
		}
		return selection.sorted(by: isOrderedBefore)
	}

	/// Keeps the earliest source on each side that has articles, then every
	/// source on the gap sides, then fills the rest as `balancedSelection`
	/// does. `members` is in date order.
	static func gapSelection(of members: [StoryMember], leanLabels: [String: LeanLabel], limit: Int, gapSides: [LeanSide]) -> [StoryMember] {
		var required = [StoryMember]()
		var requiredKeys = Set<ArticleKey>()
		for wantedSide in LeanSide.allCases {
			if let first = members.first(where: { leanSide(of: leanLabels[$0.feedID]) == wantedSide }) {
				required.append(first)
				requiredKeys.insert(first.id)
			}
		}
		for member in members where !requiredKeys.contains(member.id) {
			if let memberSide = leanSide(of: leanLabels[member.feedID]), gapSides.contains(memberSide) {
				required.append(member)
				requiredKeys.insert(member.id)
			}
		}
		var selection = Array(required.prefix(limit))
		let remainingLimit = limit - selection.count
		if remainingLimit > 0 {
			let remaining = members.filter { !requiredKeys.contains($0.id) }
			selection.append(contentsOf: balancedSelection(of: remaining, leanLabels: leanLabels, limit: remainingLimit))
		}
		return selection.sorted(by: isOrderedBefore)
	}

	static func leanSide(of leanLabel: LeanLabel?) -> LeanSide? {
		guard let leanLabel, let axis = LeanAxis.builtInAxis(withID: leanLabel.axisID) else {
			return nil
		}
		return axis.position(withID: leanLabel.positionID)?.side
	}

	static func sourceName(for member: StoryMember, sourceNames: [String: String]) -> String {
		if let name = sourceNames[member.feedID], !name.isEmpty {
			return name
		}
		return URL(string: member.feedID)?.host() ?? member.feedID
	}
}
