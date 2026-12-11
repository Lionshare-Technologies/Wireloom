//
//  StoryModelTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

@Suite struct StoryModelTests {

	@Test func memberLanguageIsReducedToPrimarySubtag() {
		#expect(makeMember("a", feed: "f", title: "t", language: "en-US", hours: 0).language == "en")
		#expect(makeMember("a", feed: "f", title: "t", language: "PT_br", hours: 0).language == "pt")
		#expect(makeMember("a", feed: "f", title: "t", language: "fr", hours: 0).language == "fr")
		#expect(makeMember("a", feed: "f", title: "t", language: "", hours: 0).language == nil)
		#expect(makeMember("a", feed: "f", title: "t", language: nil, hours: 0).language == nil)
	}

	@Test func memberIdentity() {
		let member = makeMember("article-1", feed: "feed-1", title: "t", hours: 0, account: "account-1")
		#expect(member.id == ArticleKey(accountID: "account-1", articleID: "article-1"))
	}

	@Test func articleKeysOrderByAccountThenArticle() {
		#expect(ArticleKey(accountID: "a", articleID: "z") < ArticleKey(accountID: "b", articleID: "a"))
		#expect(ArticleKey(accountID: "a", articleID: "1") < ArticleKey(accountID: "a", articleID: "2"))
		#expect(!(ArticleKey(accountID: "a", articleID: "1") < ArticleKey(accountID: "a", articleID: "1")))
	}

	@Test func storyNeedsAtLeastOneMember() {
		#expect(Story(id: "empty", members: []) == nil)
	}

	@Test func storyOrdersMembersByDateThenKey() throws {
		let late = makeMember("late", feed: "f1", title: "t", hours: 5)
		let earlyB = makeMember("b", feed: "f2", title: "t", hours: 1)
		let earlyA = makeMember("a", feed: "f3", title: "t", hours: 1)
		let story = try #require(Story(id: "s", members: [late, earlyB, earlyA]))
		#expect(story.members.map(\.articleID) == ["a", "b", "late"])
		#expect(story.leadMember.articleID == "a")
		#expect(story.startDate == earlyA.date)
		#expect(story.endDate == late.date)
	}

	@Test func storySourcesAreDistinctFeeds() throws {
		let story = try #require(Story(id: "s", members: [
			makeMember("1", feed: "f1", title: "t", hours: 0),
			makeMember("2", feed: "f1", title: "t", hours: 1),
			makeMember("3", feed: "f2", title: "t", hours: 2)
		]))
		#expect(story.feedIDs == ["f1", "f2"])
		#expect(story.sourceCount == 2)
		#expect(story.contains(key("2")))
		#expect(!story.contains(key("4")))
	}

	@Test func coverageCountsEachPositionAndUnlabelled() {
		let labels: [LeanLabel?] = [
			LeanLabel(axisID: "political-5", positionID: "left"),
			LeanLabel(axisID: "political-5", positionID: "lean-left"),
			LeanLabel(axisID: "political-5", positionID: "lean-left"),
			LeanLabel(axisID: "political-5", positionID: "right"),
			LeanLabel(axisID: "political-5", positionID: "not-a-position"),
			LeanLabel(axisID: "other-axis", positionID: "left"),
			nil
		]
		let coverage = CoverageDistribution(axis: .political5, sourceLabels: labels)
		#expect(coverage.axisID == "political-5")
		#expect(coverage.count(forPositionID: "left") == 1)
		#expect(coverage.count(forPositionID: "lean-left") == 2)
		#expect(coverage.count(forPositionID: "center") == 0)
		#expect(coverage.count(forPositionID: "lean-right") == 0)
		#expect(coverage.count(forPositionID: "right") == 1)
		#expect(coverage.countsByPositionID.count == 5)
		#expect(coverage.count(for: .left) == 3)
		#expect(coverage.count(for: .center) == 0)
		#expect(coverage.count(for: .right) == 1)
		#expect(coverage.unlabelledCount == 3)
		#expect(coverage.labelledCount == 4)
		#expect(coverage.totalCount == 7)
	}

	@Test func emptyCoverage() {
		let coverage = CoverageDistribution(axis: .political5, sourceLabels: [])
		#expect(coverage.labelledCount == 0)
		#expect(coverage.unlabelledCount == 0)
		#expect(coverage.totalCount == 0)
		#expect(coverage.count(for: .right) == 0)
	}

	@Test func storyCoverageCountsEachFeedOnce() throws {
		let story = try #require(Story(id: "s", members: [
			makeMember("1", feed: "left-feed", title: "t", hours: 0),
			makeMember("2", feed: "left-feed", title: "t", hours: 1),
			makeMember("3", feed: "center-feed", title: "t", hours: 2),
			makeMember("4", feed: "unlabelled-feed", title: "t", hours: 3)
		]))
		let labels = politicalLabels(["left-feed": "left", "center-feed": "center", "other-feed": "right"])
		let coverage = story.coverage(on: .political5, labels: labels)
		#expect(coverage.count(forPositionID: "left") == 1)
		#expect(coverage.count(forPositionID: "center") == 1)
		#expect(coverage.count(forPositionID: "right") == 0)
		#expect(coverage.unlabelledCount == 1)
		#expect(coverage.totalCount == 3)
	}
}
