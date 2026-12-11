//
//  CoverageGapTests.swift
//  StoryKitTests
//
//  The coverage gap rule (Technotes/CoverageGapsDesign.md section 3),
//  including every worked example of section 3.4.
//

import Foundation
import Testing
import StoryKit

@Suite struct CoverageGapTests {

	let standard = CoverageGapDetector()
	let high = CoverageGapDetector(configuration: CoverageGapConfiguration(minimumListedStrength: .slight))
	let low = CoverageGapDetector(configuration: CoverageGapConfiguration(minimumListedStrength: .strong))

	// MARK: - Helpers

	func counts(_ left: Int, _ center: Int, _ right: Int) -> [LeanSide: Int] {
		[.left: left, .center: center, .right: right]
	}

	func sideTest(_ tests: [CoverageSideTest], _ side: LeanSide) -> CoverageSideTest? {
		tests.first { $0.side == side }
	}

	func primary(_ judgement: CoverageGapJudgement) -> CoverageSideTest? {
		if case .gap(let primaryTest, _) = judgement {
			return primaryTest
		}
		return nil
	}

	func secondary(_ judgement: CoverageGapJudgement) -> CoverageSideTest? {
		if case .gap(_, let secondaryTest) = judgement {
			return secondaryTest
		}
		return nil
	}

	func pValue(_ tests: [CoverageSideTest], _ side: LeanSide) -> Double {
		sideTest(tests, side)?.pValue ?? -1.0
	}

	// MARK: - Hypergeometric tail

	@Test func hypergeometricTailMatchesExactValues() {
		// C(7,5) / C(12,5) = 21 / 792.
		let value = hypergeometricLowerTail(population: 12, successes: 5, draws: 5, observed: 0)
		#expect(abs(value - 21.0 / 792.0) < 1e-12)
		// The whole support sums to 1.
		#expect(hypergeometricLowerTail(population: 12, successes: 5, draws: 5, observed: 5) == 1.0)
		// Draws that must include successes.
		#expect(hypergeometricLowerTail(population: 6, successes: 5, draws: 3, observed: 1) == 0.0)
		// Invalid counts.
		#expect(hypergeometricLowerTail(population: 3, successes: 5, draws: 1, observed: 0) == 1.0)
	}

	@Test func hypergeometricTailDoesNotOverflow() {
		let value = hypergeometricLowerTail(population: 2_000, successes: 1_000, draws: 1_000, observed: 500)
		#expect(value.isFinite)
		#expect(value > 0.51 && value < 0.53)
	}

	// MARK: - Strength

	@Test func strengthThresholds() {
		#expect(CoverageGapStrength.strength(forPValue: 0.05) == .strong)
		#expect(CoverageGapStrength.strength(forPValue: 0.050_01) == .clear)
		#expect(CoverageGapStrength.strength(forPValue: 0.15) == .clear)
		#expect(CoverageGapStrength.strength(forPValue: 0.150_01) == .slight)
		#expect(CoverageGapStrength.strength(forPValue: 0.30) == .slight)
		#expect(CoverageGapStrength.strength(forPValue: 0.300_01) == nil)
	}

	@Test func defaultsAndSensitivity() {
		let configuration = CoverageGapConfiguration.standard
		#expect(configuration.minimumLabelledCoverage == 3)
		#expect(configuration.minimumSourcesOnSide == 2)
		#expect(configuration.holdInterval == 12 * 60 * 60)
		#expect(configuration.closedGapRetention == 24 * 60 * 60)
		#expect(configuration.maximumRateRatio == 0.5)
		#expect(configuration.includesClosedGaps)
		#expect(configuration.listedStrengths == [.clear, .strong])
		#expect(high.configuration.listedStrengths == [.slight, .clear, .strong])
		#expect(low.configuration.listedStrengths == [.strong])
	}

	// MARK: - Worked examples (3.4)

	@Test func example1() throws {
		let tests = standard.sideTests(activeCounts: counts(5, 2, 5), coveringCounts: counts(4, 1, 0))
		#expect(abs(pValue(tests, .right) - 0.027) < 0.001)
		let judgement = standard.judgement(for: tests)
		let gapTest = try #require(primary(judgement))
		#expect(gapTest.side == .right)
		#expect(gapTest.strength == .strong)
		#expect(gapTest.coveringSourceCount == 0)
		#expect(gapTest.activeSourceCount == 5)
		#expect(gapTest.roundedExpectedCoveringCount == 2)
		#expect(secondary(judgement) == nil)
		// Listed at every sensitivity.
		#expect(primary(low.judgement(for: tests))?.side == .right)
	}

