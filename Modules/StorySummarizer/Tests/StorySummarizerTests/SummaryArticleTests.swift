//
//  SummaryArticleTests.swift
//  StorySummarizerTests
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@Suite struct SummaryArticleTests {

	@Test func oneArticlePerSourceInDateOrder() throws {
		let story = try #require(Story(id: "story", members: [
			makeMember("a1", feedID: "https://left.example/feed", title: "First from left", date: hoursBefore(5)),
			makeMember("a2", feedID: "https://right.example/feed", title: "First from right", date: hoursBefore(4)),
			makeMember("a3", feedID: "https://left.example/feed", title: "Second from left", date: hoursBefore(3))
		]))
		let articles = SummaryArticle.articles(
			for: story,
			sourceNames: ["https://left.example/feed": "Left Daily"],
			leanLabels: ["https://left.example/feed": label("left")]
		)

		#expect(articles.map(\.headline) == ["First from left", "First from right"])
		#expect(articles.map(\.sourceName) == ["Left Daily", "right.example"])
		#expect(articles.map(\.leanName) == ["Left", nil])
	}

	@Test func largeStoriesKeepEverySide() throws {
		var members = [StoryMember]()
		for index in 0..<6 {
			members.append(makeMember("left-\(index)", feedID: "left-\(index)", date: hoursBefore(Double(20 - index))))
		}
		members.append(makeMember("right-0", feedID: "right-0", date: hoursBefore(1)))
		members.append(makeMember("none-0", feedID: "none-0", date: hoursBefore(2)))
		let story = try #require(Story(id: "story", members: members))

		var leanLabels = [String: LeanLabel]()
		for index in 0..<6 {
			leanLabels["left-\(index)"] = label("left")
		}
		leanLabels["right-0"] = label("right")

		let articles = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: 4)

		#expect(articles.count == 4)
		#expect(articles.contains { $0.leanName == "Right" })
		#expect(articles.contains { $0.leanName == nil })
		#expect(articles.map(\.date) == articles.map(\.date).sorted())
	}

	@Test func aZeroLimitGivesNoArticles() throws {
		let story = try #require(Story(id: "story", members: [makeMember("a1", feedID: "feed-1")]))
		#expect(SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: [:], limit: 0).isEmpty)
	}

	@Test func articlesKnowTheirMemberAndSide() throws {
		let story = try #require(Story(id: "story", members: [
			makeMember("a1", feedID: "feed-1", date: hoursBefore(2)),
			makeMember("a2", feedID: "feed-2", date: hoursBefore(1))
		]))
		let articles = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: ["feed-1": label("lean-left"), "feed-2": label("center")])

		#expect(articles.map(\.articleKey) == [key("a1"), key("a2")])
		#expect(articles.map(\.side) == [.left, .center])
		#expect(articles.allSatisfy { $0.readStatus == .notRead && $0.bodyText.isEmpty })

		let read = articles[0].withBody("Text.", readStatus: .read)
		#expect(read.bodyText == "Text.")
		#expect(read.readStatus == .read)
		#expect(read.articleKey == key("a1"))
	}

	@Test func labelsOnUnknownAxesHaveNoLeanName() {
		let article = SummaryArticle(sourceName: "Example", leanLabel: LeanLabel(axisID: "custom", positionID: "left"), headline: "", leadText: "", date: referenceDate)
		#expect(article.leanName == nil)
	}
}
