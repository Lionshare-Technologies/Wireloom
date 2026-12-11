//
//  StoriesDatabaseTests.swift
//  StoriesDatabaseTests
//

import Foundation
import Testing
import StoryKit
import StoriesDatabase

@Suite struct StoriesDatabaseTests {

	private let database = StoriesDatabase(databasePath: ":memory:")

	@Test func savedStoryRoundTrips() async throws {
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, leadText: "The krone rose.", date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2), accountID: "account-2", language: nil)
		let story = try #require(makeStory("account-1|a1", [first, second]))

		await database.save(StoriesDatabaseChanges(savedStories: [story]))

		let fetchedStories = await database.fetchStories(endingOnOrAfter: hoursBefore(10))
		#expect(fetchedStories == [story])

		let fetchedMembers = try #require(fetchedStories.first).members
		#expect(fetchedMembers.map(\.leadText) == ["The krone rose.", ""])
		#expect(fetchedMembers.map(\.language) == ["en", nil])
		#expect(fetchedMembers.map(\.date) == [hoursBefore(3), hoursBefore(2)])
	}

	@Test func storiesEndingBeforeTheCutoffAreNotFetched() async throws {
		let old = try #require(makeStory("old", [makeMember("a1", feedID: "feed-1", title: "Old news", date: hoursBefore(100))]))
		let recent = try #require(makeStory("recent", [makeMember("a2", feedID: "feed-1", title: "New news", date: hoursBefore(1))]))
		await database.save(StoriesDatabaseChanges(savedStories: [old, recent]))

		let fetchedStories = await database.fetchStories(endingOnOrAfter: hoursBefore(72))
		#expect(fetchedStories.map(\.id) == ["recent"])
	}

	@Test func savingAStoryAgainReplacesItsMembers() async throws {
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA)
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB)
		let original = try #require(makeStory("story-1", [first, second]))
		await database.save(StoriesDatabaseChanges(savedStories: [original]))

		// a2 moves to a new story; story-1 keeps a1 only.
		let shrunk = try #require(makeStory("story-1", [first]))
		let other = try #require(makeStory("story-2", [second]))
		await database.save(StoriesDatabaseChanges(savedStories: [shrunk, other]))

		let fetchedStories = await database.fetchStories(endingOnOrAfter: hoursBefore(10)).sorted { $0.id < $1.id }
		#expect(fetchedStories == [shrunk, other])

		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 2)
		#expect(counts.articleCount == 2)
		#expect(counts.multiSourceStoryCount == 0)
	}

	@Test func removedStoriesLoseTheirMembers() async throws {
		let story = try #require(makeStory("story-1", [makeMember("a1", feedID: "feed-1", title: rateHeadlineA), makeMember("a2", feedID: "feed-2", title: rateHeadlineB)]))
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		#expect(await database.fetchCounts().multiSourceStoryCount == 1)

		await database.save(StoriesDatabaseChanges(removedStoryIDs: ["story-1"]))

		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 0)
		#expect(counts.articleCount == 0)
	}

	@Test func featuresRoundTripAndFollowTheirStories() async throws {
		let member = makeMember("a1", feedID: "feed-1", title: rateHeadlineA)
		let story = try #require(makeStory("story-1", [member]))
		let sparse = MemberFeatures(embedderIdentifier: "tfidf-1", vector: .sparse(SparseVector(weights: ["bank": 2, "rate": 1])), entities: ["norway"])
		await database.save(StoriesDatabaseChanges(savedStories: [story], features: [member.id: sparse]))

		let fetched = await database.fetchFeatures(forStoriesEndingOnOrAfter: hoursBefore(10))
		#expect(fetched == [member.id: sparse])
		#expect(await database.fetchFeatures(forStoriesEndingOnOrAfter: referenceDate.addingTimeInterval(60)).isEmpty)

		// Dense vectors survive too.
		let dense = MemberFeatures(embedderIdentifier: "dense-1", vector: .dense([0.25, -0.5, 1]), entities: [])
		await database.save(StoriesDatabaseChanges(features: [member.id: dense]))
		#expect(await database.fetchFeatures(forStoriesEndingOnOrAfter: hoursBefore(10)) == [member.id: dense])

		await database.save(StoriesDatabaseChanges(savedStories: [], removedArticleKeys: [member.id]))
		#expect(await database.fetchCounts().featuresCount == 0)
	}

	@Test func deletingOldStoriesRemovesMembersAndFeatures() async throws {
		let oldMember = makeMember("a1", feedID: "feed-1", title: "Old news", date: hoursBefore(800))
		let newMember = makeMember("a2", feedID: "feed-1", title: "New news", date: hoursBefore(1))
		let old = try #require(makeStory("old", [oldMember]))
		let recent = try #require(makeStory("recent", [newMember]))
		let features = MemberFeatures(embedderIdentifier: "tfidf-1", vector: nil, entities: [])
		await database.save(StoriesDatabaseChanges(savedStories: [old, recent], features: [oldMember.id: features, newMember.id: features]))

		await database.deleteStories(endingBefore: hoursBefore(720))

		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 1)
		#expect(counts.articleCount == 1)
		#expect(counts.featuresCount == 1)
		#expect(await database.fetchStories(endingOnOrAfter: .distantPast).map(\.id) == ["recent"])
	}

	@Test func largeBatchesAreWrittenInFull() async throws {
		// More story IDs than one statement may hold parameters for.
		var stories = [Story]()
		for index in 0..<1200 {
			let member = makeMember("a\(index)", feedID: "feed-\(index)", title: "Story \(index)")
			stories.append(try #require(makeStory("story-\(index)", [member])))
		}
		await database.save(StoriesDatabaseChanges(savedStories: stories))
		#expect(await database.fetchCounts().storyCount == 1200)

		await database.save(StoriesDatabaseChanges(removedStoryIDs: Set(stories.map(\.id))))
		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 0)
		#expect(counts.articleCount == 0)
	}

	@Test func metadataStringsAreStoredAndCleared() async {
		#expect(await database.metadataString(forKey: "backfill") == nil)

		await database.setMetadataString("done", forKey: "backfill")
		#expect(await database.metadataString(forKey: "backfill") == "done")

		await database.setMetadataString(nil, forKey: "backfill")
		#expect(await database.metadataString(forKey: "backfill") == nil)
	}
}
