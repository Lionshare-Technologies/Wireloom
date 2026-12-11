//
//  CoverageSummaryTests.swift
//  NetNewsWireTests
//
//  Tests for the shared coverage view models: bar segments, the text beside
//  the bar, the coverage gap flag, bar layout and the lean colours.
//

import Foundation
import CoreGraphics
import Testing

@testable import NetNewsWire

@MainActor struct CoverageSummaryTests {

	// MARK: - Segments and Counts

	@Test func segmentsAreInLeftToRightOrderWithUnlabelledLast() {
		let summary = CoverageSummary(countsByPosition: [.right: 1, .left: 3, .center: 2], unlabelledCount: 2, gapSide: nil)

		let expectedSegments = [
			CoverageBarSegment(kind: .position(.left), count: 3),
			CoverageBarSegment(kind: .position(.center), count: 2),
			CoverageBarSegment(kind: .position(.right), count: 1),
			CoverageBarSegment(kind: .unlabelled, count: 2)
		]
		#expect(summary.segments == expectedSegments)
	}

	@Test func positionsWithNoSourcesHaveNoSegment() {
		let summary = CoverageSummary(countsByPosition: [.left: 0, .leanLeft: 2, .right: 0], unlabelledCount: 0, gapSide: nil)

		#expect(summary.segments == [CoverageBarSegment(kind: .position(.leanLeft), count: 2)])
		#expect(summary.countsByPosition == [.leanLeft: 2])
	}

	@Test func sidesPoolTheirPositions() {
		let summary = CoverageSummary(countsByPosition: [.left: 2, .leanLeft: 1, .center: 4, .leanRight: 3, .right: 5], unlabelledCount: 6, gapSide: nil)

		#expect(summary.count(for: CoverageSide.left) == 3)
		#expect(summary.count(for: CoverageSide.center) == 4)
		#expect(summary.count(for: CoverageSide.right) == 8)
		#expect(summary.labelledCount == 15)
		#expect(summary.sourceCount == 21)
	}

	@Test func positionOrderAndSides() {
		#expect(LeanScalePosition.allCases == [.left, .leanLeft, .center, .leanRight, .right])
		#expect(LeanScalePosition.allCases.map(\.index) == [0, 1, 2, 3, 4])
		#expect(LeanScalePosition.allCases.map(\.side) == [.left, .left, .center, .right, .right])
		#expect(LeanScalePosition(positionID: "lean-right") == .leanRight)
		#expect(LeanScalePosition(positionID: "far-left") == nil)
	}

	// MARK: - Text

	@Test func sourceCountText() {
		let summary = CoverageSummary(countsByPosition: [.left: 5, .center: 3], unlabelledCount: 0, gapSide: nil)

		#expect(summary.sourceCountText == "8 sources")
		#expect(summary.summaryText == "8 sources")
		#expect(summary.gapFlagText == nil)
	}

	@Test func gapFlagWording() {
		#expect(CoverageGapSide.right.flagText == "Coverage Gap on the Right")
		#expect(CoverageGapSide.left.flagText == "Coverage Gap on the Left")
	}

	@Test func summaryTextWithGap() {
		let summary = CoverageSummary(countsByPosition: [.left: 3, .leanLeft: 1, .center: 1], unlabelledCount: 0, gapSide: .right)

		#expect(summary.gapFlagText == "Coverage Gap on the Right")
		#expect(summary.summaryText == "5 sources · Coverage Gap on the Right")
	}

	@Test func accessibilityDescriptionNamesEveryPartOfTheBar() {
		let summary = CoverageSummary(countsByPosition: [.left: 3, .leanLeft: 2, .center: 1], unlabelledCount: 2, gapSide: .right)

		#expect(summary.accessibilityDescription == "8 sources: 3 Left, 2 Lean Left, 1 Center, 2 with no label. Coverage Gap on the Right.")
	}

	@Test func accessibilityDescriptionWithoutGap() {
		let summary = CoverageSummary(countsByPosition: [.leanLeft: 1, .right: 1], unlabelledCount: 0, gapSide: nil)

		#expect(summary.accessibilityDescription == "2 sources: 1 Lean Left, 1 Right.")
	}

	// MARK: - Bar Layout

