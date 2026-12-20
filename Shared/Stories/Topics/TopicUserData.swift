//
//  TopicUserData.swift
//  Wireloom
//
//  The reader's topics and follows, saved as Topics.json in the app's data
//  folder, next to Stories.sqlite3. One small value read at launch and
//  written whole after each change, so a sync store could later hold the
//  same value without changing TopicStore.
//

import Foundation
import os
import RSCore
import StoryKit

/// Everything about topics that is the reader's own.
struct TopicUserData: Codable, Sendable, Hashable {

	static let currentVersion = 1

	var version = TopicUserData.currentVersion
	/// The reader's own topics.
	var customTopics: [StoryKit.Topic]
	/// IDs of followed topics, built-in and custom, sorted.
	var followedTopicIDs: [String]

	static let empty = TopicUserData(customTopics: [], followedTopicIDs: [])

	init(customTopics: [StoryKit.Topic], followedTopicIDs: [String]) {
		self.customTopics = customTopics
		self.followedTopicIDs = followedTopicIDs
	}

	init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? TopicUserData.currentVersion
		self.customTopics = try container.decodeIfPresent([StoryKit.Topic].self, forKey: .customTopics) ?? []
		self.followedTopicIDs = try container.decodeIfPresent([String].self, forKey: .followedTopicIDs) ?? []
	}
}

/// Reads and writes `TopicUserData` in the data folder.
@MainActor enum TopicUserDataFile {

	private static let fileName = "Topics.json"
	private static let unreadableFileName = "Topics-unreadable.json"
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "TopicUserDataFile")

	static var url: URL {
		AppConfig.dataFolder.appendingPathComponent(fileName)
	}

	/// The saved data, or empty data when there is none (first run) or it
	/// cannot be read. A file that cannot be read is kept aside as
	/// Topics-unreadable.json, so the next save does not lose it.
	static func load() -> TopicUserData {
		let url = self.url
		guard FileManager.default.fileExists(atPath: url.path) else {
			return .empty
		}
		do {
			return try JSONDecoder().decode(TopicUserData.self, from: Data(contentsOf: url))
		} catch {
			logger.error("TopicUserDataFile: could not read \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
			let unreadableURL = AppConfig.dataFolder.appendingPathComponent(unreadableFileName)
			try? FileManager.default.removeItem(at: unreadableURL)
			try? FileManager.default.moveItem(at: url, to: unreadableURL)
			return .empty
		}
	}

	static func save(_ userData: TopicUserData) {
		do {
			let encoder = JSONEncoder()
			encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
			let data = try encoder.encode(userData)
			try data.write(to: url, options: .atomic)
		} catch {
			logger.error("TopicUserDataFile: could not write \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
		}
	}
}
