//
//  TopicCloudStore.swift
//  Wireloom
//
//  Reads and writes the reader's topic records in iCloud key-value storage.
//  What to write is worked out by StoryKit (TopicKeyValueFormat); TopicStore
//  decides when. The store is shared with saved stories (CloudKeyValueStore).
//  With iCloud signed out the store only keeps a local copy, which does no
//  harm. See Technotes/Topics.md, Sync.
//

import Foundation
import os
import RSCore
import StoryKit

@MainActor final class TopicCloudStore {

	/// Set when iCloud reports the store is over its quota. Nothing more is
	/// written until the next launch; the records stay on this device.
	private(set) var isWritingSuspended = false

	private let store = CloudKeyValueStore.shared
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "TopicCloudStore")

	/// Asks iCloud for changes made elsewhere. They arrive later, with
	/// `NSUbiquitousKeyValueStore.didChangeExternallyNotification`.
	func synchronize() {
		store.synchronize()
	}

	/// The records in the store.
	func remoteState() -> TopicSyncState {
		TopicKeyValueFormat.decode(contents().ownValues)
	}

	/// Writes the records of `pushing` the store does not have yet, merged
	/// with what it has, within its limits.
	func push(_ pushing: TopicSyncState) {
		guard !isWritingSuspended else {
			return
		}
		let contents = contents()
		let plan = TopicKeyValueFormat.plan(pushing: pushing, remote: contents.ownValues, otherKeyCount: contents.otherKeyCount, otherByteCount: contents.otherByteCount, now: Date())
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

	func contents() -> CloudKeyValueStore.Contents {
		store.contents(isOwnKey: TopicKeyValueFormat.isTopicKey)
	}
}
