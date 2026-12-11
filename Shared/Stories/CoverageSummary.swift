//
//  CoverageSummary.swift
//  Wireloom
//
//  What the interface shows about a story's coverage: the bar's segments,
//  the source count, the coverage gap flag and what VoiceOver says. Both
//  apps and the article view render from this, so the wording and the bar
//  are the same everywhere.
//

import Foundation
import CoreGraphics
import StoryKit

/// The side of a coverage gap: the side of the reader's sources that
/// covered the story much less than the other two (Technotes/CoverageGapsDesign.md 3).
enum CoverageGapSide: String, CaseIterable, Sendable, Hashable {
	case left
	case center
	case right

	init?(leanSide: LeanSide) {
		switch leanSide {
		case .left:
			self = .left
		case .center:
			self = .center
		case .right:
			self = .right
		}
	}

	var leanSide: LeanSide {
		switch self {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	var coverageSide: CoverageSide {
		switch self {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	/// The flag shown for the gap: "Coverage Gap on the Left", "Coverage Gap
	/// in the Center", "Coverage Gap on the Right".
	var flagText: String {
		CoverageGapStrings.flagText(for: self)
	}

	/// "Left", "Center" or "Right": the badge's word.
	var name: String {
		coverageSide.name
	}
}

/// One side's counts in a coverage gap: covering sources of active sources.
struct CoverageGapCount: Sendable, Hashable {
	let covering: Int
	let active: Int
}

/// One of the user's active sources on the gap side, for the row's dot
/// strip (design 5.4): filled in its position's colour if it covered the
/// story, a ring if not.
struct CoverageGapMark: Sendable, Hashable {
	/// Nil when the position is not known; the side's colour is used.
	let position: LeanScalePosition?
	let isCovering: Bool
}

/// What rows, badges and the Coverage section show about a story's
/// coverage gap. Made by `StoryCoverageProvider` only while Coverage Gaps
/// is unlocked, and only for a gap at a listed strength.
struct CoverageGapSummary: Sendable, Hashable {

	let primarySide: CoverageGapSide
	let secondarySide: CoverageGapSide?
	/// The primary side's strength; for a closed gap, its strength while open.
	let strength: CoverageGapStrength
	let isClosed: Bool
	/// The primary side: "0 of 5".
	let primary: CoverageGapCount
	/// The other two sides combined, for VoiceOver: "9 of your 11 Left and Right sources".
	let rest: CoverageGapCount
	/// The secondary side's counts, when there is one.
	let secondary: CoverageGapCount?
	/// The other side with the highest rate, for the row's optional tail
	/// when there is no secondary side: "· Left 4 of 6".
	let comparisonSide: CoverageGapSide?
	let comparison: CoverageGapCount?
	/// The primary side's sources for the row's dot strip: covering ones
	/// first, each group in Left-to-Right position order. Empty when the
	/// positions were not given; the strip then uses `primary`'s counts.
	var primaryMarks: [CoverageGapMark] = []

	/// The marks the row's strip draws: `primaryMarks`, or one per active
	/// source in the side's colour when those were not given.
	var stripMarks: [CoverageGapMark] {
		if primaryMarks.count == primary.active {
			return primaryMarks
		}
		var marks = [CoverageGapMark]()
		for index in 0..<max(0, primary.active) {
			marks.append(CoverageGapMark(position: nil, isCovering: index < primary.covering))
		}
		return marks
	}

	/// The Coverage Gaps row: "Right 0 of 5", "Right 2 of 5 · later".
	var rowText: String {
		CoverageGapStrings.rowText(side: primarySide, covering: primary.covering, active: primary.active, isClosed: isClosed)
	}

	/// The row's side name, drawn semibold: "Right".
	var rowSideText: String {
		primarySide.name
	}

	/// The row's count, drawn in the secondary colour: "0 of 5", "2 of 5 · later".
	var rowCountText: String {
		CoverageGapStrings.rowCountText(covering: primary.covering, active: primary.active, isClosed: isClosed)
	}

	/// The optional tail, shown only if it fits entirely: the secondary side
	/// ("· Center 0 of 3"), otherwise the comparison ("· Left 4 of 6").
	var rowTailText: String? {
		if let secondarySide, let secondary {
			return CoverageGapStrings.rowTailText(side: secondarySide, covering: secondary.covering, active: secondary.active)
		}
		if let comparisonSide, let comparison {
			return CoverageGapStrings.rowTailText(side: comparisonSide, covering: comparison.covering, active: comparison.active)
		}
		return nil
	}

	/// Accessibility sizes: "Center: 0 of your 3 sources" and "Left and Right: 9 of 11".
	var accessibilitySizeLines: [String] {
		[
			CoverageGapStrings.accessibilitySizeSideText(side: primarySide, covering: primary.covering, active: primary.active),
			CoverageGapStrings.accessibilitySizeRestText(excluding: primarySide, covering: rest.covering, active: rest.active)
		]
	}

	/// VoiceOver for a Coverage Gaps row.
	var rowAccessibilityLabel: String {
		CoverageGapStrings.rowAccessibilityLabel(side: primarySide, strength: strength, isClosed: isClosed, covering: primary.covering, active: primary.active, restCovering: rest.covering, restActive: rest.active)
	}

	/// The badge in other lists: "Right". Nil for a closed gap, which gets no badge.
	var badgeText: String? {
		isClosed ? nil : primarySide.name
	}

	/// VoiceOver for the badge: "Coverage gap on the Right, strong."
	var badgeAccessibilityLabel: String? {
		isClosed ? nil : CoverageGapStrings.badgeAccessibilityLabel(side: primarySide, strength: strength)
	}

	/// The long flag: "Coverage Gap on the Right".
	var flagText: String {
		primarySide.flagText
	}
}

/// One segment of the coverage bar.
struct CoverageBarSegment: Sendable, Hashable {

	enum Kind: Sendable, Hashable {
		/// Sources at one lean position. Drawn filled, in the position's colour.
		case position(LeanScalePosition)
		/// Sources with no label. Drawn hollow, at the right end.
		case unlabelled
	}

	let kind: Kind
	/// The number of sources. Always at least 1.
	let count: Int
}

struct CoverageSummary: Sendable, Hashable {

	/// Sources at each position. Positions with no sources are absent.
	let countsByPosition: [LeanScalePosition: Int]
	let unlabelledCount: Int
	/// The primary side of an open coverage gap, while Coverage Gaps is
	/// unlocked: what the flag and the badge name. Nil for a closed gap.
	let gapSide: CoverageGapSide?
	/// The story's coverage gap, open or closed, while Coverage Gaps is unlocked.
	let gap: CoverageGapSummary?

	init(countsByPosition: [LeanScalePosition: Int], unlabelledCount: Int, gapSide: CoverageGapSide?) {
		self.countsByPosition = countsByPosition.filter { $0.value > 0 }
		self.unlabelledCount = max(0, unlabelledCount)
		self.gapSide = gapSide
		self.gap = nil
	}

	init(countsByPosition: [LeanScalePosition: Int], unlabelledCount: Int, gap: CoverageGapSummary?) {
		self.countsByPosition = countsByPosition.filter { $0.value > 0 }
		self.unlabelledCount = max(0, unlabelledCount)
		self.gap = gap
		if let gap, !gap.isClosed {
			self.gapSide = gap.primarySide
		} else {
			self.gapSide = nil
		}
	}

	// MARK: - Counts

	func count(for position: LeanScalePosition) -> Int {
		countsByPosition[position] ?? 0
	}

	func count(for side: CoverageSide) -> Int {
		var total = 0
		for (position, count) in countsByPosition where position.side == side {
			total += count
		}
		return total
	}

	var labelledCount: Int {
		countsByPosition.values.reduce(0, +)
	}

	var sourceCount: Int {
		labelledCount + unlabelledCount
	}

	// MARK: - Bar

	/// The bar's segments: one per position that has sources, in Left-to-Right
	/// order, then one for sources with no label.
	var segments: [CoverageBarSegment] {
		var barSegments = [CoverageBarSegment]()
		for position in LeanScalePosition.allCases {
			let positionCount = count(for: position)
			if positionCount > 0 {
				barSegments.append(CoverageBarSegment(kind: .position(position), count: positionCount))
			}
		}
		if unlabelledCount > 0 {
			barSegments.append(CoverageBarSegment(kind: .unlabelled, count: unlabelledCount))
		}
		return barSegments
	}

	// MARK: - Text

	/// "8 sources".
	var sourceCountText: String {
		Self.sourceCountText(sourceCount)
	}

	/// "Coverage Gap on the Left", "in the Center" or "on the Right", or nil
	/// when the story has no open coverage gap.
	var gapFlagText: String? {
		gapSide?.flagText
	}

	/// "5 sources · Coverage Gap on the Right", or just "5 sources".
	var summaryText: String {
		guard let gapFlagText else {
			return sourceCountText
		}
		return sourceCountText + Self.separator + gapFlagText
	}

	/// What VoiceOver says for the bar and flag together, such as
	/// "8 sources: 3 Left, 2 Lean Left, 1 Center, 2 with no label. Coverage Gap on the Right."
	var accessibilityDescription: String {
		var description = barAccessibilityDescription
		if let gapFlagText {
			description += " " + gapFlagText + "."
		}
		return description
	}

	/// What VoiceOver says for a row's bar and badge (design 7.1): "8 sources:
	/// 3 Left, 2 Lean Left, 1 Center. Coverage gap on the Right, strong."
	var rowAccessibilityDescription: String {
		guard gapSide != nil, let badgeLabel = gap?.badgeAccessibilityLabel else {
			return barAccessibilityDescription
		}
		return barAccessibilityDescription + " " + badgeLabel
	}

	/// The bar alone: "8 sources: 3 Left, 2 Lean Left, 1 Center, 2 with no label."
	var barAccessibilityDescription: String {
		var parts = [String]()
		for position in LeanScalePosition.allCases {
			let positionCount = count(for: position)
			if positionCount > 0 {
				parts.append(Self.positionCountText(positionCount, position: position))
			}
		}
		if unlabelledCount > 0 {
			parts.append(Self.unlabelledCountText(unlabelledCount))
		}

		var description = sourceCountText
		if !parts.isEmpty {
			description += ": " + parts.joined(separator: ", ")
		}
		description += "."
		return description
	}

	static let separator = " · "

	static func sourceCountText(_ count: Int) -> String {
		let attributedString = AttributedString(localized: "^[\(count) source](inflect: true)", comment: "The number of sources covering a story, such as “8 sources”")
		return String(attributedString.characters)
	}

	/// "3 Lean Left".
	static func positionCountText(_ count: Int, position: LeanScalePosition) -> String {
		let format = NSLocalizedString("%lld %@", comment: "Accessibility: a number of sources and their lean position, such as “3 Lean Left”")
		return String.localizedStringWithFormat(format, count, position.name)
	}

	/// "2 with no label".
	static func unlabelledCountText(_ count: Int) -> String {
		let format = NSLocalizedString("%lld with no label", comment: "Accessibility: the number of a story’s sources that have no lean label")
		return String.localizedStringWithFormat(format, count)
	}
}

// MARK: - StoryKit

extension CoverageSummary {

	/// `assessment` is the story's assessment, given only while Coverage
	/// Gaps is unlocked and when its gap is at a listed strength.
	/// `sourcePosition` gives a source's lean position, for the row's dot strip.
	init(distribution: CoverageDistribution, assessment: CoverageGapAssessment?, sourcePosition: (String) -> LeanScalePosition? = { _ in nil }) {
		var countsByPosition = [LeanScalePosition: Int]()
		if distribution.axisID == LeanScalePosition.axisID {
			for position in LeanScalePosition.allCases {
				countsByPosition[position] = distribution.count(forPositionID: position.positionID)
			}
		}
		// Sources on an axis the interface does not draw count as unlabelled.
		let labelledCount = countsByPosition.values.reduce(0, +)
		let unlabelledCount = distribution.totalCount - labelledCount
		var gapSummary: CoverageGapSummary?
		if let assessment, let gap = assessment.gap {
			gapSummary = CoverageGapSummary(gap: gap, sides: assessment.sides)
			gapSummary?.primaryMarks = CoverageGapSummary.marks(of: gap.primary, sourcePosition: sourcePosition)
		}
		self.init(countsByPosition: countsByPosition, unlabelledCount: unlabelledCount, gap: gapSummary)
	}
}

extension CoverageGapSummary {

	/// `sides` are the story's sides from its assessment, for the row's
	/// comparison tail: the other side with the highest rate.
	init?(gap: CoverageGap, sides: [SideCoverage]) {
		guard let primarySide = CoverageGapSide(leanSide: gap.side) else {
			return nil
		}
		let primaryTest = gap.primary.test
		var comparisonSide: CoverageGapSide?
		var comparison: CoverageGapCount?
		var bestRate = -1.0
		for sideCoverage in sides where sideCoverage.side != gap.side && sideCoverage.activeSourceCount > 0 {
			let rate = sideCoverage.test.rate
			if rate > bestRate {
				bestRate = rate
				comparisonSide = CoverageGapSide(leanSide: sideCoverage.side)
				comparison = CoverageGapCount(covering: sideCoverage.coveringSourceCount, active: sideCoverage.activeSourceCount)
			}
		}
		self.primarySide = primarySide
		self.secondarySide = gap.secondary.flatMap { CoverageGapSide(leanSide: $0.side) }
		self.strength = gap.strength
		self.isClosed = gap.isClosed
		self.primary = CoverageGapCount(covering: primaryTest.coveringSourceCount, active: primaryTest.activeSourceCount)
		self.rest = CoverageGapCount(covering: primaryTest.restCoveringSourceCount, active: primaryTest.restActiveSourceCount)
		self.secondary = gap.secondary.map { CoverageGapCount(covering: $0.coveringSourceCount, active: $0.activeSourceCount) }
		self.comparisonSide = comparisonSide
		self.comparison = comparison
	}

	/// A side's sources as strip marks: covering ones first, each group in
	/// Left-to-Right position order, sources with no known position last.
	static func marks(of coverage: SideCoverage, sourcePosition: (String) -> LeanScalePosition?) -> [CoverageGapMark] {
		let covering = coverage.coveringSourceIDs.map { CoverageGapMark(position: sourcePosition($0), isCovering: true) }
		let notCovering = coverage.notCoveringSourceIDs.map { CoverageGapMark(position: sourcePosition($0), isCovering: false) }
		return sortedByPosition(covering) + sortedByPosition(notCovering)
	}

	private static func sortedByPosition(_ marks: [CoverageGapMark]) -> [CoverageGapMark] {
		marks.sorted { lhs, rhs in
			(lhs.position?.index ?? Int.max) < (rhs.position?.index ?? Int.max)
		}
	}
}

// MARK: - Bar Layout

/// Where the bar's segments go. Widths are proportional to the number of
/// sources, with a small gap between segments and a minimum width so a
/// single source among many stays visible.
struct CoverageBarLayout {

	static let segmentGap: CGFloat = 2.0
	static let minimumSegmentWidth: CGFloat = 4.0

	/// One rect per segment, left to right, filling `bounds`.
	static func segmentRects(for segments: [CoverageBarSegment], in bounds: CGRect) -> [CGRect] {
		guard !segments.isEmpty, bounds.width > 0.0 else {
			return []
		}

		let totalGap = segmentGap * CGFloat(segments.count - 1)
		let availableWidth = max(0.0, bounds.width - totalGap)
		let widths = segmentWidths(counts: segments.map(\.count), availableWidth: availableWidth)

		var rects = [CGRect]()
		var originX = bounds.minX
		for width in widths {
			rects.append(CGRect(x: originX, y: bounds.minY, width: width, height: bounds.height))
			originX += width + segmentGap
		}
		return rects
	}

	/// Proportional widths that add up to `availableWidth`. Segments that
	/// would be narrower than the minimum get the minimum, and the others
	/// share what is left.
	static func segmentWidths(counts: [Int], availableWidth: CGFloat) -> [CGFloat] {
		guard !counts.isEmpty else {
			return []
		}
		let minimumWidth = min(minimumSegmentWidth, availableWidth / CGFloat(counts.count))

		var widths = [CGFloat](repeating: 0.0, count: counts.count)
		var isAtMinimum = [Bool](repeating: false, count: counts.count)

		// Each pass fixes at least one more segment at the minimum, or finishes.
		for _ in 0..<counts.count {
			var flexibleCount = 0
			var fixedWidth: CGFloat = 0.0
			for (index, count) in counts.enumerated() {
				if isAtMinimum[index] {
					fixedWidth += minimumWidth
				} else {
					flexibleCount += max(0, count)
				}
			}
			let flexibleWidth = max(0.0, availableWidth - fixedWidth)

			var didFixSegment = false
			for (index, count) in counts.enumerated() where !isAtMinimum[index] {
				let width = flexibleCount > 0 ? flexibleWidth * CGFloat(max(0, count)) / CGFloat(flexibleCount) : 0.0
				if width < minimumWidth {
					isAtMinimum[index] = true
					didFixSegment = true
				} else {
					widths[index] = width
				}
			}
			if !didFixSegment {
				break
			}
		}

		for index in counts.indices where isAtMinimum[index] {
			widths[index] = minimumWidth
		}
		return widths
	}
}
