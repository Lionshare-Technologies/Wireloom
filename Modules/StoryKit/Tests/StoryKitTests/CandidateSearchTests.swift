//
//  CandidateSearchTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

/// The indexed candidate search must give exactly what the exhaustive search
/// gives: the same changes and merges after every call, and the same stories.
@Suite struct CandidateSearchTests {

	/// 0 means one batch.
	@Test(arguments: [0.0, 24.0, 6.0])
	func fixturesClusterTheSame(batchHours: Double) throws {
		let fixtures = try HeadlineFixtures.load()
		let indexed = ClusteringTrace(fixtures.members, batchHours: batchHours, search: .indexed)
		let exhaustive = ClusteringTrace(fixtures.members, batchHours: batchHours, search: .exhaustive)
		#expect(indexed == exhaustive)
		#expect(!indexed.stories.isEmpty)
	}

	@Test(arguments: [UInt64(1), 2, 3])
	func syntheticLibraryClustersTheSame(seed: UInt64) {
		let members = SyntheticHeadlines.members(count: 600, seed: seed)
		let configurations = [
			ClusteringConfiguration.standard,
			// A high join threshold founds more stories, so the merge pass does more.
			ClusteringConfiguration(joinThreshold: 0.6, mergeThreshold: 0.2)
		]
		for configuration in configurations {
			let indexed = ClusteringTrace(members, batchHours: 6, search: .indexed, configuration: configuration, removesSomeArticles: true)
			let exhaustive = ClusteringTrace(members, batchHours: 6, search: .exhaustive, configuration: configuration, removesSomeArticles: true)
			print("StoryKit candidate search, seed \(seed): \(indexed.stories.count) stories, \(indexed.mergeCount) merges")
			#expect(indexed == exhaustive)
			#expect(indexed.stories.contains { $0.sourceCount > 1 })
		}
	}

	@Test func mergeMatchesExhaustiveSearch() {
		let title = "Volcano erupts near Kestrel harbour in Norrland"
		let members = [
			makeMember("a1", feed: "feed-a", title: title, hours: 0),
			makeMember("a2", feed: "feed-a", title: title, hours: 1),
			makeMember("b1", feed: "feed-b", title: title, hours: 2)
		]
		for search in [StoryClusterer.CandidateSearch.indexed, .exhaustive] {
			var clusterer = StoryClusterer()
			clusterer.candidateSearch = search
			clusterer.add(members)
			let merges = clusterer.mergeConvergedStories()
			#expect(merges == [StoryMerge(survivingStoryID: "local|a1", absorbedStoryID: "local|a2")])
			#expect(articleIDsByStory(clusterer.stories) == [["a1", "a2", "b1"]])
		}
	}

	@Test func denseVectorsUseExhaustiveSearch() {
		let members = [
			makeMember("a", feed: "feed-1", title: "Volcano erupts", hours: 0),
			makeMember("b", feed: "feed-2", title: "Eruption: volcano", hours: 1),
			makeMember("c", feed: "feed-3", title: "Bank holds rates", hours: 2)
		]
		var results = [[[String]]]()
		for search in [StoryClusterer.CandidateSearch.indexed, .exhaustive] {
			var clusterer = StoryClusterer(embedder: KeywordEmbedder(keywords: ["volcano", "bank"]), entityExtractor: NoEntityExtractor())
			clusterer.candidateSearch = search
			clusterer.add(members)
			clusterer.mergeConvergedStories()
			results.append(articleIDsByStory(clusterer.stories))
		}
		#expect(results[0] == results[1])
	}
}

/// Everything a run of the engine reports, call by call.
private struct ClusteringTrace: Equatable {

	var changes = [StoryChanges]()
	var merges = [[StoryMerge]]()
	var removedStories = [[Story]]()
	var stories = [Story]()

	var mergeCount: Int {
		merges.reduce(0) { $0 + $1.count }
	}

