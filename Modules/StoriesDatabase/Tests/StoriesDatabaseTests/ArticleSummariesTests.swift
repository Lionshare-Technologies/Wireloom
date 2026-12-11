//
//  ArticleSummariesTests.swift
//  StoriesDatabaseTests
//

import Foundation
import Testing
import StoryKit
import StoriesDatabase

@Suite struct ArticleSummariesTests {

	private let database = StoriesDatabase(databasePath: ":memory:")
	private let articleKey = ArticleKey(accountID: "account-1", articleID: "a1")

	private func makeRecord(_ articleKey: ArticleKey, summary: String = "LEAD: The bank raised rates.", status: String = "read") -> ArticleSummaryRecord {
		let details = SummaryRecordDetails(sources: [SummarySourceStatusRecord(articleKey: articleKey, status: status)], wasShortened: true)
		return ArticleSummaryRecord(articleKey: articleKey, providerIdentifier: "anthropic", modelIdentifier: "claude-sonnet-5-5", summary: summary, dateCreated: referenceDate, details: details)
	}

	@Test func anArticleSummaryRoundTrips() async {
		let record = makeRecord(articleKey)
		await database.saveArticleSummary(record)

		let fetched = await database.fetchArticleSummary(for: articleKey)
		#expect(fetched == record)
		#expect(fetched?.formatVersion == StorySummaryRecord.currentFormatVersion)
		#expect(fetched?.details.sources.first?.status == "read")
		#expect(fetched?.details.wasShortened == true)
		#expect(await database.fetchArticleSummary(for: ArticleKey(accountID: "account-1", articleID: "other")) == nil)
	}

	@Test func oneSummaryPerArticle() async {
		await database.saveArticleSummary(makeRecord(articleKey, summary: "LEAD: First."))
		let newer = makeRecord(articleKey, summary: "LEAD: Second.", status: "excerptOnly")
		await database.saveArticleSummary(newer)

		#expect(await database.fetchArticleSummary(for: articleKey) == newer)
		#expect(await database.fetchArticleSummaryKeys() == [articleKey])
	}

	/// Summaries go with their article: when it leaves the stories database
	/// as deleted, or when the app removes it.
	@Test func articleSummariesGoWithTheirArticle() async throws {
		let story = try #require(makeStory("story-1", [makeMember("a1", feedID: "feed-1", title: rateHeadlineA)]))
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		await database.saveArticleSummary(makeRecord(articleKey))

		await database.save(StoriesDatabaseChanges(removedStoryIDs: [story.id], removedArticleKeys: [articleKey]))
		#expect(await database.fetchArticleSummary(for: articleKey) == nil)

		let otherKey = ArticleKey(accountID: "account-2", articleID: "b1")
		await database.saveArticleSummary(makeRecord(otherKey))
		await database.deleteArticleSummaries([otherKey])
		#expect(await database.fetchArticleSummaryKeys().isEmpty)
	}

	/// Expiring stories does not take article summaries with them: the
	/// articles can still exist.
	@Test func expiringStoriesKeepsArticleSummaries() async throws {
		let story = try #require(makeStory("story-1", [makeMember("a1", feedID: "feed-1", title: rateHeadlineA)]))
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		await database.saveArticleSummary(makeRecord(articleKey))

		await database.deleteStories(endingBefore: referenceDate)
		#expect(await database.fetchArticleSummary(for: articleKey) != nil)
	}
}
