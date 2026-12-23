//
//  TopicUserData.swift
//  Wireloom
//
//  The reader's topics and follows, saved as Topics.json in the app's data
//  folder, next to Stories.sqlite3. The file holds the same records as
//  iCloud (StoryKit's TopicUserData), with their dates and tombstones, and
//  is what the app shows. See Technotes/Topics.md, Sync.
//

import Foundation
import os
import RSCore
import StoryKit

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
	/// `needsSave` is true when the file was in an older format.
	static func load() -> (userData: TopicUserData, needsSave: Bool) {
		let url = self.url
		guard FileManager.default.fileExists(atPath: url.path) else {
			return (.empty, false)
		}
		do {
			let (userData, wasConverted) = try TopicUserData.read(Data(contentsOf: url), now: Date())
			if wasConverted {
				logger.info("TopicUserDataFile: converted \(fileName, privacy: .public) to version \(TopicUserData.currentVersion, privacy: .public)")
			}
			return (userData, wasConverted)
		} catch {
			logger.error("TopicUserDataFile: could not read \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
			let unreadableURL = AppConfig.dataFolder.appendingPathComponent(unreadableFileName)
			try? FileManager.default.removeItem(at: unreadableURL)
			try? FileManager.default.moveItem(at: url, to: unreadableURL)
			return (.empty, false)
		}
	}

	static func save(_ userData: TopicUserData) {
		do {
			try userData.encoded().write(to: url, options: .atomic)
		} catch {
			logger.error("TopicUserDataFile: could not write \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
		}
	}
}
