//
//  CoverageGapStringsTests.swift
//  NetNewsWireTests
//
//  The wording of Coverage Gaps, checked against the examples in
//  Technotes/CoverageGapsDesign.md (sections 4.3–4.5, 5.1, 6, 7.1, 8.3, 9.2, 10).
//

import Foundation
import Testing
import StoryKit

@testable import NetNewsWire

@MainActor struct CoverageGapStringsTests {

	// MARK: - Rows and badges

	@Test func rowTexts() {
		#expect(CoverageGapStrings.rowText(side: .right, covering: 0, active: 5, isClosed: false) == "Right 0 of 5")
		#expect(CoverageGapStrings.rowText(side: .center, covering: 0, active: 3, isClosed: false) == "Center 0 of 3")
		#expect(CoverageGapStrings.rowText(side: .right, covering: 2, active: 5, isClosed: true) == "Right 2 of 5 · later")
		#expect(CoverageGapStrings.rowTailText(side: .center, covering: 0, active: 3) == "· Center 0 of 3")
		#expect(CoverageGapStrings.rowTailText(side: .left, covering: 4, active: 6) == "· Left 4 of 6")
		#expect(CoverageGapStrings.accessibilitySizeSideText(side: .center, covering: 0, active: 3) == "Center: 0 of your 3 sources")
		#expect(CoverageGapStrings.accessibilitySizeRestText(excluding: .center, covering: 9, active: 11) == "Left and Right: 9 of 11")
	}

	@Test func rowVoiceOver() {
		let center = CoverageGapStrings.rowAccessibilityLabel(side: .center, strength: .strong, isClosed: false, covering: 0, active: 3, restCovering: 9, restActive: 11)
		#expect(center == "Coverage gap in the Center, strong: 0 of your 3 Center sources covered this story; 9 of your 11 Left and Right sources did.")
		let right = CoverageGapStrings.rowAccessibilityLabel(side: .right, strength: .strong, isClosed: false, covering: 0, active: 5, restCovering: 5, restActive: 8)
		#expect(right == "Coverage gap on the Right, strong: 0 of your 5 Right sources covered this story; 5 of your 8 Left and Center sources did.")
		#expect(CoverageGapStrings.badgeAccessibilityLabel(side: .right, strength: .strong) == "Coverage gap on the Right, strong.")
		#expect(CoverageGapStrings.showCoverageGapTitle == "Show Coverage Gap")
	}

	@Test func flags() {
		#expect(CoverageGapSide.left.flagText == "Coverage Gap on the Left")
		#expect(CoverageGapSide.center.flagText == "Coverage Gap in the Center")
		#expect(CoverageGapSide.right.flagText == "Coverage Gap on the Right")
	}

	@Test func gapSummaryRowAndBadge() {
		let open = CoverageGapSummary(primarySide: .right, secondarySide: .center, strength: .clear, isClosed: false, primary: CoverageGapCount(covering: 0, active: 5), rest: CoverageGapCount(covering: 5, active: 9), secondary: CoverageGapCount(covering: 0, active: 3), comparisonSide: .left, comparison: CoverageGapCount(covering: 5, active: 6))
		#expect(open.rowText == "Right 0 of 5")
		#expect(open.rowTailText == "· Center 0 of 3")
		#expect(open.badgeText == "Right")

		let closed = CoverageGapSummary(primarySide: .right, secondarySide: nil, strength: .clear, isClosed: true, primary: CoverageGapCount(covering: 2, active: 5), rest: CoverageGapCount(covering: 5, active: 8), secondary: nil, comparisonSide: .left, comparison: CoverageGapCount(covering: 4, active: 6))
		#expect(closed.rowText == "Right 2 of 5 · later")
		#expect(closed.rowTailText == "· Left 4 of 6")
		#expect(closed.badgeText == nil)

		// A closed gap gets no flag or badge outside Coverage Gaps.
		let summary = CoverageSummary(countsByPosition: [.left: 4, .center: 1, .right: 2], unlabelledCount: 0, gap: closed)
		#expect(summary.gapSide == nil)
		#expect(summary.gap == closed)
		let openSummary = CoverageSummary(countsByPosition: [.left: 4, .center: 1], unlabelledCount: 0, gap: open)
		#expect(openSummary.gapSide == .right)
		#expect(openSummary.summaryText == "5 sources · Coverage Gap on the Right")
	}

	// MARK: - Card and panel

	@Test func cardSentences() {
		#expect(CoverageGapStrings.cardSentence(side: .center, covering: 0, active: 3, restCovering: 9, restActive: 11) == "None of your 3 Center sources has covered this story. 9 of your 11 Left and Right sources have.")
		#expect(CoverageGapStrings.cardSentence(side: .right, covering: 2, active: 8, restCovering: 7, restActive: 9) == "Only 2 of your 8 Right sources have covered this story. 7 of your 9 Left and Center sources have.")
		#expect(CoverageGapStrings.closedCardSentence(side: .right, covering: 2, active: 5, hoursAfterFirstReport: 31) == "The Right has since covered this story: 2 of your 5 Right sources, the first 31 hours after the first report.")
		#expect(CoverageGapStrings.cardTitle(side: .center, strength: .strong, isClosed: false) == "Coverage Gap in the Center · Strong")
		#expect(CoverageGapStrings.cardTitle(side: .right, strength: .strong, isClosed: true) == "Coverage Gap on the Right · Closed")
	}

