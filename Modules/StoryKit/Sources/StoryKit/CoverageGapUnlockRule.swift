//
//  CoverageGapUnlockRule.swift
//  StoryKit
//
//  When Coverage Gaps has enough to compare (Technotes/CoverageGapsDesign.md
//  4.1): at least 2 of the 3 sides each have at least 2 labelled feeds the
//  user follows. Activity does not count; the rule is the same in both
//  directions.
//

import Foundation

public enum CoverageGapUnlockRule {

	/// A side counts once it has this many labelled feeds.
	public static let minimumFeedsPerSide = 2
	/// Coverage Gaps unlocks once this many sides count.
	public static let minimumSides = 2

	/// Whether Coverage Gaps is unlocked for these counts of labelled feeds per side.
	public static func isUnlocked(labelledFeedCountsBySide: [LeanSide: Int]) -> Bool {
		sidesMeetingMinimum(labelledFeedCountsBySide: labelledFeedCountsBySide).count >= minimumSides
	}

	/// The sides with at least `minimumFeedsPerSide` labelled feeds, in the
	/// order Left, Center, Right.
	public static func sidesMeetingMinimum(labelledFeedCountsBySide: [LeanSide: Int]) -> [LeanSide] {
		LeanSide.allCases.filter { (labelledFeedCountsBySide[$0] ?? 0) >= minimumFeedsPerSide }
	}
}

/// The feeds the user follows, by side and position, with the number that
/// have no label: what the lock and Your Feeds by Side show (design 4.3–4.5).
///
/// Feeds are counted by source, so a feed followed in two accounts counts
/// once. Suggested labels count, as everywhere.
public struct CoverageGapFeedMix: Sendable, Hashable {

	/// Labelled feeds per position ID on the axis. Every position is present.
	public let countsByPositionID: [String: Int]
	/// Labelled feeds per side. Every side is present.
	public let countsBySide: [LeanSide: Int]
	/// Feeds with no label on the axis, or at a position with no side.
	public let unlabelledCount: Int

	public static let empty = CoverageGapFeedMix(axis: .political5, labels: [:], sourceIDs: [])

	/// - Parameters:
	///   - labels: Lean labels by source ID. Labels for sources not in
	///     `sourceIDs` are ignored.
	///   - sourceIDs: Every source the user follows, labelled or not.
	public init(axis: LeanAxis, labels: [String: LeanLabel], sourceIDs: Set<String>) {
		var countsByPositionID = [String: Int]()
		for position in axis.positions {
			countsByPositionID[position.id] = 0
		}
		var countsBySide = [LeanSide: Int]()
		for side in LeanSide.allCases {
			countsBySide[side] = 0
		}
		var unlabelledCount = 0
		for sourceID in sourceIDs {
			guard let label = labels[sourceID], label.axisID == axis.id, let position = axis.position(withID: label.positionID), let positionSide = position.side else {
				unlabelledCount += 1
				continue
			}
			countsByPositionID[position.id, default: 0] += 1
			countsBySide[positionSide, default: 0] += 1
		}
		self.countsByPositionID = countsByPositionID
		self.countsBySide = countsBySide
		self.unlabelledCount = unlabelledCount
	}

	/// For tests and previews: counts given directly.
	public init(countsBySide: [LeanSide: Int], unlabelledCount: Int, countsByPositionID: [String: Int] = [:]) {
		var sides = [LeanSide: Int]()
		for side in LeanSide.allCases {
			sides[side] = max(0, countsBySide[side] ?? 0)
		}
		self.countsBySide = sides
		self.unlabelledCount = max(0, unlabelledCount)
		self.countsByPositionID = countsByPositionID
	}

	public func count(for side: LeanSide) -> Int {
		countsBySide[side] ?? 0
	}

	public func count(forPositionID positionID: String) -> Int {
		countsByPositionID[positionID] ?? 0
	}

	public var labelledCount: Int {
		LeanSide.allCases.reduce(0) { $0 + count(for: $1) }
	}

	/// Every feed, labelled or not.
	public var totalCount: Int {
		labelledCount + unlabelledCount
	}

	public var isUnlocked: Bool {
		CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: countsBySide)
	}

	/// Sides with fewer than the 2 labelled feeds a side needs, in the order
	/// Left, Center, Right.
	public var sidesBelowMinimum: [LeanSide] {
		LeanSide.allCases.filter { count(for: $0) < CoverageGapUnlockRule.minimumFeedsPerSide }
	}

	/// How many more labelled feeds `side` needs to count: 0, 1 or 2.
	public func feedsNeeded(on side: LeanSide) -> Int {
		max(0, CoverageGapUnlockRule.minimumFeedsPerSide - count(for: side))
	}

	/// Sides with at least one labelled feed, in the order Left, Center, Right.
	public var sidesWithFeeds: [LeanSide] {
		LeanSide.allCases.filter { count(for: $0) > 0 }
	}
}
