//
//  FixtureClusteringTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

/// Clusters the headline fixtures (Resources/headlines.json, see the README
/// there) and checks pairwise precision and recall against their event labels.
///
/// The asserted bounds sit a little below the measured values (see
/// `Technotes/StoryLinking.md`), so a change that makes linking worse fails.
/// The measured values are printed.
@Suite struct FixtureClusteringTests {

	static let minimumPrecision = 0.90
	static let minimumRecall = 0.90

	/// The larger sets: hard cases written for tuning, and a held-out set
	/// that was not looked at while tuning. Measured in one batch and in
	/// 6-hour batches; bounds are about 0.03 below the lower of the two.
	@Test(arguments: [
		("headlines-tuning", 0.64, 0.52),
		("headlines-holdout", 0.63, 0.43)
	])
	func largerSetsMeetPrecisionAndRecallBounds(name: String, minimumPrecision: Double, minimumRecall: Double) throws {
		let fixtures = try HeadlineFixtures.load(name)
		for batchHours in [nil, 6.0] as [Double?] {
			let clusterer = FixtureClustering.clusterer(fixtures.members, batchHours: batchHours)
			let score = PairwiseScore(stories: clusterer.stories, eventsByArticleID: fixtures.eventsByArticleID)
			#expect(score.precision >= minimumPrecision, "\(name), batches \(batchHours ?? 0)")
			#expect(score.recall >= minimumRecall, "\(name), batches \(batchHours ?? 0)")
		}
	}

	@Test func singleBatchMeetsPrecisionAndRecallBounds() throws {
		let fixtures = try HeadlineFixtures.load()
		let stories = cluster(fixtures.members, batchHours: nil)
		let score = PairwiseScore(stories: stories, eventsByArticleID: fixtures.eventsByArticleID)
		print("StoryKit fixtures, single batch: precision \(score.precision), recall \(score.recall), \(stories.count) stories from \(fixtures.members.count) articles")
		#expect(score.precision >= Self.minimumPrecision)
		#expect(score.recall >= Self.minimumRecall)
	}

	@Test(arguments: [24.0, 6.0])
	func incrementalBatchesMeetPrecisionAndRecallBounds(batchHours: Double) throws {
		let fixtures = try HeadlineFixtures.load()
		let stories = cluster(fixtures.members, batchHours: batchHours)
		let score = PairwiseScore(stories: stories, eventsByArticleID: fixtures.eventsByArticleID)
		print("StoryKit fixtures, \(batchHours)-hour batches: precision \(score.precision), recall \(score.recall), \(stories.count) stories")
		#expect(score.precision >= Self.minimumPrecision)
		#expect(score.recall >= Self.minimumRecall)
	}

	@Test func hardCasesStayApart() throws {
		let fixtures = try HeadlineFixtures.load()
		let stories = cluster(fixtures.members, batchHours: nil)
		let storyIDsByArticleID = Self.storyIDsByArticleID(stories)

		let pairsThatMustDiffer = [
			("fed-1", "ecb-1"),                 // Same topic and day, different central banks.
			("quake-cl-1", "quake-tr-1"),       // Two earthquakes a day apart.
			("orbis-cut-1", "orbis-phone-1"),   // Same company, unrelated events.
			("varga-flood-1", "varga-tax-1"),   // Same politician, unrelated events.
			("fed-1", "solo-7"),                // Explainer sharing the Fed's name.
			("quake-cl-1", "quake-cl-es-1"),    // Same event, different language.
			("pt-1", "pt-fr-1"),                // Same event, different language.
			("bridge-1", "bridge-4")            // Follow-up outside the window.
		]
		for (lhs, rhs) in pairsThatMustDiffer {
			#expect(storyIDsByArticleID[lhs] != nil)
			#expect(storyIDsByArticleID[lhs] != storyIDsByArticleID[rhs], "\(lhs) and \(rhs) should be in different stories")
		}
	}

