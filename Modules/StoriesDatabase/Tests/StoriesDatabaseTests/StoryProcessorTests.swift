//
//  StoryProcessorTests.swift
//  StoriesDatabaseTests
//

import Foundation
import Testing
import StoryKit
import StoriesDatabase

@Suite struct StoryProcessorTests {

	private let database = StoriesDatabase(databasePath: ":memory:")

	@Test func articlesAboutOneEventFormOneStory() async throws {
		let processor = StoryProcessor(database: database)
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		let other = makeMember("a3", feedID: "feed-3", title: unrelatedHeadline, date: hoursBefore(2))

		let snapshot = await processor.add([first, second, other], now: referenceDate)

		#expect(snapshot.stories.count == 2)
		let story = try #require(snapshot.story(containing: second.id))
		#expect(story.id == "account-1|a1")
		#expect(story.sourceCount == 2)
		#expect(snapshot.story(containing: first.id)?.id == story.id)
		#expect(snapshot.story(withID: story.id) == story)
		#expect(snapshot.multiSourceStories.map(\.id) == [story.id])
		#expect(snapshot.articleCount == 3)

		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 2)
		#expect(counts.multiSourceStoryCount == 1)
		#expect(counts.articleCount == 3)
		#expect(counts.featuresCount == 3)
	}

	@Test func articlesAlreadyHeldAreIgnored() async {
		let processor = StoryProcessor(database: database)
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA)
		await processor.add([first], now: referenceDate)
		let snapshot = await processor.add([first], now: referenceDate)

		#expect(snapshot.stories.count == 1)
		#expect(snapshot.articleCount == 1)
	}

	@Test func articlesOlderThanTheWindowAreIgnored() async {
		let processor = StoryProcessor(database: database)
		let old = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(100))

		let snapshot = await processor.add([old], now: referenceDate)

		#expect(snapshot.stories.isEmpty)
	}

	@Test func aNewProcessorRestoresStoriesFromTheDatabase() async throws {
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		let processor = StoryProcessor(database: database)
		await processor.add([first, second], now: referenceDate)

		// As after relaunch: a new processor on the same database.
		let restoredProcessor = StoryProcessor(database: database)
		let restored = await restoredProcessor.start(now: referenceDate)
		let story = try #require(restored.story(containing: first.id))
		#expect(story.members.map(\.id) == [first.id, second.id])

		// The restored story can still grow.
		let third = makeMember("a3", feedID: "feed-3", title: "Norway central bank raises interest rates again to fight inflation", date: hoursBefore(1))
		let grown = await restoredProcessor.add([third], now: referenceDate)
		#expect(grown.story(containing: third.id)?.id == story.id)
		#expect(grown.stories.count == 1)
	}

	@Test func removingArticlesUpdatesAndDeletesStories() async throws {
		let processor = StoryProcessor(database: database)
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		await processor.add([first, second], now: referenceDate)

		let afterFirstRemoval = await processor.removeArticles([first.id], now: referenceDate)
		let remaining = try #require(afterFirstRemoval.story(containing: second.id))
		#expect(remaining.id == "account-1|a1", "A story that keeps members keeps its ID.")
		#expect(remaining.members.map(\.id) == [second.id])
		#expect(afterFirstRemoval.story(containing: first.id) == nil)

		let afterSecondRemoval = await processor.removeArticles([second.id], now: referenceDate)
		#expect(afterSecondRemoval.stories.isEmpty)

		let counts = await database.fetchCounts()
		#expect(counts.storyCount == 0)
		#expect(counts.articleCount == 0)
		#expect(counts.featuresCount == 0)
	}

	@Test func pruningArchivesThenDeletesExpiredStories() async throws {
		let processor = StoryProcessor(database: database)
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		await processor.add([first, second], now: referenceDate)

		// Four days later the story is outside the window: archived, not deleted.
		let fourDaysLater = referenceDate.addingTimeInterval(4 * 24 * 60 * 60)
		let archived = await processor.prune(now: fourDaysLater)
		#expect(archived.story(containing: first.id)?.sourceCount == 2)
		#expect(await database.fetchCounts().featuresCount == 0, "Archived stories no longer need features.")
		#expect(await database.fetchCounts().storyCount == 1)

		// An archived article is not clustered again.
		let afterReAdd = await processor.add([first], now: fourDaysLater)
		#expect(afterReAdd.stories.count == 1)

		// After the retention period the story is gone.
		let muchLater = referenceDate.addingTimeInterval(StoryProcessor.defaultRetention + 24 * 60 * 60)
		let expired = await processor.prune(now: muchLater)
		#expect(expired.stories.isEmpty)
		#expect(await database.fetchCounts().storyCount == 0)
		#expect(await processor.trackedArticleKeys().isEmpty)
	}

	@Test func archivedStoriesAreRestoredAndCanLoseArticles() async throws {
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		await StoryProcessor(database: database).add([first, second], now: referenceDate)

		let fourDaysLater = referenceDate.addingTimeInterval(4 * 24 * 60 * 60)
		let processor = StoryProcessor(database: database)
		let restored = await processor.start(now: fourDaysLater)
		#expect(restored.story(containing: second.id)?.members.count == 2)
		#expect(await processor.trackedArticleKeys() == [first.id, second.id])

		let afterRemoval = await processor.removeArticles([second.id], now: fourDaysLater)
		#expect(afterRemoval.story(containing: first.id)?.members.map(\.id) == [first.id])
		#expect(await database.fetchCounts().articleCount == 1)
	}

	@Test func retainedStoriesOutliveTheRetention() async throws {
		let processor = StoryProcessor(database: database)
		let first = makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3))
		let second = makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2))
		let added = await processor.add([first, second], now: referenceDate)
		let storyID = try #require(added.story(containing: first.id)?.id)
		await processor.setRetainedStoryIDs([storyID])

		let muchLater = referenceDate.addingTimeInterval(StoryProcessor.defaultRetention + 24 * 60 * 60)
		let kept = await processor.prune(now: muchLater)
		#expect(kept.story(withID: storyID)?.members.count == 2)
		#expect(await database.fetchCounts().storyCount == 1)

		// A new processor told about the save restores it, however old.
		let restoredProcessor = StoryProcessor(database: database, retainedStoryIDs: [storyID])
		let restored = await restoredProcessor.start(now: muchLater)
		#expect(restored.story(withID: storyID)?.members.count == 2)

		// Unsaved, it goes at the next prune.
		await restoredProcessor.setRetainedStoryIDs([])
		let pruned = await restoredProcessor.prune(now: muchLater)
		#expect(pruned.stories.isEmpty)
		#expect(await database.fetchCounts().storyCount == 0)
	}
}
