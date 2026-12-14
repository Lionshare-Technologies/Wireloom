//
//  ReaderViewOutcomesTests.swift
//  StoriesDatabaseTests
//
//  The latest Reader View outcome per feed (Technotes/SubscriptionsHealth.md).
//

import Foundation
import Testing
import StoryKit
import StoriesDatabase

@Suite struct ReaderViewOutcomesTests {

	private let database = StoriesDatabase(databasePath: ":memory:")
	private let feedKey = FeedKey(accountID: "account-1", feedID: "https://example.com/feed")

	@Test func anOutcomeRoundTrips() async {
		let record = ReaderViewOutcomeRecord(feedKey: feedKey, outcome: .works, date: referenceDate)
		await database.saveReaderViewOutcome(record)

		let records = await database.fetchReaderViewOutcomes()
		#expect(records == [feedKey: record])
	}

	@Test func theLatestOutcomeReplacesTheOneBefore() async {
		await database.saveReaderViewOutcome(ReaderViewOutcomeRecord(feedKey: feedKey, outcome: .works, date: hoursBefore(5)))
		let latest = ReaderViewOutcomeRecord(feedKey: feedKey, outcome: .blocked, date: referenceDate)
		await database.saveReaderViewOutcome(latest)

		#expect(await database.fetchReaderViewOutcomes() == [feedKey: latest])
	}

	/// The same feed in two accounts has two outcomes.
	@Test func outcomesAreKeptPerAccount() async {
		let otherAccountKey = FeedKey(accountID: "account-2", feedID: feedKey.feedID)
		await database.saveReaderViewOutcome(ReaderViewOutcomeRecord(feedKey: feedKey, outcome: .works, date: referenceDate))
		await database.saveReaderViewOutcome(ReaderViewOutcomeRecord(feedKey: otherAccountKey, outcome: .blocked, date: referenceDate))

		let records = await database.fetchReaderViewOutcomes()
		#expect(records.count == 2)
		#expect(records[otherAccountKey]?.outcome == .blocked)
	}

	@Test func outcomesOfGoneFeedsAreDeleted() async {
		let otherKey = FeedKey(accountID: "account-1", feedID: "https://example.org/feed")
		await database.saveReaderViewOutcome(ReaderViewOutcomeRecord(feedKey: feedKey, outcome: .works, date: referenceDate))
		await database.saveReaderViewOutcome(ReaderViewOutcomeRecord(feedKey: otherKey, outcome: .blocked, date: referenceDate))

		await database.deleteReaderViewOutcomes([feedKey])
		#expect(Set(await database.fetchReaderViewOutcomes().keys) == [otherKey])
	}
}
