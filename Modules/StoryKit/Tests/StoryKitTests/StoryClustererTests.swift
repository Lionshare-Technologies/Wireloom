//
//  StoryClustererTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

@Suite struct StoryClustererTests {

	let volcanoA = makeMember("a", feed: "feed-1", title: "Volcano erupts near Grindavik in Iceland", lead: "Lava fountains rose near Grindavik.", hours: 0)
	let volcanoB = makeMember("b", feed: "feed-2", title: "Volcano erupts near Grindavik, Iceland", lead: "Lava fountains rose near the town of Grindavik.", hours: 2)
	let bank = makeMember("c", feed: "feed-3", title: "Central bank holds rates", lead: "Policymakers kept borrowing costs unchanged.", hours: 1)

	/// A copy of `volcanoA` with another identity, feed, date or language.
	func volcanoCopy(_ articleID: String, feed: String, hours: Double, language: String? = "en") -> StoryMember {
		makeMember(articleID, feed: feed, title: volcanoA.title, lead: volcanoA.leadText, language: language, hours: hours)
	}

	// MARK: - Joining

	@Test func similarArticlesFromDifferentFeedsJoinOneStory() {
		var clusterer = StoryClusterer()
		let changes = clusterer.add([volcanoA, bank, volcanoB])

		#expect(articleIDsByStory(clusterer.stories) == [["a", "b"], ["c"]])
		#expect(clusterer.stories.map(\.id) == ["local|a", "local|c"])
		#expect(changes.createdStoryIDs == ["local|a", "local|c"])
		#expect(changes.updatedStoryIDs.isEmpty)
		#expect(changes.removedStoryIDs.isEmpty)
		#expect(changes.storyIDsByArticle == [key("a"): "local|a", key("b"): "local|a", key("c"): "local|c"])
		#expect(clusterer.story(containing: key("b"))?.id == "local|a")
	}

