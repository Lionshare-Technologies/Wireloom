//
//  SavedStoriesCloudStore.swift
//  Wireloom
//
//  Reads and writes the saved-story records in iCloud key-value storage,
//  which they share with topics (CloudKeyValueStore). What to write is worked
//  out by StoryKit (SavedStoryKeyValueFormat); SavedStories decides when.
//  See Technotes/ReadingModel.md, Sync.
//

import Foundation
import os
import RSCore
import StoryKit

@MainActor final class SavedStoriesCloudStore {

	/// Set when iCloud reports the store is over its quota. Nothing more is
	/// written until the next launch; the saves stay on this device.
	private(set) var isWritingSuspended = false

	private let store = CloudKeyValueStore.shared
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "SavedStoriesCloudStore")

	/// Asks iCloud for changes made elsewhere. They arrive later, as a change.
	func synchronize() {
		store.synchronize()
	}

	/// The records in the store.
	func remoteRecords() -> [String: SavedStorySyncRecord] {
		SavedStoryKeyValueFormat.decode(contents().ownValues)
	}

	/// Writes the records of `pushing` the store does not have yet, merged
	/// with what it has, within saved stories' share of the store.
	func push(_ pushing: [String: SavedStorySyncRecord]) {
		guard !isWritingSuspended else {
			return
		}
		let contents = contents()
		let plan = SavedStoryKeyValueFormat.plan(pushing: pushing, remote: contents.ownValues, otherKeyCount: contents.otherKeyCount, otherByteCount: contents.otherByteCount, now: Date())
		for key in plan.removals {
			store.removeObject(forKey: key)
		}
		for (key, data) in plan.writes {
			store.set(data, forKey: key)
		}
		if !plan.skippedKeys.isEmpty {
			Self.logger.error("SavedStoriesCloudStore: \(plan.skippedKeys.count, privacy: .public) saves left out to stay within the key-value storage limits")
		}
	}

	func suspendWriting() {
		isWritingSuspended = true
		Self.logger.error("SavedStoriesCloudStore: key-value storage is over its quota; saves stay on this device")
	}
}

private extension SavedStoriesCloudStore {

	func contents() -> CloudKeyValueStore.Contents {
		store.contents(isOwnKey: SavedStoryKeyValueFormat.isSavedStoryKey)
	}
}
