//
//  SummariesTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// How one source of a summary was read. `status` is the summarizer's
/// read status ("read", "excerptOnly" or "notRead"), stored as it is given.
public struct SummarySourceStatusRecord: Sendable, Hashable, Codable {

	public let articleKey: ArticleKey
	public let status: String
	/// The source (a story member's `feedID`), so its name and lean label
	/// can be shown even after its article has left the story.
	public let sourceID: String?
	/// How many characters of text the summary had from this source: 0
	/// when it was not read. Nil in records from before it was stored.
	public let textLength: Int?

	public init(articleKey: ArticleKey, status: String, sourceID: String? = nil, textLength: Int? = nil) {
		self.articleKey = articleKey
		self.status = status
		self.sourceID = sourceID
		self.textLength = textLength
	}
}

/// What a summary was written from, beyond its text: each source's read
/// status, in the order the summary credits them, and the notes the app
/// shows about it (design 6.2). Stored as JSON, so fields can be added.
public struct SummaryRecordDetails: Sendable, Hashable, Codable {

	/// The sources the summary was written from, in credited order.
	public var sources: [SummarySourceStatusRecord]
	/// How many sources the story had when the summary was written. 0 for
	/// an article summary.
	public var storySourceCount: Int
	/// Some text was cut at a length cap.
	public var wasShortened: Bool
	/// Low Data Mode was on, so no page was loaded.
	public var usedLowDataMode: Bool
	/// Use Reader View Text was off, so no page was loaded and the summary
	/// was written only from the text in the feed. False in records from
	/// before the setting existed, which were written with pages read.
	public var usedFeedTextOnly: Bool

	public init(sources: [SummarySourceStatusRecord] = [], storySourceCount: Int = 0, wasShortened: Bool = false, usedLowDataMode: Bool = false, usedFeedTextOnly: Bool = false) {
		self.sources = sources
		self.storySourceCount = storySourceCount
		self.wasShortened = wasShortened
		self.usedLowDataMode = usedLowDataMode
		self.usedFeedTextOnly = usedFeedTextOnly
	}

	public static let empty = SummaryRecordDetails()

	enum CodingKeys: String, CodingKey {
		case sources
		case storySourceCount
		case wasShortened
		case usedLowDataMode
		case usedFeedTextOnly
	}

	/// Missing fields read as their defaults.
	public init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		sources = try container.decodeIfPresent([SummarySourceStatusRecord].self, forKey: .sources) ?? []
		storySourceCount = try container.decodeIfPresent(Int.self, forKey: .storySourceCount) ?? 0
		wasShortened = try container.decodeIfPresent(Bool.self, forKey: .wasShortened) ?? false
		usedLowDataMode = try container.decodeIfPresent(Bool.self, forKey: .usedLowDataMode) ?? false
		usedFeedTextOnly = try container.decodeIfPresent(Bool.self, forKey: .usedFeedTextOnly) ?? false
	}

	static func encoded(_ details: SummaryRecordDetails) -> String {
		guard let data = try? JSONEncoder().encode(details) else {
			return "{}"
		}
		return String(decoding: data, as: UTF8.self)
	}

	static func decoded(_ text: String?) -> SummaryRecordDetails {
		guard let text, let details = try? JSONDecoder().decode(SummaryRecordDetails.self, from: Data(text.utf8)) else {
			return .empty
		}
		return details
	}
}

/// A story's stored summary: its text, the provider and model that wrote
/// it, and every article the story had when it was written, so the app can
/// tell whether the story has changed since.
public struct StorySummaryRecord: Sendable, Hashable {

	public let storyID: String
	/// Every member of the story when the summary was made.
	public let articleKeys: Set<ArticleKey>
	/// Who wrote the summary: "anthropic", "apple-on-device" or
	/// "apple-private-cloud-compute".
	public let providerIdentifier: String
	/// The model ID, such as "claude-opus-5-5".
	public let modelIdentifier: String
	/// The summary: two paragraphs of plain text in format 1, line-tagged
	/// text (design 9.3) in format 2.
	public let summary: String
	public let dateCreated: Date
	/// `legacyFormatVersion` for summaries written from headlines and
	/// excerpts by earlier versions; `currentFormatVersion` for line-tagged ones.
	public let formatVersion: Int
	public let details: SummaryRecordDetails

	/// The provider of summaries stored before providers were recorded.
	/// Until then every summary was written by Claude.
	public static let earliestProviderIdentifier = "anthropic"
	/// Two paragraphs from headlines and excerpts. Rows without a format version have it.
	public static let legacyFormatVersion = 1
	/// Line-tagged text from reader text.
	public static let currentFormatVersion = 2

	public init(storyID: String, articleKeys: Set<ArticleKey>, providerIdentifier: String, modelIdentifier: String, summary: String, dateCreated: Date, formatVersion: Int = legacyFormatVersion, details: SummaryRecordDetails = .empty) {
		self.storyID = storyID
		self.articleKeys = articleKeys
		self.providerIdentifier = providerIdentifier
		self.modelIdentifier = modelIdentifier
		self.summary = summary
		self.dateCreated = dateCreated
		self.formatVersion = formatVersion
		self.details = details
	}