	@Test func segmentWidthsAreProportional() {
		let segments = [
			CoverageBarSegment(kind: .position(.left), count: 3),
			CoverageBarSegment(kind: .position(.right), count: 1)
		]

		let rects = CoverageBarLayout.segmentRects(for: segments, in: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 6.0))

		#expect(rects.count == 2)
		#expect(isClose(rects[0].minX, 0.0))
		#expect(isClose(rects[0].width, 73.5))
		#expect(isClose(rects[1].minX, 75.5))
		#expect(isClose(rects[1].width, 24.5))
		#expect(isClose(rects[1].maxX, 100.0))
		#expect(rects[0].height == 6.0)
	}

	@Test func smallSegmentsGetTheMinimumWidth() {
		let widths = CoverageBarLayout.segmentWidths(counts: [99, 1], availableWidth: 100.0)

		#expect(widths.count == 2)
		#expect(isClose(widths[0], 96.0))
		#expect(isClose(widths[1], CoverageBarLayout.minimumSegmentWidth))
	}

	@Test func segmentsFitAVeryNarrowBar() {
		let widths = CoverageBarLayout.segmentWidths(counts: [1, 1, 1, 1], availableWidth: 8.0)

		#expect(widths.count == 4)
		#expect(isClose(widths.reduce(0.0, +), 8.0))
	}

	@Test func noSegmentsMeansNoRects() {
		#expect(CoverageBarLayout.segmentRects(for: [], in: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 6.0)).isEmpty)
	}

	// MARK: - Colours

	@Test func everyLeanColourParses() {
		for position in LeanScalePosition.allCases {
			#expect(LeanColorComponents(hex: position.lightHex) != nil)
			#expect(LeanColorComponents(hex: position.darkHex) != nil)
		}
	}

	@Test func hexParsing() {
		let components = LeanColorComponents(hex: "#1F4E9E")

		#expect(components?.red == 31.0 / 255.0)
		#expect(components?.green == 78.0 / 255.0)
		#expect(components?.blue == 158.0 / 255.0)
		#expect(LeanColorComponents(hex: "1F4E9E") == components)
		#expect(LeanColorComponents(hex: "#1F4E9") == nil)
		#expect(LeanColorComponents(hex: "#GGGGGG") == nil)
	}

	@Test func approvedColours() {
		#expect(LeanScalePosition.left.lightHex == "#1F4E9E")
		#expect(LeanScalePosition.leanLeft.lightHex == "#7FA3DB")
		#expect(LeanScalePosition.center.lightHex == "#A39F94")
		#expect(LeanScalePosition.leanRight.lightHex == "#E9A66B")
		#expect(LeanScalePosition.right.lightHex == "#B9560F")
		#expect(LeanScalePosition.left.darkHex == "#4F86E8")
		#expect(LeanScalePosition.leanLeft.darkHex == "#9DBDF0")
		#expect(LeanScalePosition.center.darkHex == "#B5B1A6")
		#expect(LeanScalePosition.leanRight.darkHex == "#F2B77E")
		#expect(LeanScalePosition.right.darkHex == "#E0762A")
	}

	// MARK: - Settings and Picker States

	@Test func clusteringWindowTimeIntervals() {
		#expect(StoryClusteringWindow.standard == .threeDays)
		#expect(StoryClusteringWindow.threeDays.timeInterval == 72.0 * 60.0 * 60.0)
		#expect(StoryClusteringWindow.oneWeek.timeInterval == 7.0 * 24.0 * 60.0 * 60.0)
	}

	@Test func leanStates() {
		#expect(FeedLeanState.none.position == nil)
		#expect(FeedLeanState.suggested(.leanLeft).position == .leanLeft)
		#expect(FeedLeanState.suggested(.leanLeft).isSuggested)
		#expect(!FeedLeanState.chosen(.leanLeft).isSuggested)
		#expect(FeedLeanState.suggested(.leanLeft).summaryText == "Lean Left, suggested")
		#expect(FeedLeanState.chosen(.right).summaryText == "Right")
		#expect(FeedLeanState.none.summaryText == "No Label")
	}
}

private extension CoverageSummaryTests {

	func isClose(_ value: CGFloat, _ expected: CGFloat) -> Bool {
		abs(value - expected) < 0.001
	}
}
