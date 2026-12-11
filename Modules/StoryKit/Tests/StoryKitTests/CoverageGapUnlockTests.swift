//
//  CoverageGapUnlockTests.swift
//  StoryKitTests
//
//  The lock (Technotes/CoverageGapsDesign.md 4.1) and the activity index.
//

import Foundation
import Testing
import StoryKit

@Suite struct CoverageGapUnlockTests {

	@Test func unlockNeedsTwoFeedsOnTwoSides() {
		#expect(CoverageGapUnlockRule.minimumFeedsPerSide == 2)
		#expect(CoverageGapUnlockRule.minimumSides == 2)
		#expect(CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 2, .center: 2]))
		#expect(CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 2, .right: 2]))
		#expect(CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 9, .center: 3, .right: 0]))
		#expect(!CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 5]))
		#expect(!CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 6, .right: 1]))
		#expect(!CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [.left: 1, .center: 1, .right: 1]))
		#expect(!CoverageGapUnlockRule.isUnlocked(labelledFeedCountsBySide: [:]))
	}

	@Test func feedMixCountsSourcesSidesAndUnlabelled() {
		let labels = politicalLabels([
			"a": "left",
			"b": "lean-left",
			"c": "center",
			"d": "right",
			"elsewhere": "right"
		])
		var labelsWithOtherAxis = labels
		labelsWithOtherAxis["e"] = LeanLabel(axisID: "tone", positionID: "calm")
		// A feed in two accounts is one source, so it is in the set once.
		let mix = CoverageGapFeedMix(axis: .political5, labels: labelsWithOtherAxis, sourceIDs: ["a", "b", "c", "d", "e", "f"])
		#expect(mix.count(for: .left) == 2)
		#expect(mix.count(for: .center) == 1)
		#expect(mix.count(for: .right) == 1)
		#expect(mix.count(forPositionID: "lean-left") == 1)
		#expect(mix.unlabelledCount == 2)
		#expect(mix.labelledCount == 4)
		#expect(mix.totalCount == 6)
		#expect(!mix.isUnlocked)
		#expect(mix.sidesBelowMinimum == [.center, .right])
		#expect(mix.feedsNeeded(on: .right) == 1)
		#expect(mix.feedsNeeded(on: .left) == 0)
		#expect(mix.sidesWithFeeds == [.left, .center, .right])
	}

	@Test func droppingBelowTheBarLocks() {
		let sourceIDs: Set<String> = ["a", "b", "c", "d"]
		let unlocked = CoverageGapFeedMix(axis: .political5, labels: politicalLabels(["a": "left", "b": "left", "c": "right", "d": "right"]), sourceIDs: sourceIDs)
		#expect(unlocked.isUnlocked)
		let relabelled = CoverageGapFeedMix(axis: .political5, labels: politicalLabels(["a": "left", "b": "left", "c": "right"]), sourceIDs: sourceIDs)
		#expect(!relabelled.isUnlocked)
		let unsubscribed = CoverageGapFeedMix(axis: .political5, labels: politicalLabels(["a": "left", "b": "left", "c": "right", "d": "right"]), sourceIDs: ["a", "b", "c"])
		#expect(!unsubscribed.isUnlocked)
	}

	@Test func activityIndexFindsDatesInASpan() {
		let dates = [referenceDate.addingTimeInterval(3600), referenceDate, referenceDate.addingTimeInterval(7200)]
		let index = SourceActivityIndex(datesBySourceID: ["feed": dates, "empty": []])
		#expect(index.sourceCount == 1)
		#expect(index.firstDate(of: "feed", onOrAfter: referenceDate.addingTimeInterval(1), onOrBefore: referenceDate.addingTimeInterval(9000)) == referenceDate.addingTimeInterval(3600))
		#expect(index.firstDate(of: "feed", onOrAfter: referenceDate.addingTimeInterval(7201), onOrBefore: referenceDate.addingTimeInterval(9000)) == nil)
		#expect(index.didPublish("feed", from: referenceDate, through: referenceDate))
		#expect(!index.didPublish("other", from: referenceDate, through: referenceDate.addingTimeInterval(9000)))
		#expect(index.latestDate(of: "feed", onOrBefore: referenceDate.addingTimeInterval(5000)) == referenceDate.addingTimeInterval(3600))
		#expect(index.latestDate(of: "feed", onOrBefore: referenceDate.addingTimeInterval(-1)) == nil)
	}

	@Test func activityIndexFromStoriesIncludesSingleSourceStories() throws {
		let single = try #require(Story(id: "single", members: [makeMember("1", feed: "quiet", title: "Alone", hours: 1)]))
		let shared = try #require(Story(id: "shared", members: [makeMember("2", feed: "busy", title: "Shared", hours: 2), makeMember("3", feed: "quiet", title: "Shared", hours: 3)]))
		let index = SourceActivityIndex(stories: [single, shared])
		#expect(index.sourceCount == 2)
		#expect(index.latestDate(of: "quiet", onOrBefore: referenceDate.addingTimeInterval(10 * 3600)) == referenceDate.addingTimeInterval(3 * 3600))
		#expect(index.didPublish("quiet", from: referenceDate, through: referenceDate.addingTimeInterval(3600)))
	}
}
