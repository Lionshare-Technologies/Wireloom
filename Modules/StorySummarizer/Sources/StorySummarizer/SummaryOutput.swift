//
//  SummaryOutput.swift
//  StorySummarizer
//
//  A summary as structured parts, read from the model's line-tagged reply
//  (design 9.3): `LEAD:`, `POINT:` (article), `AGREE:`, `LEFT:`, `CENTER:`,
//  `RIGHT:`, `NODIFF:` and, for a story with a coverage gap, `GAP:` (story).
//

import Foundation
import StoryKit

/// The tags a summary's lines start with.
public enum SummaryLineTag: String, Sendable, Hashable, CaseIterable {
	case lead = "LEAD"
	case point = "POINT"
	case agree = "AGREE"
	case left = "LEFT"
	case center = "CENTER"
	case right = "RIGHT"
	case noDifference = "NODIFF"
	case gap = "GAP"
}

/// A summary, or the part of one written so far.
public struct SummaryOutput: Sendable, Hashable {

	/// One sentence: the article's main point, or what happened in the story.
	public var lead: String?
	/// Article summaries: the Key Points.
	public var points: [String]
	/// Story summaries: what every source read agrees on.
	public var agreements: [String]
	/// Story summaries: how each side's coverage differs. Only sides with
	/// text are set.
	public var left: String?
	public var center: String?
	public var right: String?
	/// Story summaries: the model found no meaningful difference (`NODIFF:`).
	public var hasNoMeaningfulDifference: Bool
	/// Story summaries of a story with a coverage gap: one sentence on what
	/// the available coverage emphasises (`GAP:`). Nil in summaries written
	/// without it, including every summary stored before it existed.
	public var gap: String?

	public init(lead: String? = nil, points: [String] = [], agreements: [String] = [], left: String? = nil, center: String? = nil, right: String? = nil, hasNoMeaningfulDifference: Bool = false, gap: String? = nil) {
		self.lead = lead
		self.points = points
		self.agreements = agreements
		self.left = left
		self.center = center
		self.right = right
		self.hasNoMeaningfulDifference = hasNoMeaningfulDifference
		self.gap = gap
	}

	public static let empty = SummaryOutput()

	/// True when nothing has been read yet.
	public var isEmpty: Bool {
		self == Self.empty
	}

	/// A finished reply without a lead is incomplete (design 9.3).
	public var hasLead: Bool {
		lead != nil
	}

	/// The text for one side, if the model wrote any.
	public func text(for side: LeanSide) -> String? {
		switch side {
		case .left:
			left
		case .center:
			center
		case .right:
			right
		}
	}

	/// The sides with text, in the order Left, Center, Right.
	public var sidesWithText: [LeanSide] {
		LeanSide.allCases.filter { text(for: $0) != nil }
	}

	/// Whether How Coverage Differs shows one row per side, rather than the
	/// line "The coverage does not differ in a meaningful way." (design 5.5).
	///
	/// - Parameter readSideCount: How many of Left, Center and Right have at
	///   least one source that was read (in full or from its excerpt).
	public func showsSideRows(readSideCount: Int) -> Bool {
		!hasNoMeaningfulDifference && readSideCount >= 2 && !sidesWithText.isEmpty
	}

	/// The summary as line-tagged text, as it is stored. Reading it back with
	/// `SummaryOutputParser.parse(_:)` gives the same value.
	public var taggedText: String {
		var lines = [String]()
		if let lead {
			lines.append(Self.line(.lead, lead))
		}
		for point in points {
			lines.append(Self.line(.point, point))
		}
		for agreement in agreements {
			lines.append(Self.line(.agree, agreement))
		}
		if let left {
			lines.append(Self.line(.left, left))
		}
		if let center {
			lines.append(Self.line(.center, center))
		}
		if let right {
			lines.append(Self.line(.right, right))
		}
		if let gap {
			lines.append(Self.line(.gap, gap))
		}
		if hasNoMeaningfulDifference {
			lines.append("\(SummaryLineTag.noDifference.rawValue):")
		}
		return lines.joined(separator: "\n")
	}

	/// The number of words in the summary text, for checking length targets.
	public var wordCount: Int {
		var parts = [String]()
		if let lead {
			parts.append(lead)
		}
		parts.append(contentsOf: points)
		parts.append(contentsOf: agreements)
		for side in LeanSide.allCases {
			if let sideText = text(for: side) {
				parts.append(sideText)
			}
		}
		if let gap {
			parts.append(gap)
		}
		var count = 0
		for part in parts {
			count += part.split(whereSeparator: { $0.isWhitespace }).count
		}
		return count
	}
}

private extension SummaryOutput {

	static func line(_ tag: SummaryLineTag, _ value: String) -> String {
		"\(tag.rawValue): \(value)"
	}
}
