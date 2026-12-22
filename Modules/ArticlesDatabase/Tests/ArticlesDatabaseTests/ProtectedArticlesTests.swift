//
//  ProtectedArticlesTests.swift
//  ArticlesDatabase
//
//  Protected articles (setProtectedArticleIDs) are kept by cleanup, except
//  when their feed is no longer subscribed to.
//

import Foundation
import Testing
import Articles
import RSParser
@testable import ArticlesDatabase

private let day: TimeInterval = 24 * 60 * 60

@MainActor @Suite final class ProtectedArticlesTests {

	private let feedID = "https://example.com/feed"

	// MARK: - Feed-based accounts (On My Mac, iCloud)

	/// An article gone from its feed for 30 days is deleted at the next update, unless protected.
	@Test func feedBasedUpdateKeepsProtectedArticles() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "local", retentionStyle: .feedBased)
		_ = await database.updateAsync(parsedItems: [item("a"), item("b")], feedID: feedID, deleteOlder: false)
		let keptID = feedBasedArticleID("a")
		let droppedID = feedBasedArticleID("b")
		database.setProtectedArticleIDs([keptID])
		#expect(database.protectedArticleIDs == [keptID])

		let changes = await database.updateAsync(parsedItems: [item("c")], feedID: feedID, deleteOlder: true, now: Date().addingTimeInterval(31 * day))
		#expect(changes.deleted?.map(\.articleID) == [droppedID])
		let remaining = await database.fetchArticlesAsync(articleIDs: [keptID, droppedID]).map(\.articleID)
		#expect(Set(remaining) == [keptID])
	}

	@Test func feedBasedUpdateWithoutProtectionIsUnchanged() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "local", retentionStyle: .feedBased)
		_ = await database.updateAsync(parsedItems: [item("a"), item("b")], feedID: feedID, deleteOlder: false)
		let changes = await database.updateAsync(parsedItems: [item("c")], feedID: feedID, deleteOlder: true, now: Date().addingTimeInterval(31 * day))
		#expect(Set(changes.deleted?.map(\.articleID) ?? []) == [feedBasedArticleID("a"), feedBasedArticleID("b")])
	}

	// MARK: - Sync systems (Feedbin and the others)

	/// Read articles over 90 days old are deleted at startup, unless protected.
	@Test func syncSystemCleanupKeepsProtectedArticles() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "feedbin", retentionStyle: .syncSystem)
		_ = await database.updateAsync(feedIDsAndItems: [feedID: [item("1", syncServiceID: "1"), item("2", syncServiceID: "2")]], defaultRead: true)
		database.setProtectedArticleIDs(["1"])

		database.cleanupDatabaseAtStartup(subscribedToFeedIDs: [feedID], now: Date().addingTimeInterval(100 * day))
		let remaining = await database.fetchArticlesAsync(articleIDs: ["1", "2"]).map(\.articleID)
		#expect(Set(remaining) == ["1"])
	}

	@Test func syncSystemCleanupWithoutProtectionIsUnchanged() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "feedbin", retentionStyle: .syncSystem)
		_ = await database.updateAsync(feedIDsAndItems: [feedID: [item("1", syncServiceID: "1"), item("2", syncServiceID: "2")]], defaultRead: true)
		database.cleanupDatabaseAtStartup(subscribedToFeedIDs: [feedID], now: Date().addingTimeInterval(100 * day))
		let remaining = await database.fetchArticlesAsync(articleIDs: ["1", "2"])
		#expect(remaining.isEmpty)
	}

	/// Unsaving releases them: an empty set protects nothing.
	@Test func clearingProtectionReleasesArticles() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "feedbin", retentionStyle: .syncSystem)
		_ = await database.updateAsync(feedIDsAndItems: [feedID: [item("1", syncServiceID: "1")]], defaultRead: true)
		database.setProtectedArticleIDs(["1"])
		database.setProtectedArticleIDs([])
		database.cleanupDatabaseAtStartup(subscribedToFeedIDs: [feedID], now: Date().addingTimeInterval(100 * day))
		let remaining = await database.fetchArticlesAsync(articleIDs: ["1"])
		#expect(remaining.isEmpty)
	}

	/// Articles of a feed no longer subscribed to go, protected or not.
	@Test func unsubscribedFeedsLoseProtectedArticles() async {
		let database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "feedbin", retentionStyle: .syncSystem)
		_ = await database.updateAsync(feedIDsAndItems: [feedID: [item("1", syncServiceID: "1")]], defaultRead: false)
		database.setProtectedArticleIDs(["1"])
		database.cleanupDatabaseAtStartup(subscribedToFeedIDs: ["https://other.example/feed"], now: Date())
		let remaining = await database.fetchArticlesAsync(articleIDs: ["1"])
		#expect(remaining.isEmpty)
	}
}

// MARK: - Helpers

private extension ProtectedArticlesTests {

	func item(_ uniqueID: String, syncServiceID: String? = nil) -> ParsedItem {
		ParsedItem(syncServiceID: syncServiceID, uniqueID: uniqueID, feedURL: feedID, url: "https://example.com/\(uniqueID)", externalURL: nil, title: "Article \(uniqueID)", language: nil, contentHTML: "<p>Test</p>", contentText: nil, markdown: nil, summary: nil, imageURL: nil, thumbnailURL: nil, bannerImageURL: nil, datePublished: Date(), dateModified: nil, authors: nil, tags: nil, attachments: nil)
	}

	func feedBasedArticleID(_ uniqueID: String) -> String {
		Article.calculatedArticleID(feedID: feedID, uniqueID: uniqueID)
	}
}