	@Test func panelStates() {
		#expect(CoverageGapStrings.noneStatusSentence(side: .center, expected: 2, restCovering: 9, restActive: 11) == "9 of your 11 Left and Right sources have. If coverage matched your mix of sources, about 2 Center sources would have.")
		#expect(CoverageGapStrings.twoSidesHeadline(primary: .right, primaryCovering: 0, primaryActive: 5, secondary: .center, secondaryCovering: 0, secondaryActive: 3) == "None of your 5 Right sources and none of your 3 Center sources has covered this story.")
		#expect(CoverageGapStrings.restCoveredSentence(sideText: "Left", covering: 5, active: 6) == "5 of your 6 Left sources have.")
		#expect(CoverageGapStrings.closedHeadline(side: .right) == "The Right has since covered this story.")
		#expect(CoverageGapStrings.closedStatusSentence(side: .right, covering: 2, active: 5, hoursAfterFirstReport: 31) == "2 of your 5 Right sources covered it, the first 31 hours after the first report.")
		#expect(CoverageGapStrings.tooFewLabelledSentence(minimum: 3, labelled: 2, unlabelled: 3) == "A story needs at least 3 sources with a lean label. This one has 2, and 3 without a label.")
		#expect(CoverageGapStrings.sideNotTestableHeadline(side: .right, activeCount: 1) == "You follow only one source on the Right that was publishing at the time.")
		#expect(CoverageGapStrings.sideNotTestableSentence(side: .right) == "So Wireloom can’t tell whether the Right covered this story less than your other sources.")
		#expect(CoverageGapStrings.tooEarlySentence(holdHours: 12, ageHours: 5) == "Wireloom waits 12 hours after the first report before calling a gap. This story is 5 hours old.")
		#expect(CoverageGapStrings.statusCapsule(strength: .strong, hasSecondarySide: false) == "Strong Gap")
		#expect(CoverageGapStrings.statusCapsule(strength: .strong, hasSecondarySide: true) == "Strong Gap · 2 leans")
		#expect(CoverageGapStrings.sourcesThatHaventTitle(side: .center) == "Your Center Sources That Haven’t")
		#expect(CoverageGapStrings.expectedCaption(2) == "about 2 expected if coverage matched your mix of sources")
		#expect(CoverageGapStrings.unlabelledNote(3) == "+ 3 sources with no lean label")
	}

	@Test func sourcesChartVoiceOver() {
		let rows: [(side: CoverageGapSide, covering: Int, active: Int)] = [(.left, 5, 6), (.center, 0, 3), (.right, 4, 5)]
		let text = CoverageGapStrings.sourcesChartAccessibility(rows: rows, gapSide: .center, expected: 2)
		#expect(text == "Your sources. Left: 5 of 6 covered it. Center: 0 of 3; about 2 would be expected if coverage matched your mix of sources. Right: 4 of 5.")
	}

	// MARK: - Locked screen and Your Feeds by Side

	@Test func lockedStatusSentences() {
		let oneSide = CoverageGapFeedMix(countsBySide: [.left: 5], unlabelledCount: 0)
		#expect(CoverageGapStrings.lockedStatus(for: oneSide) == "You follow 5 Left sources and no Center or Right sources.")
		let oneShort = CoverageGapFeedMix(countsBySide: [.left: 6, .right: 1], unlabelledCount: 0)
		#expect(CoverageGapStrings.lockedStatus(for: oneShort) == "You follow 6 Left sources and 1 Right source.")
		let withUnlabelled = CoverageGapFeedMix(countsBySide: [.left: 6, .right: 1], unlabelledCount: 9)
		#expect(CoverageGapStrings.lockedStatus(for: withUnlabelled) == "You follow 6 Left sources and 1 Right source. 9 of your feeds have no label yet. Labelling them may be all that’s needed.")
		let noLabels = CoverageGapFeedMix(countsBySide: [:], unlabelledCount: 14)
		#expect(CoverageGapStrings.lockedStatus(for: noLabels) == "None of your 14 feeds has a lean label yet.")
	}

	@Test func feedsBySide() {
		let mix = CoverageGapFeedMix(countsBySide: [.left: 6, .center: 2, .right: 5], unlabelledCount: 3)
		#expect(CoverageGapStrings.feedsBySideSentence(for: mix) == "You follow 6 Left, 2 Center and 5 Right sources with labels, and 3 without.")
		let leftOnly = CoverageGapFeedMix(countsBySide: [.left: 5], unlabelledCount: 0)
		#expect(CoverageGapStrings.feedsChartAccessibility(for: leftOnly) == "Your feeds. Left: 5. Center: none; 2 needed to compare. Right: none; 2 needed. No label: 0.")
		#expect(CoverageGapStrings.lockedTitle == "Coverage Gaps Needs Two Leans to Compare")
	}

	// MARK: - Language

	@Test func distinctiveItemWithCounts() {
		let item = DistinctiveItem(text: "workers", term: "worker", kind: .word, side: .left, sourceCount: 5, sideSourceCount: 6, otherSide: .right, otherSourceCount: 0, otherSideSourceCount: 2, zScore: 2.5)
		#expect(CoverageGapStrings.distinctiveItemText(item) == "workers · 5 of 6 Left, 0 of 2 Right")
		#expect(CoverageGapStrings.noHeadlinesText(side: .center, active: 3) == "None of your 3 Center sources")
	}

	// MARK: - Settings

	@Test func sensitivityExplanations() {
		#expect(CoverageGapSensitivity.low.explanation == "Lists strong gaps only: stories your sources from one lean covered far less than your other sources did.")
		#expect(CoverageGapSensitivity.standard.explanation == "Lists clear and strong gaps.")
		#expect(CoverageGapSensitivity.high.explanation == "Also lists slight gaps, some of which can be chance.")
		#expect(CoverageGapSensitivity.standard.minimumListedStrength == .clear)
	}
}
