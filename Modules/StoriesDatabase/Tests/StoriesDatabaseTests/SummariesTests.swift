//
//  SummariesTests.swift
//  StoriesDatabaseTests
//

import Foundation
import SQLite3
import Testing
import StoryKit
import StoriesDatabase

@Suite struct SummariesTests {

	private let database = StoriesDatabase(databasePath: ":memory:")

	private func makeRecord(_ storyID: String, articleKeys: Set<ArticleKey>, summary: String = "The bank raised rates.", provider: String = "anthropic", model: String = "claude-haiku-5-5") -> StorySummaryRecord {
		StorySummaryRecord(storyID: storyID, articleKeys: articleKeys, providerIdentifier: provider, modelIdentifier: model, summary: summary, dateCreated: referenceDate)
	}

	private func saveTwoSourceStory(_ storyID: String = "story-1") async throws -> Story {
		let story = try #require(makeStory(storyID, [
			makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3)),
			makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2), accountID: "account-2")
		]))
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		return story
	}

	@Test func summaryRoundTrips() async throws {
		let story = try await saveTwoSourceStory()
		let record = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)))

		#expect(await database.saveSummary(record))
		#expect(await database.fetchSummary(forStoryID: story.id) == record)
		#expect(await database.fetchSummary(forStoryID: "no-such-story") == nil)
	}

	@Test func savingAgainReplacesTheSummary() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: [story.members[0].id], summary: "First"))
		let newer = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)), summary: "Second", model: "claude-opus-5-5")
		await database.saveSummary(newer)

		#expect(await database.fetchSummary(forStoryID: story.id) == newer)
	}

	@Test func aSummaryOfAMissingStoryIsNotSaved() async {
		let record = makeRecord("gone", articleKeys: [])
		#expect(await database.saveSummary(record) == false)
		#expect(await database.fetchSummary(forStoryID: "gone") == nil)
	}

	@Test func summariesGoWithTheirStories() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.save(StoriesDatabaseChanges(removedStoryIDs: [story.id]))
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)

		// Saving the story again does not bring the summary back.
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	@Test func summariesOfExpiredStoriesAreDeleted() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.deleteStories(endingBefore: referenceDate)
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	@Test func summariesCanBeDeleted() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.deleteSummary(forStoryID: story.id)
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	@Test func theProviderRoundTrips() async throws {
		let story = try await saveTwoSourceStory()
		let record = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)), provider: "apple-on-device", model: "apple-system-language-model")

		#expect(await database.saveSummary(record))
		let fetched = await database.fetchSummary(forStoryID: story.id)
		#expect(fetched?.providerIdentifier == "apple-on-device")
		#expect(fetched?.modelIdentifier == "apple-system-language-model")
		#expect(fetched == record)
	}

	/// A summary stored before providers were recorded reads as Claude's,
	/// which every summary was until then.
	@Test func aSummaryWithoutAProviderReadsAsAnthropics() async throws {
		let path = FileManager.default.temporaryDirectory.appendingPathComponent("StoriesDatabase-\(UUID().uuidString).sqlite3").path
		defer {
			try? FileManager.default.removeItem(atPath: path)
		}

		var handle: OpaquePointer?
		try #require(sqlite3_open(path, &handle) == SQLITE_OK)
		let earlierSchema = """
		CREATE TABLE stories (storyID TEXT NOT NULL PRIMARY KEY, startDate REAL NOT NULL, endDate REAL NOT NULL, articleCount INTEGER NOT NULL DEFAULT 0, sourceCount INTEGER NOT NULL DEFAULT 0);
		CREATE TABLE summaries (storyID TEXT NOT NULL PRIMARY KEY, articleKeysHash TEXT NOT NULL, modelIdentifier TEXT NOT NULL, summary TEXT NOT NULL, dateCreated REAL NOT NULL, articleKeys TEXT);
		INSERT INTO summaries (storyID, articleKeysHash, modelIdentifier, summary, dateCreated, articleKeys) VALUES ('story-1', 'hash', 'claude-opus-5-5', 'An earlier summary.', 800000000, '[]');
		"""
		let createResult = sqlite3_exec(handle, earlierSchema, nil, nil, nil)
		sqlite3_close(handle)
		try #require(createResult == SQLITE_OK)

		let upgradedDatabase = StoriesDatabase(databasePath: path)
		let fetched = await upgradedDatabase.fetchSummary(forStoryID: "story-1")

		#expect(fetched?.summary == "An earlier summary.")
		#expect(fetched?.modelIdentifier == "claude-opus-5-5")
		#expect(fetched?.providerIdentifier == StorySummaryRecord.earliestProviderIdentifier)
		#expect(StorySummaryRecord.earliestProviderIdentifier == "anthropic")
		// Rows from before formats were recorded are in the first format.
		#expect(fetched?.formatVersion == StorySummaryRecord.legacyFormatVersion)
		#expect(fetched?.isLegacyFormat == true)
		#expect(fetched?.details == .empty)
	}

	@Test func theFormatAndDetailsRoundTrip() async throws {
		let story = try await saveTwoSourceStory()
		let statuses = story.members.map { SummarySourceStatusRecord(articleKey: $0.id, status: "read") }
		let details = SummaryRecordDetails(sources: statuses, storySourceCount: 2, wasShortened: false, usedLowDataMode: true)
		let record = StorySummaryRecord(storyID: story.id, articleKeys: Set(story.members.map(\.id)), providerIdentifier: "anthropic", modelIdentifier: "claude-opus-5-5", summary: "LEAD: The bank raised rates.", dateCreated: referenceDate, formatVersion: StorySummaryRecord.currentFormatVersion, details: details)

		#expect(await database.saveSummary(record))
		let fetched = await database.fetchSummary(forStoryID: story.id)
		#expect(fetched == record)
		#expect(fetched?.isLegacyFormat == false)
		#expect(fetched?.details.sources.count == 2)
		#expect(fetched?.details.usedLowDataMode == true)
	}

	/// Details written by a later version with fields this one does not
	/// know, or without fields it expects, still read.
	@Test func detailsReadWithMissingOrExtraFields() throws {
		let json = #"{"sources":[],"somethingNew":true}"#
		let details = try JSONDecoder().decode(SummaryRecordDetails.self, from: Data(json.utf8))
		#expect(details == .empty)
	}

	/// Records from before Use Reader View Text were written with pages
	/// read: they read as not feed-text-only, with no text lengths.
	@Test func olderDetailsAreNotFeedTextOnly() throws {
		let json = #"{"sources":[{"articleKey":{"accountID":"account-1","articleID":"a1"},"status":"read"}],"storySourceCount":2,"wasShortened":false,"usedLowDataMode":false}"#
		let details = try JSONDecoder().decode(SummaryRecordDetails.self, from: Data(json.utf8))
		#expect(details.usedFeedTextOnly == false)
		#expect(details.sources.count == 1)
		#expect(details.sources.first?.textLength == nil)
		#expect(SummaryRecordDetails.empty.usedFeedTextOnly == false)
	}

	@Test func feedTextOnlyDetailsRoundTrip() async throws {
		let story = try await saveTwoSourceStory()
		let statuses = story.members.map { SummarySourceStatusRecord(articleKey: $0.id, status: "excerptOnly", textLength: 240) }
		let details = SummaryRecordDetails(sources: statuses, storySourceCount: 2, usedFeedTextOnly: true)
		let record = StorySummaryRecord(storyID: story.id, articleKeys: Set(story.members.map(\.id)), providerIdentifier: "anthropic", modelIdentifier: "claude-opus-5-5", summary: "LEAD: The bank raised rates.", dateCreated: referenceDate, formatVersion: StorySummaryRecord.currentFormatVersion, details: details)

		#expect(await database.saveSummary(record))
		let fetched = await database.fetchSummary(forStoryID: story.id)
		#expect(fetched == record)
		#expect(fetched?.details.usedFeedTextOnly == true)
		#expect(fetched?.details.usedLowDataMode == false)
		#expect(fetched?.details.sources.map(\.textLength) == [240, 240])
	}

	/// A database made before summaries stored their article keys and
	/// their provider gains both columns when it is opened.
	@Test func anOlderSummariesTableGainsTheArticleKeysColumn() async throws {
		let path = FileManager.default.temporaryDirectory.appendingPathComponent("StoriesDatabase-\(UUID().uuidString).sqlite3").path
		defer {
			try? FileManager.default.removeItem(atPath: path)
		}

		var handle: OpaquePointer?
		try #require(sqlite3_open(path, &handle) == SQLITE_OK)
		let oldSchema = "CREATE TABLE summaries (storyID TEXT NOT NULL PRIMARY KEY, articleKeysHash TEXT NOT NULL, modelIdentifier TEXT NOT NULL, summary TEXT NOT NULL, dateCreated REAL NOT NULL);"
		let createResult = sqlite3_exec(handle, oldSchema, nil, nil, nil)
		sqlite3_close(handle)
		try #require(createResult == SQLITE_OK)

		let upgradedDatabase = StoriesDatabase(databasePath: path)
		let story = try #require(makeStory("story-1", [makeMember("a1", feedID: "feed-1", title: rateHeadlineA)]))
		await upgradedDatabase.save(StoriesDatabaseChanges(savedStories: [story]))
		let record = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)))

		#expect(await upgradedDatabase.saveSummary(record))
		#expect(await upgradedDatabase.fetchSummary(forStoryID: story.id) == record)
	}
}
