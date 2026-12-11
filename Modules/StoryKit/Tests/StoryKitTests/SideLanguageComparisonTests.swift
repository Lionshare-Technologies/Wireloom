//
//  SideLanguageComparisonTests.swift
//  StoryKitTests
//
//  Comparing wording without AI (Technotes/CoverageGapsDesign.md 9.2).
//

import Foundation
import Testing
import StoryKit

@Suite struct SideLanguageComparisonTests {

	let comparator = SideLanguageComparator()

	/// 200 background documents: 40 use the story's main words, 160 do not.
	var prior: LanguagePrior {
		var members = [StoryMember]()
		for index in 0..<40 {
			members.append(makeMember("p\(index)", feed: "background", title: "workers port shipping union strike", hours: -100))
		}
		for index in 40..<200 {
			members.append(makeMember("p\(index)", feed: "background", title: "weather forecast rain", hours: -100))
		}
		return LanguagePrior(members: members)
	}

	func portStory(leftSources: Int = 3, rightSources: Int = 3) throws -> Story {
		var members = [StoryMember]()
		for index in 0..<leftSources {
			members.append(makeMember("l\(index)", feed: "left-\(index)", title: "Workers strike at port", lead: "Union workers walked out over pay.", hours: Double(index)))
		}
		for index in 0..<rightSources {
			members.append(makeMember("r\(index)", feed: "right-\(index)", title: "Port shutdown hits shipping", lead: "Shipping delays grow as port closes.", hours: Double(index) + 0.5))
		}
		return try #require(Story(id: "port", members: members))
	}

	var portLabels: [String: LeanLabel] {
		var positions = [String: String]()
		for index in 0..<3 {
			positions["left-\(index)"] = "left"
			positions["right-\(index)"] = "right"
		}
		return politicalLabels(positions)
	}

	@Test func priorUsesDocumentFrequencies() {
		let background = prior
		#expect(background.documentCount == 200)
		#expect(background.documentFrequency(of: "worker") == 40)
		#expect(background.documentFrequency(of: "weather") == 160)
		#expect(background.documentFrequency(of: "delay") == 0)
	}

	@Test func findsWordsEachSideUses() throws {
		let story = try portStory()
		let comparison = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		#expect(comparison.outcome == .compared(first: .left, second: .right))
		#expect(comparison.comparedSides == [.left, .right])

		let leftWords = comparison.words(on: .left)
		#expect(leftWords.map(\.text) == ["workers", "strike"])
		let workers = try #require(leftWords.first)
		#expect(workers.sourceCount == 3)
		#expect(workers.sideSourceCount == 3)
		#expect(workers.otherSide == .right)
		#expect(workers.otherSourceCount == 0)
		#expect(workers.otherSideSourceCount == 3)
		#expect(workers.zScore >= 1.96)

		#expect(comparison.words(on: .right).map(\.text) == ["shipping"])
		#expect(comparison.words(on: .center).isEmpty)
		#expect(comparison.names(on: .left).isEmpty)
	}

	@Test func comparisonIsDeterministic() throws {
		let story = try portStory()
		let first = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		let second = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		#expect(first == second)
	}

	@Test func headlinesBySide() throws {
		let story = try portStory()
		let comparison = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		#expect(comparison.headlines(on: .left).map(\.title) == ["Workers strike at port", "Workers strike at port", "Workers strike at port"])
		#expect(comparison.headlines(on: .right).count == 3)
		#expect(comparison.headlines(on: .center).isEmpty)
		#expect(comparison.sourceCountsBySide[.left] == 3)
		#expect(comparison.sourceCountsBySide[.center] == 0)
	}

	@Test func tooFewArticles() throws {
		let story = try portStory(leftSources: 3, rightSources: 1)
		let comparison = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		#expect(comparison.outcome == .tooFewArticles)
		#expect(comparison.wordsBySide.isEmpty)
		// Headlines are still shown.
		#expect(comparison.headlines(on: .right).count == 1)
	}

	@Test func itemNeedsTwoSourcesOfItsSide() throws {
		// One Left source uses "workers" many times; the others do not.
		var members = [StoryMember]()
		members.append(makeMember("l0", feed: "left-0", title: "Workers workers workers strike", lead: "Workers workers workers workers.", hours: 0))
		members.append(makeMember("l1", feed: "left-1", title: "Port news", lead: "Port news today.", hours: 1))
		members.append(makeMember("r0", feed: "right-0", title: "Port shutdown", lead: "Port closes.", hours: 2))
		members.append(makeMember("r1", feed: "right-1", title: "Port shutdown", lead: "Port closes.", hours: 3))
		let story = try #require(Story(id: "s", members: members))
		let comparison = comparator.compare(story: story, axis: .political5, labels: portLabels, assessment: nil, prior: prior)
		#expect(!comparison.words(on: .left).contains { $0.term == "worker" })
	}

	@Test func centerGapComparesLeftWithRight() throws {
		// Example C1: no Center source covered it, so Left is compared with Right.
		let scenario = try Scenario(sources: (6, 3, 5), covered: (5, 0, 4))
		let assessment = CoverageGapDetector().assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.openGap?.side == .center)
		let comparison = comparator.compare(story: scenario.story, axis: .political5, labels: scenario.labels, assessment: assessment, prior: .empty)
		#expect(comparison.outcome == .compared(first: .left, second: .right))
	}

	@Test func gapSideIsComparedWithTheHighestRateSide() throws {
		// Example 8: 2 of 20 Right; Left 10 of 20 has a higher rate than Center 4 of 10.
		let scenario = try Scenario(sources: (20, 10, 20), covered: (10, 4, 2))
		let assessment = CoverageGapDetector().assess(story: scenario.story, axis: .political5, labels: scenario.labels, activity: scenario.activity, now: scenario.date(hours: 20))
		#expect(assessment.openGap?.side == .right)
		let comparison = comparator.compare(story: scenario.story, axis: .political5, labels: scenario.labels, assessment: assessment, prior: .empty)
		#expect(comparison.outcome == .compared(first: .right, second: .left))
	}

	@Test func normalizerMatchesTheTokenizer() {
		#expect(StoryTextNormalizer.term(for: "Workers") == "worker")
		#expect(StoryTextNormalizer.term(for: "ECB") == "ecb")
		#expect(StoryTextNormalizer.term(for: "the") == nil)
		#expect(StoryTextNormalizer.term(for: "a") == nil)
	}

	@Test func zScoreIsAntisymmetric() throws {
		let forward = try #require(SideLanguageComparator.logOddsZScore(firstCount: 9, firstTotal: 30, secondCount: 0, secondTotal: 39, alpha: 2.0, alphaTotal: 5.0))
		let backward = try #require(SideLanguageComparator.logOddsZScore(firstCount: 0, firstTotal: 39, secondCount: 9, secondTotal: 30, alpha: 2.0, alphaTotal: 5.0))
		#expect(abs(forward + backward) < 1e-12)
		#expect(forward > 0)
	}
}
