//
//  StoriesDatabase.swift
//  StoriesDatabase
//

import Foundation
import os
import RSDatabase
import RSDatabaseObjC
import StoryKit

// This file is the public API of the database. The table types are implementation.

/// One batch of writes, applied in a single transaction.
public struct StoriesDatabaseChanges: Sendable {

	/// Stories to write in full: the story row and every member. Any member
	/// rows the story had before are replaced.
	public var savedStories: [Story]
	/// Stories to delete, with their members and summaries.
	public var removedStoryIDs: Set<String>
	/// Articles to delete from membership, features and article summaries,
	/// for example because the article was deleted. Their stories should be
	/// in `savedStories` or `removedStoryIDs` too.
	public var removedArticleKeys: Set<ArticleKey>
	/// Features to store, by article.
	public var features: [ArticleKey: MemberFeatures]

	public init(savedStories: [Story] = [], removedStoryIDs: Set<String> = [], removedArticleKeys: Set<ArticleKey> = [], features: [ArticleKey: MemberFeatures] = [:]) {
		self.savedStories = savedStories
		self.removedStoryIDs = removedStoryIDs
		self.removedArticleKeys = removedArticleKeys
		self.features = features
	}

	public var isEmpty: Bool {
		savedStories.isEmpty && removedStoryIDs.isEmpty && removedArticleKeys.isEmpty && features.isEmpty
	}
}

public struct StoriesDatabaseCounts: Sendable, Hashable {
	public let storyCount: Int
	public let multiSourceStoryCount: Int
	public let articleCount: Int
	public let featuresCount: Int
}

/// The app-wide stories database (`Stories.sqlite3`). Stories can hold
/// articles from several accounts, so there is one of these, not one per account.
///
/// Every call runs on the database's own serial queue, so it is safe to call
/// from any actor; the async calls do not block the caller's thread.
public final class StoriesDatabase: Sendable {

	public let databasePath: String

	private let queue: DatabaseQueue
	private let storiesTable = StoriesTable()
	private let storyArticlesTable = StoryArticlesTable()
	private let articleFeaturesTable = ArticleFeaturesTable()
	private let metadataTable = StoriesMetadataTable()
	private let summariesTable = SummariesTable()
	private let articleSummariesTable = ArticleSummariesTable()
	private let readerViewOutcomesTable = ReaderViewOutcomesTable()

	private static let logger = Logger(subsystem: "com.ranchero.NetNewsWire", category: "StoriesDatabase")

	/// Pass ":memory:" for an in-memory database (tests).
	public init(databasePath: String) {
		Self.logger.debug("StoriesDatabase: opening \(databasePath, privacy: .public)")
		self.databasePath = databasePath
		let queue = DatabaseQueue(databasePath: databasePath)
		self.queue = queue
		queue.runCreateStatements(Self.tableCreationStatements)
		let summariesTable = self.summariesTable
		queue.runInDatabase { database in
			summariesTable.addMissingColumns(in: database)
			database.vacuumIfNeeded()
		}
	}

	// MARK: - Fetching

