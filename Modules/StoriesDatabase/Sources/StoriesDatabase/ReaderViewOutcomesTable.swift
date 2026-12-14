//
//  ReaderViewOutcomesTable.swift
//  StoriesDatabase
//
//  The latest Reader View outcome per feed, for the Subscriptions screen
//  (Technotes/SubscriptionsHealth.md). Recorded only when Reader View ran
//  for an article anyway; nothing is loaded to test a feed. Feeds live in
//  the accounts, not here, so the app removes rows for feeds that are gone.
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// A feed in an account. Feed IDs are unique only within an account.
public struct FeedKey: Sendable, Hashable {

	public let accountID: String
	public let feedID: String

	public init(accountID: String, feedID: String) {
		self.accountID = accountID
		self.feedID = feedID
	}
}

/// A feed's latest Reader View outcome.
public struct ReaderViewOutcomeRecord: Sendable, Hashable {

	public let feedKey: FeedKey
	public let outcome: ReaderViewOutcome
	public let date: Date

	public init(feedKey: FeedKey, outcome: ReaderViewOutcome, date: Date) {
		self.feedKey = feedKey
		self.outcome = outcome
		self.date = date
	}
}

struct ReaderViewOutcomesTable: DatabaseTable {

	let name = DatabaseTableName.readerViewOutcomes

	/// Saves `record`, replacing the feed's previous outcome.
	func save(_ record: ReaderViewOutcomeRecord, in database: FMDatabase) {
		let row: DatabaseDictionary = [
			DatabaseKey.accountID: record.feedKey.accountID,
			DatabaseKey.feedID: record.feedKey.feedID,
			DatabaseKey.outcome: record.outcome.rawValue,
			DatabaseKey.outcomeDate: record.date.timeIntervalSinceReferenceDate
		]
		insertRow(row, insertType: .orReplace, in: database)
	}

	/// Every stored outcome, by feed. Rows with an outcome this version does not know are skipped.
	func records(in database: FMDatabase) -> [FeedKey: ReaderViewOutcomeRecord] {
		guard let resultSet = database.executeQuery("SELECT * FROM \(name);", withArgumentsIn: []) else {
			return [:]
		}
		defer {
			resultSet.close()
		}
		var records = [FeedKey: ReaderViewOutcomeRecord]()
		while resultSet.next() {
			if let record = record(from: resultSet) {
				records[record.feedKey] = record
			}
		}
		return records
	}

	func deleteRecords(_ feedKeys: [FeedKey], in database: FMDatabase) {
		let sql = "DELETE FROM \(name) WHERE \(DatabaseKey.accountID) = ? AND \(DatabaseKey.feedID) = ?;"
		for feedKey in feedKeys {
			database.executeUpdate(sql, withArgumentsIn: [feedKey.accountID, feedKey.feedID])
		}
	}
}

private extension ReaderViewOutcomesTable {

	func record(from row: FMResultSet) -> ReaderViewOutcomeRecord? {
		guard let accountID = row.swiftString(forColumn: DatabaseKey.accountID),
			  let feedID = row.swiftString(forColumn: DatabaseKey.feedID),
			  let outcomeString = row.swiftString(forColumn: DatabaseKey.outcome),
			  let outcome = ReaderViewOutcome(rawValue: outcomeString) else {
			return nil
		}
		let date = Date(timeIntervalSinceReferenceDate: row.double(forColumn: DatabaseKey.outcomeDate))
		return ReaderViewOutcomeRecord(feedKey: FeedKey(accountID: accountID, feedID: feedID), outcome: outcome, date: date)
	}
}
