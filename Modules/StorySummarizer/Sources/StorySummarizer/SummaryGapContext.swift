//
//  SummaryGapContext.swift
//  StorySummarizer
//
//  The coverage gap a story summary request carries
//  (Technotes/CoverageGapsDesign.md 9.3): the gap side or sides and each
//  side's counts, which become an addendum to the story instructions.
//

import Foundation
import StoryKit

/// A story's coverage gap, as the summary prompt states it.
public struct SummaryGapContext: Sendable, Hashable {

	/// One side's counts among the reader's sources.
	public struct SideCount: Sendable, Hashable {
		public let side: LeanSide
		/// Sources on the side that covered the story.
		public let coveringSourceCount: Int
		/// The reader's sources on the side that were publishing at the time.
		public let activeSourceCount: Int

		public init(side: LeanSide, coveringSourceCount: Int, activeSourceCount: Int) {
			self.side = side
			self.coveringSourceCount = coveringSourceCount
			self.activeSourceCount = activeSourceCount
		}
	}

	public let primarySide: LeanSide
	public let secondarySide: LeanSide?
	/// Counts for each side with at least one active source, in the order Left, Center, Right.
	public let sideCounts: [SideCount]

	public init(primarySide: LeanSide, secondarySide: LeanSide?, sideCounts: [SideCount]) {
		self.primarySide = primarySide
		self.secondarySide = secondarySide
		let ordered = LeanSide.allCases.compactMap { side in
			sideCounts.first { $0.side == side && $0.activeSourceCount > 0 }
		}
		self.sideCounts = ordered
	}

	/// The gap sides: the primary side, then the secondary side if any.
	public var gapSides: [LeanSide] {
		if let secondarySide {
			return [primarySide, secondarySide]
		}
		return [primarySide]
	}

	/// The addendum to the story instructions, such as: "Among the reader's
	/// sources, the Center side covered this story less than the others: 0
	/// of 3 Center sources; 5 of 6 Left; 4 of 5 Right. Add one line GAP: …"
	public var instructionsAddendum: String {
		let sideNames = gapSides.map(Self.englishName(for:))
		let subject: String
		if sideNames.count > 1 {
			subject = "the \(sideNames.joined(separator: " and ")) sides"
		} else {
			subject = "the \(sideNames.joined()) side"
		}

		var countParts = [String]()
		for side in gapSides {
			if let count = sideCounts.first(where: { $0.side == side }) {
				countParts.append("\(count.coveringSourceCount) of \(count.activeSourceCount) \(Self.englishName(for: side)) sources")
			}
		}
		for count in sideCounts where !gapSides.contains(count.side) {
			countParts.append("\(count.coveringSourceCount) of \(count.activeSourceCount) \(Self.englishName(for: count.side))")
		}

		var text = "Among the reader's sources, \(subject) covered this story less than the others"
		if countParts.isEmpty {
			text += "."
		} else {
			text += ": " + countParts.joined(separator: "; ") + "."
		}
		text += " Add one line GAP: one sentence on what the available coverage emphasises, comparing the sides that have articles. Do not guess why any source did not cover the story, and do not describe any source as biased."
		return text
	}

	static func englishName(for side: LeanSide) -> String {
		switch side {
		case .left:
			"Left"
		case .center:
			"Center"
		case .right:
			"Right"
		}
	}
}
