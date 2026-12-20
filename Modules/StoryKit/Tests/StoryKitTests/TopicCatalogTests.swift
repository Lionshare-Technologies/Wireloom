//
//  TopicCatalogTests.swift
//  StoryKitTests
//
//  Checks the app's built-in topic catalog (Shared/Stories/Topics/TopicCatalog.json)
//  for mistakes, and measures how well it assigns topics to invented sample
//  articles (Resources/topic-samples.json).
//

import Foundation
import Testing
@testable import StoryKit

private struct TopicSamples: Decodable {

	struct Sample: Decodable {
		let id: String
		let title: String
		let lead: String
		/// Topics a reader would expect, without the "wl." prefix.
		let topics: [String]
		/// Topics that are not expected but would not be wrong either.
		let acceptable: [String]?
	}

	let samples: [Sample]

	static func load(_ name: String = "topic-samples") throws -> TopicSamples {
		guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources") else {
			throw CocoaError(.fileNoSuchFile)
		}
		return try JSONDecoder().decode(TopicSamples.self, from: Data(contentsOf: url))
	}
}

private func loadCatalog() throws -> TopicCatalog {
	// The catalog is an app resource; the tests read it from the source tree.
	let url = URL(fileURLWithPath: #filePath)
		.deletingLastPathComponent() // StoryKitTests
		.deletingLastPathComponent() // Tests
		.deletingLastPathComponent() // StoryKit
		.deletingLastPathComponent() // Modules
		.deletingLastPathComponent() // repository
		.appendingPathComponent("Shared/Stories/Topics/TopicCatalog.json")
	return try TopicCatalog(data: Data(contentsOf: url))
}

@Suite struct TopicCatalogTests {

	@Test func catalogHasNoProblems() throws {
		let catalog = try loadCatalog()
		#expect(catalog.version >= 1)
		#expect(catalog.topics.count >= 30)
		let problems = catalog.problems()
		#expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
		for topic in catalog.topics {
			#expect(topic.isBuiltIn)
			#expect((25...60).contains(topic.keywords.count), "\(topic.name) has \(topic.keywords.count) keywords")
			// Every keyword can be matched.
			let matcher = TopicMatcher(topics: [topic])
			for keyword in topic.keywords {
				#expect(!matcher.matchedKeywords(title: "", text: keyword).isEmpty, "\(topic.name): \"\(keyword)\" does not match itself")
			}
		}
	}

	@Test func catalogIsInNameOrder() throws {
		let names = try loadCatalog().topics.map(\.name)
		#expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
	}

	@Test func problemsAreFound() {
		let catalog = TopicCatalog(version: 1, topics: [
			Topic(id: "wl.a", name: "A", keywords: ["x", "shared"], minimumMatches: 3, isBuiltIn: true),
			Topic(id: "wl.a", name: "a", keywords: ["shared"], minimumMatches: 1, isBuiltIn: true),
			Topic(id: "b", name: "B", keywords: ["shared"], minimumMatches: 1, isBuiltIn: true),
			Topic(id: "wl.c", name: "C", keywords: ["shared"], minimumMatches: 1, isBuiltIn: true)
		])
		let problems = catalog.problems(maximumTopicsPerKeyword: 3)
		#expect(problems.contains("Duplicate id wl.a"))
		#expect(problems.contains { $0.hasPrefix("Duplicate name") })
		#expect(problems.contains("b does not start with wl."))
		#expect(problems.contains("wl.a needs 3 of 2 keywords"))
		#expect(problems.contains { $0.hasPrefix("\"shared\" is in 4 topics") })
	}

	/// The samples the catalog was tuned on.
	@Test func samplePrecisionAndRecall() throws {
		let (precision, recall) = try measure("topic-samples", minimumCount: 60)
		#expect(precision >= 0.9)
		#expect(recall >= 0.85)
	}

	/// Samples written after tuning and not used for it.
	@Test func heldOutPrecisionAndRecall() throws {
		let (precision, recall) = try measure("topic-samples-heldout", minimumCount: 30)
		#expect(precision >= 0.8)
		#expect(recall >= 0.7)
	}

	private func measure(_ fileName: String, minimumCount: Int) throws -> (precision: Double, recall: Double) {
		let catalog = try loadCatalog()
		let matcher = TopicMatcher(topics: catalog.topics)
		let samples = try TopicSamples.load(fileName).samples
		#expect(samples.count >= minimumCount)

		var truePositives = 0
		var falsePositives = 0
		var falseNegatives = 0
		var report = [String]()
		for sample in samples {
			let expected = Set(sample.topics.map { Topic.builtInIDPrefix + $0 })
			let acceptable = Set((sample.acceptable ?? []).map { Topic.builtInIDPrefix + $0 })
			let found = matcher.topicIDs(title: sample.title, text: sample.lead)
			let wrong = found.subtracting(expected).subtracting(acceptable)
			let missed = expected.subtracting(found)
			truePositives += found.intersection(expected).count
			falsePositives += wrong.count
			falseNegatives += missed.count
			if !wrong.isEmpty || !missed.isEmpty {
				let keywords = matcher.matchedKeywords(title: sample.title, text: sample.lead)
				let explained = wrong.sorted().map { "\($0) \(keywords[$0] ?? [])" }
				report.append("\(sample.id): wrong \(explained) missed \(missed.sorted())")
			}
		}
		let precision = Double(truePositives) / Double(max(1, truePositives + falsePositives))
		let recall = Double(truePositives) / Double(max(1, truePositives + falseNegatives))
		print("\(fileName): \(samples.count) articles, precision \(precision), recall \(recall) (TP \(truePositives), FP \(falsePositives), FN \(falseNegatives))")
		for line in report {
			print("  \(line)")
		}
		return (precision, recall)
	}

	@Test func guardSamplesGetNoWrongTopics() throws {
		let matcher = TopicMatcher(topics: try loadCatalog().topics)
		let samples = try TopicSamples.load().samples + TopicSamples.load("topic-samples-heldout").samples
		for sample in samples where sample.id.contains("guard-") {
			let allowed = Set((sample.topics + (sample.acceptable ?? [])).map { Topic.builtInIDPrefix + $0 })
			let found = matcher.topicIDs(title: sample.title, text: sample.lead)
			#expect(found.isSubset(of: allowed), "\(sample.id): \(found.subtracting(allowed).sorted())")
		}
	}

	/// Not a check: prints the topics of every clustering fixture headline
	/// (every other JSON file in Resources with an "articles" list), for
	/// reading through when the catalog changes.
	@Test func printFixtureHeadlineTopics() throws {
		struct File: Decodable {
			struct Article: Decodable {
				let id: String
				let title: String
				let lead: String
			}
			let articles: [Article]
		}
		let matcher = TopicMatcher(topics: try loadCatalog().topics)
		let directory = try #require(Bundle.module.url(forResource: "Resources", withExtension: nil))
		let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
		for url in urls.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
			guard !url.lastPathComponent.hasPrefix("topic-samples"), let file = try? JSONDecoder().decode(File.self, from: Data(contentsOf: url)) else {
				continue
			}
			var assigned = 0
			for article in file.articles {
				let found = matcher.topicIDs(title: article.title, text: article.lead)
				if !found.isEmpty {
					assigned += 1
				}
				let names = found.map { $0.replacingOccurrences(of: Topic.builtInIDPrefix, with: "") }.sorted()
				print("  \(article.id): \(names.joined(separator: ", ")) | \(article.title)")
			}
			print("\(url.lastPathComponent): \(assigned) of \(file.articles.count) headlines have a topic")
		}
	}
}
