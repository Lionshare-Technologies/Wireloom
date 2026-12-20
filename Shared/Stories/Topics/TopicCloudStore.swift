//
//  TopicCloudStore.swift
//  Wireloom
//
//  Reads and writes the reader's topic records in iCloud key-value storage.
//  What to write is worked out by StoryKit (TopicKeyValueFormat); TopicStore
//  decides when. With iCloud signed out the store only keeps a local copy,
//  which does no harm. See Technotes/Topics.md, Sync.
//

import Foundation
import os
import RSCore
import StoryKit

@MainActor final class TopicCloudStore {

	/// Set when iCloud reports the store is over its quota. Nothing more is
	/// written until the next launch; the records stay on this device.
	private(set) var isWritingSuspended = false

	private let store = NSUbiquitousKeyValueStore.default
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "TopicCloudStore")

	/// Asks iCloud for changes made elsewhere. They arrive later, with
	/// `NSUbiquitousKeyValueStore.didChangeExternallyNotification`.
	func synchronize() {
		if !store.synchronize() {
			Self.logger.info("TopicCloudStore: key-value storage is not available")
		}
	}

	/// The records in the store.
	func remoteState() -> TopicSyncState {
		TopicKeyValueFormat.decode(contents().topicValues)
	}

	/// Writes the records of `pushing` the store does not have yet, merged
	/// with what it has, within its limits.
	func push(_ pushing: TopicSyncState) {
		guard !isWritingSuspended else {
			return
		}
		let contents = contents()
		let plan = TopicKeyValueFormat.plan(pushing: pushing, remote: contents.topicValues, otherKeyCount: contents.otherKeyCount, otherByteCount: contents.otherByteCount, now: Date())
		for key in plan.removals {
			store.removeObject(forKey: key)
		}
		for (key, data) in plan.writes {
			store.set(data, forKey: key)
		}
		if !plan.skippedKeys.isEmpty {
			Self.logger.error("TopicCloudStore: \(plan.skippedKeys.count, privacy: .public) records left out to stay within the key-value storage limits")
		}
	}

	func suspendWriting() {
		isWritingSuspended = true
		Self.logger.error("TopicCloudStore: key-value storage is over its quota; topic changes stay on this device")
	}
}

private extension TopicCloudStore {

	struct Contents {
		var topicValues = [String: Data]()
		var otherKeyCount = 0
		var otherByteCount = 0
	}

	func contents() -> Contents {
		var contents = Contents()
		for (key, value) in store.dictionaryRepresentation {
			if TopicKeyValueFormat.isTopicKey(key), let data = value as? Data {
				contents.topicValues[key] = data
			} else {
				contents.otherKeyCount += 1
				contents.otherByteCount += key.utf8.count + Self.estimatedSize(of: value)
			}
		}
		return contents
	}

	static func estimatedSize(of value: Any) -> Int {
		if let data = value as? Data {
			return data.count
		}
		if let string = value as? String {
			return string.utf8.count
		}
		return 64
	}
}