	@Test func example2() {
		let tests = standard.sideTests(activeCounts: counts(8, 2, 2), coveringCounts: counts(4, 0, 0))
		#expect(abs(pValue(tests, .center) - 0.42) < 0.005)
		#expect(abs(pValue(tests, .right) - 0.42) < 0.005)
		#expect(standard.judgement(for: tests) == .noGap)
		#expect(high.judgement(for: tests) == .noGap)
	}

	@Test func example3() {
		let tests = standard.sideTests(activeCounts: counts(8, 3, 1), coveringCounts: counts(5, 1, 0))
		#expect(sideTest(tests, .right)?.isTestable == false)
		#expect(sideTest(tests, .center)?.passesEffectSizeGuard == false)
		#expect(standard.judgement(for: tests) == .noGap)
		#expect(high.judgement(for: tests) == .noGap)
	}

	@Test func example4() {
		let tests = standard.sideTests(activeCounts: counts(9, 3, 0), coveringCounts: counts(4, 0, 0))
		#expect(sideTest(tests, .right)?.isTestable == false)
		#expect(abs(pValue(tests, .center) - 0.25) < 0.005)
		#expect(standard.judgement(for: tests) == .noGap)
		let gapTest = primary(high.judgement(for: tests))
		#expect(gapTest?.side == .center)
		#expect(gapTest?.strength == .slight)
		#expect(gapTest?.activeSourceCount == 3)
		// 9 Left and 3 Center feeds pass the lock.
		#expect(CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: counts(9, 3, 0)))
	}

	@Test func example5() {
		let tests = standard.sideTests(activeCounts: counts(5, 2, 5), coveringCounts: counts(5, 1, 1))
		#expect(abs(pValue(tests, .right) - 0.045) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .right)
		#expect(gapTest?.strength == .strong)
		#expect(gapTest?.coveringSourceCount == 1)
	}

	@Test func example6() {
		let judgement = standard.judgement(activeCounts: counts(5, 2, 5), coveringCounts: counts(2, 0, 0))
		#expect(judgement == .notJudged(labelledCoveringCount: 2))
	}

	@Test func example7() {
		let tests = standard.sideTests(activeCounts: counts(5, 2, 5), coveringCounts: counts(3, 0, 0))
		#expect(abs(pValue(tests, .right) - 0.16) < 0.005)
		#expect(abs(pValue(tests, .center) - 0.55) < 0.005)
		#expect(standard.judgement(for: tests) == .noGap)
		let gapTest = primary(high.judgement(for: tests))
		#expect(gapTest?.side == .right)
		#expect(gapTest?.strength == .slight)
	}

	@Test func example8() {
		let tests = standard.sideTests(activeCounts: counts(20, 10, 20), coveringCounts: counts(10, 4, 2))
		#expect(abs(pValue(tests, .right) - 0.006) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .right)
		#expect(gapTest?.strength == .strong)
		#expect(gapTest?.coveringSourceCount == 2)
		#expect(gapTest?.activeSourceCount == 20)
	}

	@Test func example9AndPortStory() {
		let tests = standard.sideTests(activeCounts: counts(7, 2, 8), coveringCounts: counts(6, 1, 2))
		#expect(abs(pValue(tests, .right) - 0.044) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .right)
		#expect(gapTest?.strength == .strong)
		#expect(gapTest?.coveringSourceCount == 2)
		#expect(gapTest?.activeSourceCount == 8)
	}

