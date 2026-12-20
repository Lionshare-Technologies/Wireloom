//
//  LinkingEvaluationTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

/// Prints how each fixture set clusters, and, when the environment variable
/// `STORYKIT_EVAL_DETAIL` names a set (or is `all`), every wrongly joined
/// story and wrongly split event, for diagnosing the engine.
@Suite struct LinkingEvaluationTests {

	static let sets = ["headlines", "headlines-tuning"]

	@Test func printScores() throws {
		let detail = ProcessInfo.processInfo.environment["STORYKIT_EVAL_DETAIL"] ?? ""
		for name in Self.sets {
			let fixtures = try HeadlineFixtures.load(name)
			for batchHours in [nil, 6.0] as [Double?] {
				let clusterer = FixtureClustering.clusterer(fixtures.members, batchHours: batchHours)
				let score = PairwiseScore(stories: clusterer.stories, eventsByArticleID: fixtures.eventsByArticleID)
				let batches = batchHours.map { "\($0)-hour batches" } ?? "single batch"
				print("EVAL \(name) \(batches): precision \(Self.rounded(score.precision)) recall \(Self.rounded(score.recall)), \(clusterer.stories.count) stories from \(fixtures.members.count) articles")
				let detailBatches = ProcessInfo.processInfo.environment["STORYKIT_EVAL_DETAIL_BATCHES"] != nil
				if (batchHours != nil) == detailBatches && (detail == name || detail == "all") {
					Self.printDetail(clusterer: clusterer, fixtures: fixtures)
				}
			}
		}
	}
}

private extension LinkingEvaluationTests {

	static func rounded(_ value: Double) -> String {
		String(Double(Int((value * 1000).rounded())) / 1000)
	}

	static func printDetail(clusterer: StoryClusterer, fixtures: HeadlineFixtures) {
		var storyIndexByArticleID = [String: Int]()
		for (index, story) in clusterer.stories.enumerated() {
			for member in story.members {
				storyIndexByArticleID[member.articleID] = index
			}
		}
		var membersByID = [String: StoryMember]()
		for member in fixtures.members {
			membersByID[member.articleID] = member
		}

		print("WRONGLY JOINED")
		for (index, story) in clusterer.stories.enumerated() {
			let events = Set(story.members.compactMap { fixtures.eventsByArticleID[$0.articleID] })
			guard events.count > 1 else {
				continue
			}
			print("  story \(index):")
			for member in story.members {
				print("    [\(fixtures.eventsByArticleID[member.articleID] ?? "?")] \(member.articleID) \(member.feedID): \(member.title)")
			}
		}

		print("WRONGLY SPLIT")
		var articleIDsByEvent = [String: [String]]()
		for (articleID, event) in fixtures.eventsByArticleID {
			articleIDsByEvent[event, default: []].append(articleID)
		}
		for event in articleIDsByEvent.keys.sorted() {
			let articleIDs = (articleIDsByEvent[event] ?? []).sorted()
			let storyIndexes = Set(articleIDs.compactMap { storyIndexByArticleID[$0] })
			guard storyIndexes.count > 1 else {
				continue
			}
			print("  event \(event):")
			for articleID in articleIDs {
				guard let member = membersByID[articleID] else {
					continue
				}
				var best = 0.0
				var bestOther = ""
				for other in articleIDs where storyIndexByArticleID[other] != storyIndexByArticleID[articleID] {
					if let value = clusterer.similarity(between: member.id, and: ArticleKey(accountID: "fixtures", articleID: other)), value > best {
						best = value
						bestOther = other
					}
				}
				print("    s\(storyIndexByArticleID[articleID] ?? -1) \(articleID) \(member.feedID) (best to other part \(rounded(best)) \(bestOther)): \(member.title)")
			}
		}
	}
}

/// Clusters fixtures the way the app does: oldest first, in batches of
/// `batchHours` (or all at once), with the merge pass after each batch.
enum FixtureClustering {

	static func clusterer(_ members: [StoryMember], batchHours: Double?, configuration: ClusteringConfiguration = .standard) -> StoryClusterer {
		var clusterer = StoryClusterer(configuration: configuration)
		let sorted = members.sorted { $0.date < $1.date }
		guard let batchHours, let firstDate = sorted.first?.date else {
			clusterer.add(sorted)
			clusterer.mergeConvergedStories()
			return clusterer
		}

		var batches = [Int: [StoryMember]]()
		for member in sorted {
			let batchIndex = Int(member.date.timeIntervalSince(firstDate) / (batchHours * 60 * 60))
			batches[batchIndex, default: []].append(member)
		}
		for batchIndex in batches.keys.sorted() {
			clusterer.add(batches[batchIndex] ?? [])
			clusterer.mergeConvergedStories()
		}
		return clusterer
	}
}
