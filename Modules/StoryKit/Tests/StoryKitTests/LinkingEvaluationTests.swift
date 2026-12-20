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

	static let sets = ["headlines", "headlines-tuning", "headlines-holdout"]

	/// Many outlets write headlines in Title Case. Clustering should not
	/// depend much on it.
	@Test func titleCaseHeadlinesClusterAboutAsWell() throws {
		let fixtures = try HeadlineFixtures.load("headlines-tuning")
		let titleCased = fixtures.members.map { member in
			StoryMember(accountID: member.accountID, articleID: member.articleID, feedID: member.feedID, title: Self.titleCased(member.title), leadText: member.leadText, language: member.language, date: member.date)
		}
		let original = PairwiseScore(stories: FixtureClustering.clusterer(fixtures.members, batchHours: nil).stories, eventsByArticleID: fixtures.eventsByArticleID)
		let changed = PairwiseScore(stories: FixtureClustering.clusterer(titleCased, batchHours: nil).stories, eventsByArticleID: fixtures.eventsByArticleID)
		print("EVAL headlines-tuning in Title Case: precision \(Self.rounded(changed.precision)) recall \(Self.rounded(changed.recall))")
		#expect(changed.precision >= original.precision - 0.05)
		#expect(changed.recall >= original.recall - 0.05)
	}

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

	/// "Wildfire near Santa Rosa forces thousands to evacuate" becomes
	/// "Wildfire Near Santa Rosa Forces Thousands to Evacuate".
	static func titleCased(_ title: String) -> String {
		let smallWords: Set<String> = ["a", "an", "the", "and", "or", "of", "to", "in", "on", "at", "for", "by", "as"]
		var words = [String]()
		for (index, word) in title.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
			let text = String(word)
			if index > 0 && smallWords.contains(text.lowercased()) {
				words.append(text)
			} else {
				words.append(text.prefix(1).uppercased() + text.dropFirst())
			}
		}
		return words.joined(separator: " ")
	}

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
