//
//  CoverageGapRowFitTests.swift
//  NetNewsWireTests
//
//  How a timeline row's coverage line shares its width
//  (Technotes/CoverageGapsDesign.md 5.4, 6 and 7.1).
//

import Foundation
import Testing

@testable import NetNewsWire

struct CoverageGapRowFitTests {

	// Five 6 point dots with 2 points between them are 38 points; with the 6 point margin, 44.
	// "Right" and "0 of 5" with 4 points between them are 75 points.
	private static let sideWidth: CGFloat = 33.0
	private static let countWidth: CGFloat = 38.0
	private static let tailWidth: CGFloat = 70.0

	// MARK: - Coverage Gaps rows

	@Test func everythingFitsOnAWideRow() {
		let fit = makeFit(width: 260.0)

		#expect(fit.stripForm == .dots)
		#expect(fit.stripWidth == 38.0)
		#expect(fit.showsTail)
		#expect(fit.sideOriginX == 44.0)
		#expect(fit.countOriginX == 81.0)
		#expect(fit.tailOriginX == 123.0)
	}

	@Test func theTailGoesFirst() {
		let fit = makeFit(width: 150.0)

		#expect(fit.stripForm == .dots)
		#expect(!fit.showsTail)
	}

	@Test func theTailShowsOnlyWhenItFitsEntirely() {
		#expect(!makeFit(width: 192.0).showsTail)
		#expect(makeFit(width: 193.0).showsTail)
	}

	@Test func thenTheStripBecomesATrack() {
		let fit = makeFit(width: 100.0)

		#expect(fit.stripForm == .track(width: 19.0))
		#expect(!fit.showsTail)
		#expect(fit.sideOriginX == 25.0)
	}

	@Test func theSideAndCountNeverGiveWay() {
		let fit = makeFit(width: 80.0)

		#expect(fit.stripForm == .none)
		#expect(fit.stripWidth == 0.0)
		#expect(fit.sideOriginX == 0.0)
		#expect(fit.countOriginX == Self.sideWidth + CoverageGapRowFit.countMarginLeading)
	}

	@Test func moreThanEightSourcesDrawATrack() {
		let fit = makeFit(width: 260.0, markCount: 12)

		#expect(fit.stripForm == .track(width: CoverageGapRowFit.trackWidth))
		#expect(fit.stripWidth == CoverageGapRowFit.trackWidth)
	}

	@Test func eightSourcesStillDrawDots() {
		let fit = makeFit(width: 260.0, markCount: 8)

		#expect(fit.stripForm == .dots)
		#expect(fit.stripWidth == 62.0)
	}

	@Test func aRowWithNoTailNeverShowsOne() {
		let fit = CoverageGapRowFit(width: 400.0, markCount: 5, dotSize: 6.0, sideWidth: Self.sideWidth, countWidth: Self.countWidth, tailWidth: nil)

		#expect(!fit.showsTail)
	}

	@Test func theStripHasOneMarkPerSourceCoveringOnesFirst() {
		let gap = CoverageGapSummary(primarySide: .right, secondarySide: nil, strength: .strong, isClosed: false, primary: CoverageGapCount(covering: 2, active: 5), rest: CoverageGapCount(covering: 7, active: 9), secondary: nil, comparisonSide: nil, comparison: nil)

		#expect(gap.stripMarks.count == 5)
		#expect(gap.stripMarks.map(\.isCovering) == [true, true, false, false, false])
	}

	// MARK: - Other rows

	@Test func theBadgeFollowsTheCount() {
		let fit = CoverageBadgeRowFit(width: 300.0, countWidth: 60.0, badgeSymbolWidth: 12.0, badgeTextWidth: 35.0)

		#expect(fit.showsBadge)
		#expect(fit.barWidth == CoverageBadgeRowFit.preferredBarWidth)
		#expect(fit.countOriginX == 62.0)
		#expect(fit.badgeSymbolOriginX == 126.0)
		#expect(fit.badgeTextOriginX == 141.0)
	}

	@Test func theBadgeDropsBeforeTheCountTruncates() {
		let fit = CoverageBadgeRowFit(width: 110.0, countWidth: 60.0, badgeSymbolWidth: 12.0, badgeTextWidth: 35.0)

		#expect(!fit.showsBadge)
		#expect(fit.barWidth == 44.0)
		#expect(fit.countWidth == 60.0)
	}

	@Test func theBarShrinksBeforeTheBadgeDrops() {
		let fit = CoverageBadgeRowFit(width: 150.0, countWidth: 60.0, badgeSymbolWidth: 12.0, badgeTextWidth: 35.0)

		#expect(fit.showsBadge)
		#expect(fit.barWidth == 30.0)
	}
}

private extension CoverageGapRowFitTests {

	func makeFit(width: CGFloat, markCount: Int = 5) -> CoverageGapRowFit {
		CoverageGapRowFit(width: width, markCount: markCount, dotSize: 6.0, sideWidth: Self.sideWidth, countWidth: Self.countWidth, tailWidth: Self.tailWidth)
	}
}
