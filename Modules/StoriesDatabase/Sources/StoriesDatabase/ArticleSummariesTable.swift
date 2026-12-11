//
//  ArticleSummariesTable.swift
//  StoriesDatabase
//
//  One AI summary per article (decision 5). Articles live in the accounts'
//  databases, not here, so the app deletes a row when its article goes:
//  `StoriesDatabaseChanges.removedArticleKeys` removes it, and maintenance
//  removes rows whose article no longer exists (`StoryCoordinator`).
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// An article's stored summary.
public struct ArticleSummaryRecord: Sendable, Hashable {

	public let articleKey: ArticleKey
	/// Who wrote the summary: "anthropic", "apple-on-device" or
	/// "apple-private-cloud-compute".
	public let providerIdentifier: String
	/// The model ID, such as "claude-sonnet-5-5".
	public let modelIdentifier: String
	/// Line-tagged text (design 9.3).
	public let summary: String
	public let dateCreated: Date
	public let formatVersion: Int
	/// The one source's read status, and the notes about the summary.
	public let details: SummaryRecordDetails

	public init(articleKey: ArticleKey, providerIdentifier: String, modelIdentifier: String, summary: String, dateCreated: Date, formatVersion: Int = StorySummaryRecord.currentFormatVersion, details: SummaryRecordDetails = .empty) {
		self.articleKey = articleKey
		self.providerIdentifier = providerIdentifier
		self.modelIdentifier = modelIdentifier
		self.summary = summary
		self.dateCreated = dateCreated
		self.formatVersion = formatVersion
		self.details = details
	}
}

struct ArticleSummariesTable: DatabaseTable {

	let name = DatabaseTableName.articleSummaries

	func summary(for articleKey: ArticleKey, in database: FMDatabase) -> ArticleSummaryRecord? {
		let sql = "SELECT * FROM \(name) WHERE \(DatabaseKey.accountID) = ? AND \(DatabaseKey.articleID) = ?;"
		guard let resultSet = database.executeQuery(sql, withArgumentsIn: [articleKey.accountID, articleKey.articleID]) else {
			return nil
		}
		defer {
			resultSet.close()
		}
		guard resultSet.next() else {
			return nil
		}
		return record(from: resultSet)
	}

	/// Saves `record`, replacing the article's previous summary.
	func save(_ record: ArticleSummaryRecord, in database: FMDatabase) {
		let row: DatabaseDictionary = [
			DatabaseKey.accountID: record.articleKey.accountID,
			DatabaseKey.articleID: record.articleKey.articleID,
			DatabaseKey.providerIdentifier: record.providerIdentifier,
			DatabaseKey.modelIdentifier: record.modelIdentifier,
			DatabaseKey.summary: record.summary,
			DatabaseKey.dateCreated: record.dateCreated.timeIntervalSinceReferenceDate,
			DatabaseKey.formatVersion: record.formatVersion,
			DatabaseKey.details: SummaryRecordDetails.encoded(record.details)
		]
		insertRow(row, insertType: .orReplace, in: database)
	}

	func deleteSummaries(_ articleKeys: [ArticleKey], in database: FMDatabase) {
		let sql = "DELETE FROM \(name) WHERE \(DatabaseKey.accountID) = ? AND \(DatabaseKey.articleID) = ?;"
		for articleKey in articleKeys {
			database.executeUpdate(sql, withArgumentsIn: [articleKey.accountID, articleKey.articleID])
		}
	}

	/// Every article that has a stored summary.
	func articleKeys(in database: FMDatabase) -> Set<ArticleKey> {
		guard let resultSet = database.executeQuery("SELECT \(DatabaseKey.accountID), \(DatabaseKey.articleID) FROM \(name);", withArgumentsIn: []) else {
			return []
		}
		defer {
			resultSet.close()
		}
		var keys = Set<ArticleKey>()
		while resultSet.next() {
			if let accountID = resultSet.swiftString(forColumn: DatabaseKey.accountID), let articleID = resultSet.swiftString(forColumn: DatabaseKey.articleID) {
				keys.insert(ArticleKey(accountID: accountID, articleID: articleID))
			}
		}
		return keys
	}

	func summaryCount(in database: FMDatabase) -> Int {
		numberWithSQLAndParameters("SELECT count(*) FROM \(name);", [], in: database)
	}
}

private extension ArticleSummariesTable {

	func record(from row: FMResultSet) -> ArticleSummaryRecord? {
		guard let accountID = row.swiftString(forColumn: DatabaseKey.accountID),
			  let articleID = row.swiftString(forColumn: DatabaseKey.articleID),
			  let providerIdentifier = row.swiftString(forColumn: DatabaseKey.providerIdentifier),
			  let modelIdentifier = row.swiftString(forColumn: DatabaseKey.modelIdentifier),
			  let summary = row.swiftString(forColumn: DatabaseKey.summary) else {
			return nil
		}
		let dateCreated = Date(timeIntervalSinceReferenceDate: row.double(forColumn: DatabaseKey.dateCreated))
		let formatVersion = row.long(forColumn: DatabaseKey.formatVersion)
		let details = SummaryRecordDetails.decoded(row.swiftString(forColumn: DatabaseKey.details))
		return ArticleSummaryRecord(articleKey: ArticleKey(accountID: accountID, articleID: articleID), providerIdentifier: providerIdentifier, modelIdentifier: modelIdentifier, summary: summary, dateCreated: dateCreated, formatVersion: formatVersion, details: details)
	}
}