	@Test func nearDuplicateWireCopyClustersTogether() throws {
		let fixtures = try HeadlineFixtures.load()
		let stories = cluster(fixtures.members, batchHours: nil)
		let storyIDsByArticleID = Self.storyIDsByArticleID(stories)
		let volcanoStoryID = try #require(storyIDsByArticleID["volcano-1"])
		#expect(storyIDsByArticleID["volcano-2"] == volcanoStoryID)
		#expect(storyIDsByArticleID["volcano-3"] == volcanoStoryID)
	}

	@Test func clusteringIsDeterministic() throws {
		let fixtures = try HeadlineFixtures.load()
		let first = cluster(fixtures.members, batchHours: 24)
		let second = cluster(Array(fixtures.members.reversed()), batchHours: 24)
		#expect(first == second)
	}
}

private extension FixtureClusteringTests {

	/// Adds members oldest first, in batches of `batchHours` (or all at once),
	/// running the merge pass after each batch.
	func cluster(_ members: [StoryMember], batchHours: Double?) -> [Story] {
		var clusterer = StoryClusterer()
		let sorted = members.sorted { $0.date < $1.date }
		guard let batchHours, let firstDate = sorted.first?.date else {
			clusterer.add(sorted)
			clusterer.mergeConvergedStories()
			return clusterer.stories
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
		return clusterer.stories
	}

	static func storyIDsByArticleID(_ stories: [Story]) -> [String: String] {
		var result = [String: String]()
		for story in stories {
			for member in story.members {
				result[member.articleID] = story.id
			}
		}
		return result
	}
}

/// Pairwise clustering scores: over all pairs of articles, precision is the
/// share of same-story pairs that share an event label, and recall is the
/// share of same-event pairs that ended up in the same story.
struct PairwiseScore {

	let precision: Double
	let recall: Double

	init(stories: [Story], eventsByArticleID: [String: String]) {
		var storyIndexByArticleID = [String: Int]()
		for (index, story) in stories.enumerated() {
			for member in story.members {
				storyIndexByArticleID[member.articleID] = index
			}
		}

		let articleIDs = eventsByArticleID.keys.sorted()
		var truePositives = 0
		var falsePositives = 0
		var falseNegatives = 0
		for (offset, lhs) in articleIDs.enumerated() {
			for rhs in articleIDs[(offset + 1)...] {
				let sameStory = storyIndexByArticleID[lhs] != nil && storyIndexByArticleID[lhs] == storyIndexByArticleID[rhs]
				let sameEvent = eventsByArticleID[lhs] == eventsByArticleID[rhs]
				if sameStory && sameEvent {
					truePositives += 1
				} else if sameStory {
					falsePositives += 1
				} else if sameEvent {
					falseNegatives += 1
				}
			}
		}

		let predictedPairs = truePositives + falsePositives
		let actualPairs = truePositives + falseNegatives
		self.precision = predictedPairs > 0 ? Double(truePositives) / Double(predictedPairs) : 1
		self.recall = actualPairs > 0 ? Double(truePositives) / Double(actualPairs) : 1
	}
}

/// The decoded fixture file.
struct HeadlineFixtures {

	let members: [StoryMember]
	let eventsByArticleID: [String: String]

	enum LoadError: Error {
		case missingResource
	}

	private struct File: Decodable {
		let baseDate: Date
		let articles: [Article]
	}

	private struct Article: Decodable {
		let id: String
		let event: String
		let feed: String
		let language: String
		let hours: Double
		let title: String
		let lead: String
	}

	/// Loads `Resources/<name>.json`.
	static func load(_ name: String = "headlines") throws -> HeadlineFixtures {
		guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources") else {
			throw LoadError.missingResource
		}
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .iso8601
		let file = try decoder.decode(File.self, from: Data(contentsOf: url))

		var members = [StoryMember]()
		var eventsByArticleID = [String: String]()
		for article in file.articles {
			members.append(StoryMember(
				accountID: "fixtures",
				articleID: article.id,
				feedID: article.feed,
				title: article.title,
				leadText: article.lead,
				language: article.language,
				date: file.baseDate.addingTimeInterval(article.hours * 60 * 60)
			))
			eventsByArticleID[article.id] = article.event
		}
		return HeadlineFixtures(members: members, eventsByArticleID: eventsByArticleID)
	}
}