	@Test func articlesFromTheSameFeedAreNeverCompared() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("a2", feed: "feed-1", hours: 1)])
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["a2"]])
		#expect(clusterer.similarity(between: key("a"), and: key("a2")) == nil)
	}

	@Test func sameFeedArticleCanJoinThroughAnotherFeed() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("b", feed: "feed-2", hours: 1), volcanoCopy("a2", feed: "feed-1", hours: 2)])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "b", "a2"]])
		#expect(clusterer.stories[0].sourceCount == 2)
	}

	@Test func windowBoundaryIsInclusive() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("edge", feed: "feed-2", hours: 72)])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "edge"]])

		var outside = StoryClusterer()
		outside.add([volcanoA, volcanoCopy("late", feed: "feed-2", hours: 72.01)])
		#expect(articleIDsByStory(outside.stories) == [["a"], ["late"]])
		#expect(outside.similarity(between: key("a"), and: key("late")) == nil)
	}

	@Test func windowComesFromConfiguration() {
		var clusterer = StoryClusterer(configuration: ClusteringConfiguration(window: 24 * 60 * 60))
		clusterer.add([volcanoA, volcanoCopy("next-day", feed: "feed-2", hours: 30)])
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["next-day"]])
	}

	@Test func differentLanguagesAreNeverCompared() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("fr", feed: "feed-2", hours: 1, language: "fr")])
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["fr"]])
	}

	@Test func unknownLanguageIsComparedWithAnyLanguage() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("unknown", feed: "feed-2", hours: 1, language: nil)])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "unknown"]])
	}

	@Test func regionalLanguageTagsMatchTheirPrimaryLanguage() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoCopy("gb", feed: "feed-2", hours: 1, language: "en-GB")])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "gb"]])
	}

	// MARK: - Incremental

	@Test func laterArticlesJoinExistingStories() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, bank])
		let changes = clusterer.add([volcanoB])

		#expect(articleIDsByStory(clusterer.stories) == [["a", "b"], ["c"]])
		#expect(changes.createdStoryIDs.isEmpty)
		#expect(changes.updatedStoryIDs == ["local|a"])
		#expect(changes.storyIDsByArticle == [key("b"): "local|a"])
	}

	@Test func articlesAlreadyAddedAreIgnored() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA])
		let changes = clusterer.add([volcanoA, volcanoA])
		#expect(changes.isEmpty)
		#expect(changes.storyIDsByArticle.isEmpty)
		#expect(articleIDsByStory(clusterer.stories) == [["a"]])
	}

	@Test func emptyBatchChangesNothing() {
		var clusterer = StoryClusterer()
		#expect(clusterer.add([]).isEmpty)
		#expect(clusterer.mergeConvergedStories().isEmpty)
		#expect(clusterer.stories.isEmpty)
	}

	@Test func resultDoesNotDependOnOrderWithinABatch() {
		var forward = StoryClusterer()
		forward.add([volcanoA, bank, volcanoB])
		var reversed = StoryClusterer()
		reversed.add([volcanoB, bank, volcanoA])
		#expect(forward.stories == reversed.stories)
	}

	@Test func sameArticleIDInDifferentAccountsIsDistinct() {
		var clusterer = StoryClusterer()
		let other = makeMember("a", feed: "feed-2", title: volcanoA.title, lead: volcanoA.leadText, hours: 1, account: "cloud")
		clusterer.add([volcanoA, other])
		#expect(clusterer.stories.count == 1)
		#expect(clusterer.stories[0].members.map(\.id) == [key("a"), key("a", account: "cloud")])
	}

	// MARK: - Merging

	@Test func mergePassCombinesConvergedStories() {
		// A join threshold no similarity reaches, so only the merge pass combines.
		let configuration = ClusteringConfiguration(joinThreshold: 2, mergeThreshold: 0.3)
		var clusterer = StoryClusterer(configuration: configuration)
		clusterer.add([volcanoA, volcanoB, bank])
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["c"], ["b"]])

		let merges = clusterer.mergeConvergedStories()
		#expect(merges == [StoryMerge(survivingStoryID: "local|a", absorbedStoryID: "local|b")])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "b"], ["c"]])
		#expect(clusterer.stories.map(\.id) == ["local|a", "local|c"])

		#expect(clusterer.mergeConvergedStories().isEmpty)
	}

	@Test func mergePassLeavesUnrelatedStoriesAlone() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, bank])
		#expect(clusterer.mergeConvergedStories().isEmpty)
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["c"]])
	}

	@Test func mergePassRespectsTheWindow() {
		let configuration = ClusteringConfiguration(joinThreshold: 0.99, mergeThreshold: 0.1)
		var clusterer = StoryClusterer(configuration: configuration)
		clusterer.add([volcanoA, makeMember("late", feed: "feed-2", title: volcanoB.title, lead: volcanoB.leadText, hours: 80)])
		#expect(clusterer.mergeConvergedStories().isEmpty)
		#expect(clusterer.stories.count == 2)
	}

	// MARK: - Removing

	@Test func removeStoriesEndingBeforeADate() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, bank, volcanoB])
		let removed = clusterer.removeStories(endingBefore: referenceDate.addingTimeInterval(1.5 * 60 * 60))
		#expect(removed.map(\.id) == ["local|c"])
		#expect(articleIDsByStory(clusterer.stories) == [["a", "b"]])
		#expect(clusterer.features(for: key("c")) == nil)
		#expect(clusterer.features(for: key("a")) != nil)
	}

	@Test func removeArticlesUpdatesOrRemovesStories() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, bank, volcanoB])

		let first = clusterer.removeArticles([key("a")])
		#expect(first.updatedStoryIDs == ["local|a"])
		#expect(first.removedStoryIDs.isEmpty)
		#expect(articleIDsByStory(clusterer.stories) == [["b"], ["c"]])
		#expect(clusterer.stories[0].id == "local|a")

		let second = clusterer.removeArticles([key("b"), key("unknown")])
		#expect(second.removedStoryIDs == ["local|a"])
		#expect(articleIDsByStory(clusterer.stories) == [["c"]])
		#expect(clusterer.features(for: key("b")) == nil)

		#expect(clusterer.removeArticles([key("unknown")]).isEmpty)
	}

	@Test func storyIDsStayUniqueWhenAFounderReturns() {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, volcanoB])
		clusterer.removeArticles([key("a")])
		// Same article ID, now from feed-2, so it cannot join the story of volcanoB (also feed-2).
		let changes = clusterer.add([volcanoCopy("a", feed: "feed-2", hours: 3)])
		#expect(changes.createdStoryIDs == ["local|a|2"])
		#expect(clusterer.stories.map(\.id) == ["local|a", "local|a|2"])
	}

	// MARK: - Restoring

	@Test func restoredClustererContinuesLikeTheOriginal() {
		var original = StoryClusterer()
		original.add([volcanoA, bank])

		var features = [ArticleKey: MemberFeatures]()
		for story in original.stories {
			for member in story.members {
				features[member.id] = original.features(for: member.id)
			}
		}
		#expect(features.count == 2)

		var withFeatures = StoryClusterer(restoring: original.stories, features: features)
		var withoutFeatures = StoryClusterer(restoring: Array(original.stories.reversed()))
		#expect(withFeatures.stories == original.stories)
		#expect(withoutFeatures.stories == original.stories)

		original.add([volcanoB])
		withFeatures.add([volcanoB])
		withoutFeatures.add([volcanoB])
		#expect(withFeatures.stories == original.stories)
		#expect(withoutFeatures.stories == original.stories)
		#expect(withFeatures.features(for: key("b")) == original.features(for: key("b")))
	}

	@Test func restoringDropsDuplicatesAndStaleFeatures() throws {
		let first = try #require(Story(id: "s1", members: [volcanoA]))
		let second = try #require(Story(id: "s2", members: [volcanoA, volcanoB]))
		let stale = MemberFeatures(embedderIdentifier: "old-model", vector: .dense([1]), entities: ["stale"])

		let clusterer = StoryClusterer(restoring: [first, second], features: [key("a"): stale])
		#expect(articleIDsByStory(clusterer.stories) == [["a"], ["b"]])
		let features = try #require(clusterer.features(for: key("a")))
		#expect(features.embedderIdentifier == clusterer.featuresIdentifier)
		#expect(clusterer.featuresIdentifier.hasPrefix(TFIDFEmbedder().identifier))
		#expect(!features.entities.contains("stale"))
	}

	@Test func restoredStoriesSkipMergeCheckUntilChanged() throws {
		let configuration = ClusteringConfiguration(joinThreshold: 0.99, mergeThreshold: 0.3)
		let storyA = try #require(Story(id: "local|a", members: [volcanoA]))
		let storyB = try #require(Story(id: "local|b", members: [volcanoB]))
		var clusterer = StoryClusterer(restoring: [storyA, storyB], configuration: configuration)
		#expect(clusterer.mergeConvergedStories().isEmpty)

		clusterer.add([volcanoCopy("a-again", feed: "feed-3", hours: 1)])
		#expect(!clusterer.mergeConvergedStories().isEmpty)
	}

	// MARK: - Similarity

	@Test func similarityRanksRelatedAboveUnrelated() throws {
		var clusterer = StoryClusterer()
		clusterer.add([volcanoA, bank, volcanoB])
		let related = try #require(clusterer.similarity(between: key("a"), and: key("b")))
		let unrelated = try #require(clusterer.similarity(between: key("a"), and: key("c")))
		#expect(related > 0.5)
		#expect(unrelated < 0.1)
		#expect(clusterer.similarity(between: key("a"), and: key("missing")) == nil)
	}

	@Test func entityWeightContributesToSimilarity() throws {
		let lhs = makeMember("x", feed: "feed-1", title: "Talks resume", lead: "Officials met with Varga in Budapest.", hours: 0)
		let rhs = makeMember("y", feed: "feed-2", title: "Weather improves", lead: "Sunny skies over Budapest, Varga noted.", hours: 1)

		var embeddingOnly = StoryClusterer(configuration: ClusteringConfiguration(embeddingWeight: 1))
		embeddingOnly.add([lhs, rhs])
		var entityOnly = StoryClusterer(configuration: ClusteringConfiguration(embeddingWeight: 0))
		entityOnly.add([lhs, rhs])

		let embeddingScore = try #require(embeddingOnly.similarity(between: key("x"), and: key("y")))
		let entityScore = try #require(entityOnly.similarity(between: key("x"), and: key("y")))
		#expect(entityScore > 0.99)
		#expect(embeddingScore < entityScore)
	}

	@Test func denseEmbedderFitsTheProtocol() {
		let embedder = KeywordEmbedder(keywords: ["volcano", "bank"])
		var clusterer = StoryClusterer(embedder: embedder, entityExtractor: NoEntityExtractor())
		clusterer.add([
			makeMember("v1", feed: "feed-1", title: "Volcano blows its top", hours: 0),
			makeMember("v2", feed: "feed-2", title: "Ash cloud spreads from volcano", hours: 1),
			makeMember("b1", feed: "feed-3", title: "Bank holds rates", hours: 2)
		])
		#expect(articleIDsByStory(clusterer.stories) == [["v1", "v2"], ["b1"]])
		#expect(clusterer.features(for: key("v1"))?.embedderIdentifier == "keyword-test/\(StoryClusterer.featuresVersion)")
	}
}