	public var isLegacyFormat: Bool {
		formatVersion < Self.currentFormatVersion
	}
}

/// One summary per story. Rows go when their story does (see `StoriesDatabase`).
struct SummariesTable: DatabaseTable {

	let name = DatabaseTableName.summaries

	/// Columns added after the table first shipped, with their types. Rows
	/// from before have them empty.
	static let addedColumns: [(name: String, type: String)] = [
		(DatabaseKey.articleKeys, "TEXT"),
		(DatabaseKey.providerIdentifier, "TEXT"),
		(DatabaseKey.formatVersion, "INTEGER"),
		(DatabaseKey.details, "TEXT")
	]

	func addMissingColumns(in database: FMDatabase) {
		for column in Self.addedColumns where !database.columnExists(column.name, inTableWithName: name) {
			database.executeStatements("ALTER TABLE \(name) ADD COLUMN \(column.name) \(column.type);")
		}
	}

	func summary(forStoryID storyID: String, in database: FMDatabase) -> StorySummaryRecord? {
		guard let resultSet = selectRowsWhere(key: DatabaseKey.storyID, equals: storyID, in: database) else {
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

	/// Saves `record`, replacing the story's previous summary. Does nothing
	/// and returns false when the story no longer exists.
	func save(_ record: StorySummaryRecord, in database: FMDatabase) -> Bool {
		let storyCount = numberWithSQLAndParameters("SELECT count(*) FROM \(DatabaseTableName.stories) WHERE \(DatabaseKey.storyID) = ?;", [record.storyID], in: database)
		guard storyCount > 0 else {
			return false
		}
		let sortedKeys = record.articleKeys.sorted()
		let row: DatabaseDictionary = [
			DatabaseKey.storyID: record.storyID,
			DatabaseKey.articleKeysHash: Self.hash(of: sortedKeys),
			DatabaseKey.articleKeys: Self.encoded(sortedKeys),
			DatabaseKey.providerIdentifier: record.providerIdentifier,
			DatabaseKey.modelIdentifier: record.modelIdentifier,
			DatabaseKey.summary: record.summary,
			DatabaseKey.dateCreated: record.dateCreated.timeIntervalSinceReferenceDate,
			DatabaseKey.formatVersion: record.formatVersion,
			DatabaseKey.details: SummaryRecordDetails.encoded(record.details)
		]
		insertRow(row, insertType: .orReplace, in: database)
		return true
	}

	func deleteSummary(forStoryID storyID: String, in database: FMDatabase) {
		deleteRowsWhere(key: DatabaseKey.storyID, equalsAnyValue: [storyID], in: database)
	}
}

private extension SummariesTable {

	func record(from row: FMResultSet) -> StorySummaryRecord? {
		guard let storyID = row.swiftString(forColumn: DatabaseKey.storyID),
			  let modelIdentifier = row.swiftString(forColumn: DatabaseKey.modelIdentifier),
			  let summary = row.swiftString(forColumn: DatabaseKey.summary) else {
			return nil
		}
		// A row without readable keys reads as a summary of no articles, which
		// the app treats as out of date.
		let articleKeys = row.swiftString(forColumn: DatabaseKey.articleKeys).flatMap(Self.decoded) ?? []
		// A row from before providers were recorded has none.
		let providerIdentifier = row.swiftString(forColumn: DatabaseKey.providerIdentifier) ?? StorySummaryRecord.earliestProviderIdentifier
		let dateCreated = Date(timeIntervalSinceReferenceDate: row.double(forColumn: DatabaseKey.dateCreated))
		// A row from before formats were recorded is in the first format.
		let formatVersion = row.columnIsNull(DatabaseKey.formatVersion) ? StorySummaryRecord.legacyFormatVersion : row.long(forColumn: DatabaseKey.formatVersion)
		let details = SummaryRecordDetails.decoded(row.swiftString(forColumn: DatabaseKey.details))
		return StorySummaryRecord(storyID: storyID, articleKeys: Set(articleKeys), providerIdentifier: providerIdentifier, modelIdentifier: modelIdentifier, summary: summary, dateCreated: dateCreated, formatVersion: formatVersion, details: details)
	}

	static func encoded(_ articleKeys: [ArticleKey]) -> String {
		guard let data = try? JSONEncoder().encode(articleKeys) else {
			return "[]"
		}
		return String(decoding: data, as: UTF8.self)
	}

	static func decoded(_ text: String) -> [ArticleKey]? {
		try? JSONDecoder().decode([ArticleKey].self, from: Data(text.utf8))
	}

	/// A stable 64-bit FNV-1a hash of the sorted keys, as hex, so two
	/// summaries' article sets can be compared at a glance.
	static func hash(of sortedKeys: [ArticleKey]) -> String {
		var hash: UInt64 = 0xcbf29ce484222325
		for articleKey in sortedKeys {
			var bytes = [UInt8](articleKey.accountID.utf8)
			bytes.append(0x1F)
			bytes.append(contentsOf: articleKey.articleID.utf8)
			bytes.append(0x1E)
			for byte in bytes {
				hash ^= UInt64(byte)
				hash = hash &* 0x100000001b3
			}
		}
		return String(hash, radix: 16)
	}
}
