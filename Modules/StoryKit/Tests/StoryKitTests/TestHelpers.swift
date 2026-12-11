//
//  TestHelpers.swift
//  StoryKitTests
//

import Foundation
import StoryKit

let referenceDate = Date(timeIntervalSince1970: 1_772_409_600) // 2026-03-02T00:00:00Z

func makeMember(_ articleID: String, feed: String, title: String, lead: String = "", language: String? = "en", hours: Double, account: String = "local") -> StoryMember {
	StoryMember(
		accountID: account,
		articleID: articleID,
		feedID: feed,
		title: title,
		leadText: lead,
		language: language,
		date: referenceDate.addingTimeInterval(hours * 60 * 60)
	)
}

func key(_ articleID: String, account: String = "local") -> ArticleKey {
	ArticleKey(accountID: account, articleID: articleID)
}

/// The article IDs of each story, in story order, for comparing results.
func articleIDsByStory(_ stories: [Story]) -> [[String]] {
	stories.map { story in
		story.members.map(\.articleID)
	}
}

/// A label map for coverage tests: feed ID to political-5 position ID.
func politicalLabels(_ positionsByFeed: [String: String]) -> [String: LeanLabel] {
	positionsByFeed.mapValues { LeanLabel(axisID: LeanAxis.political5ID, positionID: $0) }
}

/// A fixed dense embedder that marks which keywords appear, standing in for a
/// sentence-embedding model.
struct KeywordEmbedder: TextEmbedder {

	let identifier = "keyword-test"
	let keywords: [String]

	func vector(title: String, leadText: String, language: String?) -> TextVector? {
		let text = (title + " " + leadText).lowercased()
		var values = keywords.map { text.contains($0) ? 1.0 : 0.0 }
		values.append(0.1)
		return .dense(values)
	}

	mutating func addToCorpus(_ vector: TextVector) {}

	mutating func removeFromCorpus(_ vector: TextVector) {}

	func comparableVector(for vector: TextVector) -> TextVector {
		vector
	}
}

/// An entity extractor that finds nothing, to isolate the embedding part of similarity.
struct NoEntityExtractor: EntityExtractor {

	func entities(title: String, leadText: String, language: String?) -> Set<String> {
		[]
	}
}