	/// Stories whose newest member is on or after `date`, in no particular order.
	public func fetchStories(endingOnOrAfter date: Date) async -> [Story] {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let stories = self.storyArticlesTable.fetchStories(endingOnOrAfter: date, in: database)
				continuation.resume(returning: stories)
			}
		}
	}

	/// The stories with these IDs, whatever their dates, in no particular order.
	public func fetchStories(withIDs storyIDs: Set<String>) async -> [Story] {
		guard !storyIDs.isEmpty else {
			return []
		}
		return await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let stories = self.storyArticlesTable.fetchStories(withIDs: Array(storyIDs), in: database)
				continuation.resume(returning: stories)
			}
		}
	}

	/// Stored features of the members of stories whose newest member is on or after `date`.
	public func fetchFeatures(forStoriesEndingOnOrAfter date: Date) async -> [ArticleKey: MemberFeatures] {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let features = self.articleFeaturesTable.fetchFeatures(forStoriesEndingOnOrAfter: date, in: database)
				continuation.resume(returning: features)
			}
		}
	}

	public func fetchCounts() async -> StoriesDatabaseCounts {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let counts = StoriesDatabaseCounts(
					storyCount: self.storiesTable.storyCount(in: database),
					multiSourceStoryCount: self.storiesTable.multiSourceStoryCount(in: database),
					articleCount: self.storyArticlesTable.articleCount(in: database),
					featuresCount: self.articleFeaturesTable.featuresCount(in: database)
				)
				continuation.resume(returning: counts)
			}
		}
	}

	// MARK: - Saving

	public func save(_ changes: StoriesDatabaseChanges) async {
		guard !changes.isEmpty else {
			return
		}
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.apply(changes, in: database)
				continuation.resume()
			}
		}
	}

	// MARK: - Deleting

	/// Deletes stories whose newest member is before `date`, with their
	/// members, features and summaries, except the stories in `retainedStoryIDs`.
	public func deleteStories(endingBefore date: Date, retaining retainedStoryIDs: Set<String>) async {
		guard !retainedStoryIDs.isEmpty else {
			await deleteStories(endingBefore: date)
			return
		}
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				let expiredStoryIDs = self.storiesTable.storyIDs(endingBefore: date, in: database).filter { !retainedStoryIDs.contains($0) }
				if !expiredStoryIDs.isEmpty {
					self.deleteSummaries(ofStories: expiredStoryIDs, in: database)
					self.storyArticlesTable.deleteMembers(ofStories: expiredStoryIDs, in: database)
					self.storiesTable.deleteStories(expiredStoryIDs, in: database)
					self.articleFeaturesTable.deleteOrphanedFeatures(in: database)
				}
				continuation.resume()
			}
		}
	}

	/// Deletes stories whose newest member is before `date`, with their
	/// members, features and summaries.
	public func deleteStories(endingBefore date: Date) async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.deleteSummaries(ofStoriesEndingBefore: date, in: database)
				self.storyArticlesTable.deleteMembers(ofStoriesEndingBefore: date, in: database)
				self.storiesTable.deleteStories(endingBefore: date, in: database)
				self.articleFeaturesTable.deleteOrphanedFeatures(in: database)
				continuation.resume()
			}
		}
	}

	/// Deletes stored features while keeping the articles' membership, for
	/// articles in stories that can no longer grow.
	public func deleteFeatures(_ articleKeys: Set<ArticleKey>) async {
		guard !articleKeys.isEmpty else {
			return
		}
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.articleFeaturesTable.deleteFeatures(Array(articleKeys), in: database)
				continuation.resume()
			}
		}
	}

	// MARK: - Metadata

	public func metadataString(forKey key: String) async -> String? {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let value = self.metadataTable.string(forKey: key, in: database)
				continuation.resume(returning: value)
			}
		}
	}

	public func setMetadataString(_ value: String?, forKey key: String) async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInDatabase { database in
				self.metadataTable.setString(value, forKey: key, in: database)
				continuation.resume()
			}
		}
	}

	// MARK: - Summaries

	/// The story's stored summary, if it has one.
	public func fetchSummary(forStoryID storyID: String) async -> StorySummaryRecord? {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let record = self.summariesTable.summary(forStoryID: storyID, in: database)
				continuation.resume(returning: record)
			}
		}
	}

	/// Saves a summary, replacing the story's previous one. Returns false,
	/// saving nothing, when the story no longer exists.
	@discardableResult
	public func saveSummary(_ record: StorySummaryRecord) async -> Bool {
		await withCheckedContinuation { continuation in
			queue.runInTransaction { database in
				let didSave = self.summariesTable.save(record, in: database)
				continuation.resume(returning: didSave)
			}
		}
	}

	public func deleteSummary(forStoryID storyID: String) async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInDatabase { database in
				self.summariesTable.deleteSummary(forStoryID: storyID, in: database)
				continuation.resume()
			}
		}
	}

	// MARK: - Article summaries

	/// The article's stored summary, if it has one.
	public func fetchArticleSummary(for articleKey: ArticleKey) async -> ArticleSummaryRecord? {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let record = self.articleSummariesTable.summary(for: articleKey, in: database)
				continuation.resume(returning: record)
			}
		}
	}

	/// Saves a summary, replacing the article's previous one.
	public func saveArticleSummary(_ record: ArticleSummaryRecord) async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.articleSummariesTable.save(record, in: database)
				continuation.resume()
			}
		}
	}

	public func deleteArticleSummaries(_ articleKeys: Set<ArticleKey>) async {
		guard !articleKeys.isEmpty else {
			return
		}
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.articleSummariesTable.deleteSummaries(Array(articleKeys), in: database)
				continuation.resume()
			}
		}
	}

	/// Every article with a stored summary, so maintenance can remove the
	/// summaries of articles that no longer exist.
	public func fetchArticleSummaryKeys() async -> Set<ArticleKey> {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let keys = self.articleSummariesTable.articleKeys(in: database)
				continuation.resume(returning: keys)
			}
		}
	}

	// MARK: - Reader View outcomes

	/// Every feed's latest Reader View outcome, by feed.
	public func fetchReaderViewOutcomes() async -> [FeedKey: ReaderViewOutcomeRecord] {
		await withCheckedContinuation { continuation in
			queue.runInDatabase { database in
				let records = self.readerViewOutcomesTable.records(in: database)
				continuation.resume(returning: records)
			}
		}
	}

	/// Saves a feed's latest outcome, replacing the one before.
	public func saveReaderViewOutcome(_ record: ReaderViewOutcomeRecord) async {
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInDatabase { database in
				self.readerViewOutcomesTable.save(record, in: database)
				continuation.resume()
			}
		}
	}

	/// Removes the outcomes of feeds that are gone.
	public func deleteReaderViewOutcomes(_ feedKeys: Set<FeedKey>) async {
		guard !feedKeys.isEmpty else {
			return
		}
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			queue.runInTransaction { database in
				self.readerViewOutcomesTable.deleteRecords(Array(feedKeys), in: database)
				continuation.resume()
			}
		}
	}

	// MARK: - Maintenance

	public func vacuum() async {
		await queue.vacuum()
	}
}

