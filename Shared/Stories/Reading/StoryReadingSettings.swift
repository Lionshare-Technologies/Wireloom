//
//  StoryReadingSettings.swift
//  Wireloom
//
//  The notifications and the one setting of the reading model: new stories,
//  the dot and saved stories (Technotes/ReadingModel.md), and the JSON files
//  that keep the model's state on this device.
//

import Foundation
import os
import RSCore
import StoryKit

extension Notification.Name {
	/// Posted on the main actor when a list's dot, its new stories, its
	/// "New since your last visit" story or its count of stories that arrived
	/// while scrolled down may have changed, and when `storyDotScope` changes.
	static let StoryListVisitsDidChange = Notification.Name("StoryListVisitsDidChange")
	/// Posted on the main actor when a story is saved or unsaved, when Notify
	/// Me of Updates changes, and when a saved story's update is seen.
	static let SavedStoriesDidChange = Notification.Name("SavedStoriesDidChange")
}

extension StorySettings {

	private static let storyDotScopeKey = "storyDotScope"

	/// Which new stories light the Stories and Coverage Gaps dots. One setting
	/// for both lists; The Current Filter by default.
	static var storyDotScope: StoryDotScope {
		get {
			guard let rawValue = UserDefaults.standard.string(forKey: storyDotScopeKey) else {
				return .standard
			}
			return StoryDotScope(rawValue: rawValue) ?? .standard
		}
		set {
			guard newValue != storyDotScope else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: storyDotScopeKey)
			StoryListVisits.shared.dotScopeDidChange()
		}
	}
}

extension StoryFeedKind {

	/// The list's name in the stored entry times and in the markers' keys.
	/// Never changes.
	var readingListID: String {
		switch self {
		case .stories:
			"stories"
		case .coverageGaps:
			"coverageGaps"
		}
	}

	static let allKinds: [StoryFeedKind] = [.stories, .coverageGaps]
}

extension SmartFeedsController {

	/// The hook for the Stories and Coverage Gaps tabs (iOS) and sidebar rows
	/// (Mac), which show a dot, and no number, while their lists have new
	/// stories: true or false for those two, nil for anything else. Changes
	/// are posted as `StoryListVisitsDidChange`.
	func newStoriesDot(for object: Any?) -> Bool? {
		guard let kind = storyFeedKind(of: object) else {
			return nil
		}
		return StoryListVisits.shared.hasNewStories(in: kind)
	}
}

/// A Codable value kept as a JSON file in the data folder, next to
/// Stories.sqlite3. A file that cannot be read is moved aside with
/// "-unreadable" in its name, so the next save does not lose it.
@MainActor struct StoryReadingFile<Value: Codable> {

	let fileName: String

	private static var logger: Logger {
		Logger(subsystem: Logger.nnwSubsystem, category: "StoryReadingFile")
	}

	var url: URL {
		AppConfig.dataFolder.appendingPathComponent(fileName)
	}

	var exists: Bool {
		FileManager.default.fileExists(atPath: url.path)
	}

	/// The stored value; nil when there is no file or it cannot be read.
	func load() -> Value? {
		guard exists else {
			return nil
		}
		let name = fileName
		do {
			return try JSONDecoder().decode(Value.self, from: Data(contentsOf: url))
		} catch {
			Self.logger.error("StoryReadingFile: could not read \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
			let unreadableURL = AppConfig.dataFolder.appendingPathComponent((fileName as NSString).deletingPathExtension + "-unreadable.json")
			try? FileManager.default.removeItem(at: unreadableURL)
			try? FileManager.default.moveItem(at: url, to: unreadableURL)
			return nil
		}
	}

	func save(_ value: Value) {
		let name = fileName
		do {
			try JSONEncoder().encode(value).write(to: url, options: .atomic)
		} catch {
			Self.logger.error("StoryReadingFile: could not write \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
		}
	}
}