	@Test func example10() throws {
		// 3 Left and 4 unlabelled sources: unlabelled sources are left out of the test, and counted.
		let scenario = try Scenario(sources: (5, 2, 5), covered: (3, 0, 0), unlabelledCovering: 4)
		let assessment = high.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.unlabelledCoveringCount == 4)
		#expect(assessment.labelledCoveringCount == 3)
		let gap = try #require(assessment.gap)
		#expect(gap.side == .right)
		#expect(gap.strength == .slight)
		#expect(abs((gap.primary.test.pValue ?? 1.0) - 0.16) < 0.005)
		let standardAssessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(standardAssessment.outcome == .noGap)
	}

	@Test func example11() {
		let tests = standard.sideTests(activeCounts: counts(8, 3, 1), coveringCounts: counts(8, 3, 0))
		#expect(sideTest(tests, .right)?.isTestable == false)
		#expect(standard.judgement(for: tests) == .noGap)
		#expect(high.judgement(for: tests) == .noGap)
	}

	@Test func exampleC1() {
		let tests = standard.sideTests(activeCounts: counts(6, 3, 5), coveringCounts: counts(5, 0, 4))
		#expect(abs(pValue(tests, .center) - 0.027) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .center)
		#expect(gapTest?.strength == .strong)
		#expect(gapTest?.activeSourceCount == 3)
		#expect(gapTest?.roundedExpectedCoveringCount == 2)
		#expect(gapTest?.restCoveringSourceCount == 9)
		#expect(gapTest?.restActiveSourceCount == 11)
	}

	@Test func exampleC2() {
		let tests = standard.sideTests(activeCounts: counts(5, 3, 5), coveringCounts: counts(4, 0, 3))
		#expect(abs(pValue(tests, .center) - 0.070) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .center)
		#expect(gapTest?.strength == .clear)
		#expect(primary(low.judgement(for: tests)) == nil)
	}

	@Test func exampleC3() {
		let tests = standard.sideTests(activeCounts: counts(4, 2, 4), coveringCounts: counts(3, 0, 3))
		#expect(abs(pValue(tests, .center) - 0.13) < 0.005)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .center)
		#expect(gapTest?.strength == .clear)
		#expect(gapTest?.activeSourceCount == 2)
	}

	@Test func exampleTTwoSides() {
		let tests = standard.sideTests(activeCounts: counts(6, 3, 5), coveringCounts: counts(5, 0, 0))
		#expect(abs(pValue(tests, .right) - 0.063) < 0.001)
		#expect(abs(pValue(tests, .center) - 0.23) < 0.005)

		let standardJudgement = standard.judgement(for: tests)
		#expect(primary(standardJudgement)?.side == .right)
		#expect(primary(standardJudgement)?.strength == .clear)
		#expect(secondary(standardJudgement) == nil)

		let highJudgement = high.judgement(for: tests)
		#expect(primary(highJudgement)?.side == .right)
		#expect(secondary(highJudgement)?.side == .center)
		#expect(secondary(highJudgement)?.strength == .slight)
	}

	@Test func mockupStoryA() {
		let tests = standard.sideTests(activeCounts: counts(6, 2, 5), coveringCounts: counts(4, 1, 0))
		#expect(abs(pValue(tests, .right) - 0.044) < 0.001)
		let gapTest = primary(standard.judgement(for: tests))
		#expect(gapTest?.side == .right)
		#expect(gapTest?.strength == .strong)
		#expect(gapTest?.roundedExpectedCoveringCount == 2)
	}

	// MARK: - Testability

	@Test func sideNeedsTwoSourcesAndTwoElsewhere() {
		let tests = standard.sideTests(activeCounts: counts(1, 0, 2), coveringCounts: counts(1, 0, 2))
		#expect(sideTest(tests, .left)?.isTestable == false)
		#expect(sideTest(tests, .right)?.isTestable == false)
		#expect(standard.judgement(for: tests) == .noTestableSide)
		let edge = standard.sideTests(activeCounts: counts(2, 0, 2), coveringCounts: counts(2, 0, 1))
		#expect(sideTest(edge, .left)?.isTestable == true)
		#expect(sideTest(edge, .center)?.isTestable == false)
	}

	// MARK: - Stories over time

	@Test func tooEarlyDuringTheHold() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0))
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 5))
		#expect(assessment.outcome == .tooEarly(until: scenario.date(hours: 12)))
		#expect(assessment.coverage(on: .right)?.activeSourceCount == 5)

		let judged = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 12))
		#expect(judged.openGap?.side == .right)
		#expect(judged.openGap?.primary.notCoveringSourceIDs.count == 5)
	}

	@Test func tooFewLabelledSources() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (2, 0, 0), unlabelledCovering: 3)
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.outcome == .tooFewLabelledSources(labelled: 2, unlabelled: 3))
	}

	@Test func dormantSourcesAreNotExpected() throws {
		// Two of the five Right sources last published three days before the story.
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), dormantRight: 2)
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		let right = try #require(assessment.coverage(on: .right))
		#expect(right.activeSourceCount == 3)
		#expect(!right.activeSourceIDs.contains("right-0"))
		#expect(!right.activeSourceIDs.contains("right-1"))
	}

	@Test func sourcesPublishingInTheLeadInAreActive() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), activityHours: -20)
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.activeLabelledCount == 12)
		let early = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), activityHours: -30)
		let earlyAssessment = standard.assess(story: early.story, axis: .political5, labels: early.labels, activity: early.activity, now: early.date(hours: 20))
		// Only the five covering sources are active.
		#expect(earlyAssessment.activeLabelledCount == 5)
	}

	@Test func closedGapIsKeptForADay() throws {
		// Example 1, then two Right sources cover the story 30 and 31 hours in.
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), lateRightHours: [30, 31])
		let atForty = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 40))
		let gap = try #require(atForty.gap)
		#expect(gap.isClosed)
		#expect(atForty.openGap == nil)
		#expect(gap.side == .right)
		#expect(gap.closedAt == scenario.date(hours: 31))
		#expect(gap.strength == .clear)
		#expect(gap.primary.coveringSourceCount == 2)
		#expect(gap.primary.activeSourceCount == 5)
		#expect(gap.primary.firstReportDate == scenario.date(hours: 30))

		let atFiftySix = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 56))
		#expect(atFiftySix.outcome == .noGap)

		let withoutClosed = CoverageGapDetector(configuration: CoverageGapConfiguration(includesClosedGaps: false))
		let hidden = withoutClosed.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 40))
		#expect(hidden.outcome == .noGap)
	}

	@Test func openGapAfterOneLateSource() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), lateRightHours: [30])
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 40))
		let gap = try #require(assessment.openGap)
		#expect(gap.side == .right)
		#expect(gap.strength == .clear)
		#expect(gap.primary.coveringSourceCount == 1)
	}

	@Test func membersAfterTheWindowDoNotCount() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), lateRightHours: [80, 81])
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 90))
		#expect(assessment.openGap?.primary.coveringSourceCount == 0)
		#expect(assessment.observationEnd == scenario.date(hours: 72))
	}

	@Test func feedsCountOnceEvenWithSeveralArticles() throws {
		let scenario = try Scenario(sources: (5, 2, 5), covered: (4, 1, 0), extraArticlesPerCoveringSource: 2)
		let assessment = standard.assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.labelledCoveringCount == 5)
		#expect(assessment.openGap?.strength == .strong)
	}
}