// MARK: - Private

private extension StoriesDatabase {

	// `summaries` holds the optional story summaries (Phase 5): one row per
	// story, deleted with its story. `articleKeys`, `providerIdentifier`,
	// `formatVersion` and `details` were added to it later, so existing
	// databases get them from `SummariesTable.addMissingColumns(in:)`.
	// `articleSummaries` holds one summary per article, deleted with its
	// article (see `ArticleSummariesTable`). `readerViewOutcomes` holds the
	// latest Reader View outcome per feed (see `ReaderViewOutcomesTable`);
	// it was added later, and is created on open like the others.
	static let tableCreationStatements = """
	CREATE TABLE if not EXISTS stories (storyID TEXT NOT NULL PRIMARY KEY, startDate REAL NOT NULL, endDate REAL NOT NULL, articleCount INTEGER NOT NULL DEFAULT 0, sourceCount INTEGER NOT NULL DEFAULT 0);

	CREATE TABLE if not EXISTS storyArticles (accountID TEXT NOT NULL, articleID TEXT NOT NULL, storyID TEXT NOT NULL, feedID TEXT NOT NULL, title TEXT, leadText TEXT, language TEXT, articleDate REAL NOT NULL, PRIMARY KEY (accountID, articleID));

	CREATE TABLE if not EXISTS articleFeatures (accountID TEXT NOT NULL, articleID TEXT NOT NULL, embedderIdentifier TEXT NOT NULL, features BLOB NOT NULL, PRIMARY KEY (accountID, articleID));

	CREATE TABLE if not EXISTS summaries (storyID TEXT NOT NULL PRIMARY KEY, articleKeysHash TEXT NOT NULL, modelIdentifier TEXT NOT NULL, summary TEXT NOT NULL, dateCreated REAL NOT NULL, articleKeys TEXT, providerIdentifier TEXT, formatVersion INTEGER, details TEXT);

	CREATE TABLE if not EXISTS articleSummaries (accountID TEXT NOT NULL, articleID TEXT NOT NULL, providerIdentifier TEXT NOT NULL, modelIdentifier TEXT NOT NULL, summary TEXT NOT NULL, dateCreated REAL NOT NULL, formatVersion INTEGER NOT NULL, details TEXT, PRIMARY KEY (accountID, articleID));

	CREATE TABLE if not EXISTS storiesMetadata (key TEXT NOT NULL PRIMARY KEY, value TEXT);

	CREATE TABLE if not EXISTS readerViewOutcomes (accountID TEXT NOT NULL, feedID TEXT NOT NULL, outcome TEXT NOT NULL, outcomeDate REAL NOT NULL, PRIMARY KEY (accountID, feedID));

	CREATE INDEX if not EXISTS stories_endDate_index on stories (endDate);

	CREATE INDEX if not EXISTS storyArticles_storyID_index on storyArticles (storyID);
	"""

	func apply(_ changes: StoriesDatabaseChanges, in database: FMDatabase) {
		// Member rows of every story being written are cleared first, so
		// articles that moved between stories, or left one, leave no stale rows.
		let removedStoryIDs = Array(changes.removedStoryIDs)
		let savedStoryIDs = changes.savedStories.map(\.id)
		storyArticlesTable.deleteMembers(ofStories: removedStoryIDs + savedStoryIDs, in: database)
		storiesTable.deleteStories(removedStoryIDs, in: database)
		deleteSummaries(ofStories: removedStoryIDs, in: database)

		let removedArticleKeys = Array(changes.removedArticleKeys)
		storyArticlesTable.deleteArticles(removedArticleKeys, in: database)
		articleFeaturesTable.deleteFeatures(removedArticleKeys, in: database)
		articleSummariesTable.deleteSummaries(removedArticleKeys, in: database)

		for story in changes.savedStories {
			storiesTable.save(story, in: database)
			storyArticlesTable.save(story, in: database)
		}

		articleFeaturesTable.save(changes.features, in: database)
	}

	func deleteSummaries(ofStories storyIDs: [String], in database: FMDatabase) {
		for chunk in storyIDs.chunked(into: maximumParametersPerStatement) {
			database.deleteRowsWhere(key: DatabaseKey.storyID, equalsAnyValue: chunk, tableName: DatabaseTableName.summaries)
		}
	}

	func deleteSummaries(ofStoriesEndingBefore date: Date, in database: FMDatabase) {
		let sql = "DELETE FROM \(DatabaseTableName.summaries) WHERE \(DatabaseKey.storyID) IN (SELECT \(DatabaseKey.storyID) FROM \(DatabaseTableName.stories) WHERE \(DatabaseKey.endDate) < ?);"
		database.executeUpdate(sql, withArgumentsIn: [date.timeIntervalSinceReferenceDate])
	}
}