	/// Adds members oldest first in batches of `batchHours` (all at once for
	/// 0), running the merge pass after each. With `removesSomeArticles`,
	/// every fifth batch also removes a few articles and closes stories that
	/// left the window, as the app does.
	init(_ members: [StoryMember], batchHours: Double, search: StoryClusterer.CandidateSearch, configuration: ClusteringConfiguration = .standard, removesSomeArticles: Bool = false) {
		var clusterer = StoryClusterer(configuration: configuration)
		clusterer.candidateSearch = search

		let sorted = members.sorted { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date < rhs.date
			}
			return lhs.id < rhs.id
		}
		var batches = [[StoryMember]]()
		if batchHours > 0, let firstDate = sorted.first?.date {
			var batchesByIndex = [Int: [StoryMember]]()
			for member in sorted {
				let batchIndex = Int(member.date.timeIntervalSince(firstDate) / (batchHours * 60 * 60))
				batchesByIndex[batchIndex, default: []].append(member)
			}
			batches = batchesByIndex.keys.sorted().compactMap { batchesByIndex[$0] }
		} else {
			batches = [sorted]
		}

		for (batchNumber, batch) in batches.enumerated() {
			changes.append(clusterer.add(batch))
			merges.append(clusterer.mergeConvergedStories())

			guard removesSomeArticles, batchNumber % 5 == 4, let newestDate = batch.last?.date else {
				continue
			}
			let removedKeys = Set(batch.enumerated().filter { $0.offset % 7 == 0 }.map { $0.element.id })
			changes.append(clusterer.removeArticles(removedKeys))
			merges.append(clusterer.mergeConvergedStories())
			removedStories.append(clusterer.removeStories(endingBefore: newestDate.addingTimeInterval(-configuration.window)))
		}
		stories = clusterer.stories
	}
}

/// Made-up headlines with deterministic randomness: many events, each with
/// its own names and word, reported by a few feeds over five days, with
/// common words shared by everything.
private enum SyntheticHeadlines {

	static let commonWords = ["government", "report", "officials", "market", "city", "plan", "week", "police", "court", "company", "election", "minister", "energy", "prices", "storm", "talks", "deal", "vote", "budget", "health"]
	static let names = ["Alder", "Brenna", "Castell", "Dorian", "Elsworth", "Farrow", "Galen", "Halvard", "Ingram", "Juniper", "Kestrel", "Lomax", "Marlow", "Norrland", "Oakhurst", "Pellam", "Quarry", "Rowan", "Selwyn", "Tamsin"]
	static let eventWords = ["flood", "strike", "merger", "verdict", "outage", "eruption", "recall", "summit", "protest", "tariff", "drought", "wildfire", "lawsuit", "bailout", "landslide"]
	static let eventCount = 60
	static let feedCount = 8

	static func members(count: Int, seed: UInt64) -> [StoryMember] {
		var generator = SeededGenerator(state: seed)
		var members = [StoryMember]()
		for index in 0..<count {
			let event = Int.random(in: 0..<eventCount, using: &generator)
			let firstName = names[event % names.count]
			let secondName = names[(event * 7 + 3) % names.count]
			let eventWord = eventWords[event % eventWords.count]
			let common = (0..<4).map { _ in commonWords[Int.random(in: 0..<commonWords.count, using: &generator)] }

			let title = "\(common[0].capitalized) \(eventWord) as \(firstName) and \(secondName) \(common[1])"
			let lead = "The \(common[2]) said \(firstName) would \(common[3]) the \(eventWord)."
			let languages: [String?] = ["en", "en", "en", "en", nil, "fr"]
			let language = languages[Int.random(in: 0..<languages.count, using: &generator)]
			// Each event happens around its own time, so some fall outside the window of others.
			let hours = Double(event % 30) * 4 + Double.random(in: 0..<12, using: &generator)
			let feed = "feed-\(Int.random(in: 0..<feedCount, using: &generator))"

			members.append(makeMember("s\(index)", feed: feed, title: title, lead: lead, language: language, hours: hours))
		}
		return members
	}
}

/// A linear congruential generator, so the synthetic headlines are the same on every run.
private struct SeededGenerator: RandomNumberGenerator {

	var state: UInt64

	mutating func next() -> UInt64 {
		state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
		return state
	}
}