// MARK: - Scenario

/// A story with labelled sources on each side, where the given numbers on
/// each side cover it in its first hours, and every labelled source
/// published shortly before it.
struct Scenario {

	enum ScenarioError: Error {
		case noMembers
	}

	let story: Story
	let labels: [String: LeanLabel]
	let activity: SourceActivityIndex

	init(sources: (Int, Int, Int), covered: (Int, Int, Int), unlabelledCovering: Int = 0, dormantRight: Int = 0, activityHours: Double = -2, lateRightHours: [Double] = [], extraArticlesPerCoveringSource: Int = 0) throws {
		var positionsByFeed = [String: String]()
		var activityDates = [String: [Date]]()
		var members = [StoryMember]()
		var articleNumber = 0
		var coverHour = 0.0

		let sides: [(name: String, positions: [String], count: Int, covering: Int)] = [
			("left", ["left", "lean-left"], sources.0, covered.0),
			("center", ["center"], sources.1, covered.1),
			("right", ["right", "lean-right"], sources.2, covered.2)
		]
		for side in sides {
			for index in 0..<side.count {
				let feedID = "\(side.name)-\(index)"
				positionsByFeed[feedID] = side.positions[index % side.positions.count]
				let isDormant = side.name == "right" && index < dormantRight
				let hours = isDormant ? -72.0 : activityHours
				activityDates[feedID] = [referenceDate.addingTimeInterval(hours * 60 * 60)]
				if index < side.covering {
					for _ in 0...extraArticlesPerCoveringSource {
						articleNumber += 1
						members.append(makeMember("a\(articleNumber)", feed: feedID, title: "Story", hours: coverHour))
						coverHour += 0.25
					}
				}
			}
		}
		// Late Right coverage, from the Right sources that had not covered it.
		for (offset, hours) in lateRightHours.enumerated() {
			let feedID = "right-\(sources.2 - 1 - offset)"
			articleNumber += 1
			members.append(makeMember("a\(articleNumber)", feed: feedID, title: "Story", hours: hours))
		}
		for index in 0..<unlabelledCovering {
			articleNumber += 1
			members.append(makeMember("a\(articleNumber)", feed: "unlabelled-\(index)", title: "Story", hours: coverHour))
			coverHour += 0.25
		}

		for member in members {
			activityDates[member.feedID, default: []].append(member.date)
		}
		guard let story = Story(id: "story", members: members) else {
			throw ScenarioError.noMembers
		}
		self.story = story
		self.labels = politicalLabels(positionsByFeed)
		self.activity = SourceActivityIndex(datesBySourceID: activityDates)
	}

	func date(hours: Double) -> Date {
		referenceDate.addingTimeInterval(hours * 60 * 60)
	}
}
