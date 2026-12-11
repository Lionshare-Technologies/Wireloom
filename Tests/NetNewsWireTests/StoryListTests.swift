//
//  StoryListTests.swift
//  NetNewsWireTests
//
//  Tests for the Stories and Coverage Gaps lists: which of a story’s
//  articles lends its image to the row, what choosing a source in the
//  Coverage section does, and which article the article commands act on.
//

import Foundation
import Testing
import Articles
import StoryKit

@testable import NetNewsWire

@MainActor struct StoryListTests {

	// MARK: - Row Image

	@Test func otherArticlesAreTriedMostRecentFirst() throws {
		let story = try #require(makeStory(hours: ["a": 1, "b": 3, "c": 2, "row": 4]))

		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: key("row"), activeAccountIDs: ["account1"])

		#expect(keys == [key("b"), key("c"), key("a")])
	}

	@Test func rowArticleIsNeverItsOwnFallback() throws {
		// The row’s article is usually the most recent, but need not be.
		let story = try #require(makeStory(hours: ["a": 1, "row": 2, "c": 3]))

		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: key("row"), activeAccountIDs: ["account1"])

		#expect(keys == [key("c"), key("a")])
	}

	@Test func articlesInInactiveAccountsAreLeftOut() throws {
		let members = [
			makeMember("a", accountID: "account1", hours: 1),
			makeMember("b", accountID: "account2", hours: 2),
			makeMember("row", accountID: "account1", hours: 3)
		]
		let story = try #require(Story(id: "story", members: members))

		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: key("row"), activeAccountIDs: ["account1"])

		#expect(keys == [key("a")])
	}

	@Test func sameArticleIDInAnotherAccountIsADifferentArticle() throws {
		let members = [
			makeMember("row", accountID: "account2", hours: 1),
			makeMember("row", accountID: "account1", hours: 2)
		]
		let story = try #require(Story(id: "story", members: members))

		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: key("row"), activeAccountIDs: ["account1", "account2"])

		#expect(keys == [ArticleKey(accountID: "account2", articleID: "row")])
	}

	@Test func orderIsStableForArticlesWithTheSameDate() throws {
		let story = try #require(makeStory(hours: ["b": 1, "a": 1, "c": 1, "row": 2]))

		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: key("row"), activeAccountIDs: ["account1"])

		#expect(keys == [key("c"), key("b"), key("a")])
	}

	@Test func firstArticleWithAnImageIsUsedAndLaterOnesAreNotAsked() {
		let imageURLs = ["b": "https://example.com/b.jpg", "c": "https://example.com/c.jpg"]
		var askedArticleIDs = [String]()

		let image = StoryRowImageChoice.firstImage(among: [key("a"), key("b"), key("c")]) { articleKey in
			askedArticleIDs.append(articleKey.articleID)
			return imageURLs[articleKey.articleID]
		}

		#expect(image?.key == key("b"))
		#expect(image?.url == "https://example.com/b.jpg")
		#expect(askedArticleIDs == ["a", "b"])
	}

	@Test func noImageWhenNoArticleHasOne() {
		let imageFromArticlesWithoutImages = StoryRowImageChoice.firstImage(among: [key("a"), key("b")]) { _ in
			nil
		}
		let imageFromNoArticles = StoryRowImageChoice.firstImage(among: []) { _ in
			"https://example.com/a.jpg"
		}

		#expect(imageFromArticlesWithoutImages?.url == nil)
		#expect(imageFromNoArticles?.url == nil)
	}

	// MARK: - Choosing a Source in the Coverage Section

	@Test func inAStoryListAnotherSourceIsShownInTheArticlePane() {
		let result = StorySourceChoice.choice(isStoryList: true, rowKey: key("row"), sourceKey: key("other"))

		#expect(result == .showInArticlePane)
	}

	@Test func inAStoryListTheRowsOwnSourceShowsTheRowArticleAgain() {
		let result = StorySourceChoice.choice(isStoryList: true, rowKey: key("row"), sourceKey: key("row"))

		#expect(result == .showRowArticle)
	}

	@Test func sameArticleIDInAnotherAccountIsAnotherSource() {
		let sourceKey = ArticleKey(accountID: "account2", articleID: "row")
		let result = StorySourceChoice.choice(isStoryList: true, rowKey: key("row"), sourceKey: sourceKey)

		#expect(result == .showInArticlePane)
	}

	@Test func outsideAStoryListTheAppGoesToTheArticle() {
		let choiceForAnotherSource = StorySourceChoice.choice(isStoryList: false, rowKey: key("row"), sourceKey: key("other"))
		let choiceForTheRowsSource = StorySourceChoice.choice(isStoryList: false, rowKey: key("row"), sourceKey: key("row"))

		#expect(choiceForAnotherSource == .goToArticle)
		#expect(choiceForTheRowsSource == .goToArticle)
	}

	@Test func withoutOneSelectedRowTheAppGoesToTheArticle() {
		let result = StorySourceChoice.choice(isStoryList: true, rowKey: nil, sourceKey: key("other"))

		#expect(result == .goToArticle)
	}

	@Test func choiceFromArticles() {
		let rowArticle = makeArticle("row")
		let otherArticle = makeArticle("other")

		#expect(StorySourceChoice.choice(isStoryList: true, rowArticle: rowArticle, sourceArticle: otherArticle) == .showInArticlePane)
		#expect(StorySourceChoice.choice(isStoryList: true, rowArticle: rowArticle, sourceArticle: makeArticle("row")) == .showRowArticle)
		#expect(StorySourceChoice.choice(isStoryList: true, rowArticle: nil, sourceArticle: otherArticle) == .goToArticle)
		#expect(StorySourceChoice.choice(isStoryList: false, rowArticle: rowArticle, sourceArticle: otherArticle) == .goToArticle)
	}

	// MARK: - Which Article the Commands Act On

	@Test func commandsActOnTheSelectionWhenNoOtherSourceIsShown() {
		let noSource: String? = nil

		#expect(ArticleCommandTarget.articles(selected: ["row"], storySource: noSource) == ["row"])
		#expect(ArticleCommandTarget.articles(selected: ["row1", "row2"], storySource: noSource) == ["row1", "row2"])
		#expect(ArticleCommandTarget.articles(selected: [String](), storySource: noSource).isEmpty)
		#expect(ArticleCommandTarget.article(selected: "row", storySource: noSource) == "row")
	}

	@Test func commandsActOnTheSourceShownInTheArticlePane() {
		#expect(ArticleCommandTarget.articles(selected: ["row"], storySource: "source") == ["source"])
		#expect(ArticleCommandTarget.article(selected: "row", storySource: "source") == "source")
	}

	@Test func aSourceIsIgnoredWithoutExactlyOneSelectedRow() {
		let noSelection: String? = nil

		#expect(ArticleCommandTarget.articles(selected: ["row1", "row2"], storySource: "source") == ["row1", "row2"])
		#expect(ArticleCommandTarget.articles(selected: [String](), storySource: "source").isEmpty)
		#expect(ArticleCommandTarget.article(selected: noSelection, storySource: "source") == nil)
	}

	@Test func commandsActOnArticles() {
		let rowArticle = makeArticle("row")
		let sourceArticle = makeArticle("source")
		let noSource: Article? = nil

		#expect(ArticleCommandTarget.articles(selected: [rowArticle], storySource: sourceArticle) == [sourceArticle])
		#expect(ArticleCommandTarget.article(selected: rowArticle, storySource: noSource) == rowArticle)
	}
}

// MARK: - Helpers

private let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)

private func key(_ articleID: String) -> ArticleKey {
	ArticleKey(accountID: "account1", articleID: articleID)
}

private func makeMember(_ articleID: String, accountID: String = "account1", hours: Double) -> StoryMember {
	StoryMember(accountID: accountID, articleID: articleID, feedID: "feed-\(articleID)", title: "Title \(articleID)", leadText: "", language: "en", date: referenceDate.addingTimeInterval(hours * 3600))
}

/// A story of articles in `account1`, each published the given number of hours after the reference date.
private func makeStory(hours: [String: Double]) -> Story? {
	let members = hours.map { makeMember($0.key, hours: $0.value) }
	return Story(id: "story", members: members)
}

@MainActor private func makeArticle(_ articleID: String) -> Article {
	let status = ArticleStatus(articleID: articleID, read: false, starred: false, dateArrived: referenceDate)
	return Article(accountID: "account1", articleID: articleID, feedID: "feed1", uniqueID: articleID, title: "Title \(articleID)", contentHTML: nil, contentText: nil, markdown: nil, url: nil, externalURL: nil, summary: nil, imageURL: nil, thumbnailURL: nil, datePublished: referenceDate, dateModified: nil, authors: nil, attachments: nil, status: status)
}
