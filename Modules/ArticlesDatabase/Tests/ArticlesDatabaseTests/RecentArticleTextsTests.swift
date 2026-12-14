//
//  RecentArticleTextsTests.swift
//  ArticlesDatabase
//
//  Wireloom: the fetch that measures how much text a feed carries
//  (Technotes/SubscriptionsHealth.md).
//

import Foundation
import Testing
import Articles
import RSParser
import ArticlesDatabase

@MainActor @Suite final class RecentArticleTextsTests {

	private let database: ArticlesDatabase

	private static let now = Date()
	private static let cutoff = now.addingTimeInterval(-48 * 60 * 60)

	init() {
		self.database = ArticlesDatabase(databaseFilePath: ":memory:", accountID: "test", retentionStyle: .feedBased)
	}

	/// A feed with many recent articles returns them all, up to the maximum.
	@Test func recentArticlesUpToTheMaximum() async {
		await seed(feedID: "busy", hoursAgo: Array(1...8).map(Double.init))
		let samples = await database.fetchRecentArticleTexts(feedIDs: ["busy"], since: Self.cutoff, minimumCountPerFeed: 2, maximumCountPerFeed: 5, maximumTextLength: 100)
		#expect(samples.count == 5)
		#expect(samples.allSatisfy { $0.feedID == "busy" })
		#expect(samples.map(\.date) == samples.map(\.date).sorted(by: >))
	}

	/// A quiet feed still returns its newest articles, however old.
	@Test func newestArticlesWhenNothingIsRecent() async {
		await seed(feedID: "quiet", hoursAgo: [100, 200, 300, 400])
		let samples = await database.fetchRecentArticleTexts(feedIDs: ["quiet"], since: Self.cutoff, minimumCountPerFeed: 3, maximumCountPerFeed: 50, maximumTextLength: 100)
		#expect(samples.count == 3)
		let expectedNewest = Self.now.addingTimeInterval(-100 * 60 * 60)
		let newest = samples.first?.date ?? .distantPast
		#expect(abs(newest.timeIntervalSince(expectedNewest)) < 1)
	}

	/// Text comes from contentHTML, cut to the maximum length; other feeds are not returned.
	@Test func textIsCutAndFeedsAreFiltered() async {
		await seed(feedID: "a", hoursAgo: [1])
		await seed(feedID: "b", hoursAgo: [1])
		let samples = await database.fetchRecentArticleTexts(feedIDs: ["a"], since: Self.cutoff, minimumCountPerFeed: 10, maximumCountPerFeed: 50, maximumTextLength: 5)
		#expect(samples.count == 1)
		#expect(samples.first?.feedID == "a")
		#expect(samples.first?.text == "<p>Lo")
	}

	@Test func noFeedsReturnNothing() async {
		await seed(feedID: "a", hoursAgo: [1])
		#expect(await database.fetchRecentArticleTexts(feedIDs: [], since: Self.cutoff, minimumCountPerFeed: 10, maximumCountPerFeed: 50, maximumTextLength: 100).isEmpty)
	}
}

private extension RecentArticleTextsTests {

	func seed(feedID: String, hoursAgo: [Double]) async {
		var items = Set<ParsedItem>()
		for (index, hours) in hoursAgo.enumerated() {
			let date = Self.now.addingTimeInterval(-hours * 60 * 60)
			items.insert(parsedItem(uniqueID: "\(feedID)-\(index)", feedID: feedID, datePublished: date))
		}
		let changes = await database.updateAsync(parsedItems: items, feedID: feedID, deleteOlder: false)
		#expect((changes.new ?? Set<Article>()).count == items.count)
	}

	func parsedItem(uniqueID: String, feedID: String, datePublished: Date) -> ParsedItem {
		ParsedItem(syncServiceID: nil, uniqueID: uniqueID, feedURL: feedID, url: "https://example.com/\(uniqueID)", externalURL: nil, title: "Article \(uniqueID)", language: nil, contentHTML: "<p>Long enough text for a test.</p>", contentText: nil, markdown: nil, summary: nil, imageURL: nil, thumbnailURL: nil, bannerImageURL: nil, datePublished: datePublished, dateModified: nil, authors: nil, tags: nil, attachments: nil)
	}
}
