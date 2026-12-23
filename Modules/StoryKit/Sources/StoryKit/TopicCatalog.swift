//
//  TopicCatalog.swift
//  StoryKit
//

import Foundation

/// The built-in topics Wireloom ships, read from the app's TopicCatalog.json.
public struct TopicCatalog: Sendable {

	public let version: Int
	/// In name order. Every topic is built in.
	public let topics: [Topic]

	public static let empty = TopicCatalog(version: 0, topics: [])

	public init(version: Int, topics: [Topic]) {
		self.version = version
		self.topics = topics.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
	}

	/// Reads the catalog file format: `{ "version": 1, "topics": [{ "id",
	/// "name", "minimumMatches", "keywords" }] }`.
	public init(data: Data) throws {
		let file = try JSONDecoder().decode(File.self, from: data)
		let topics = file.topics.map { entry in
			Topic(id: entry.id, name: entry.name, keywords: entry.keywords, minimumMatches: entry.minimumMatches, isBuiltIn: true)
		}
		self.init(version: file.version, topics: topics)
	}

	/// Problems that make the catalog unfit to ship, in words; empty when it
	/// is fine. A keyword in more than `maximumTopicsPerKeyword` topics says too little.
	public func problems(maximumTopicsPerKeyword: Int = 3) -> [String] {
		var problems = [String]()
		var seenIDs = Set<String>()
		var seenNames = Set<String>()
		var topicNamesByKeyword = [String: [String]]()

		for topic in topics {
			if !seenIDs.insert(topic.id).inserted {
				problems.append("Duplicate id \(topic.id)")
			}
			if !seenNames.insert(TopicText.fold(topic.name)).inserted {
				problems.append("Duplicate name \(topic.name)")
			}
			if !topic.id.hasPrefix(Topic.builtInIDPrefix) {
				problems.append("\(topic.id) does not start with \(Topic.builtInIDPrefix)")
			}
			if topic.name.isEmpty {
				problems.append("\(topic.id) has no name")
			}
			if topic.keywords.isEmpty {
				problems.append("\(topic.id) has no keywords")
			}
			if topic.minimumMatches < 1 || topic.minimumMatches > topic.keywords.count {
				problems.append("\(topic.id) needs \(topic.minimumMatches) of \(topic.keywords.count) keywords")
			}
			for keyword in topic.keywords {
				topicNamesByKeyword[TopicText.fold(keyword), default: []].append(topic.name)
			}
		}
		for (keyword, names) in topicNamesByKeyword.sorted(by: { $0.key < $1.key }) where names.count > maximumTopicsPerKeyword {
			problems.append("\"\(keyword)\" is in \(names.count) topics: \(names.joined(separator: ", "))")
		}
		return problems
	}
}

private extension TopicCatalog {

	struct File: Decodable {
		let version: Int
		let topics: [Entry]
	}

	struct Entry: Decodable {
		let id: String
		let name: String
		let minimumMatches: Int
		let keywords: [String]
	}
}
