//
//  CloudKeyValueStore.swift
//  Wireloom
//
//  The one listener to iCloud key-value storage (NSUbiquitousKeyValueStore),
//  which topics (TopicStore) and saved stories (SavedStories) share. Each
//  registers while it syncs, that is while the app has an iCloud account, and
//  is told of every change once. Asking iCloud for changes is coalesced, so
//  both starting together asks once. See Technotes/Topics.md and
//  ReadingModel.md, Sync.
//

import Foundation
import os
import RSCore

@MainActor protocol CloudKeyValueStoreObserver: AnyObject {
	/// A change made elsewhere, the account changing, or the store over its
	/// quota (`NSUbiquitousKeyValueStoreChangeReasonKey`). `changedKeys` is
	/// what changed, when iCloud says.
	func cloudKeyValueStoreDidChange(reason: Int, changedKeys: [String]?)
}

@MainActor final class CloudKeyValueStore {

	static let shared = CloudKeyValueStore()

	/// What the store holds: the keys one concern looks after, and the rest as counts.
	struct Contents {
		var ownValues = [String: Data]()
		var otherKeyCount = 0
		var otherByteCount = 0
	}

	private let store = NSUbiquitousKeyValueStore.default
	private var observers = [WeakObserver]()
	private var hasAskedForChanges = false
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "CloudKeyValueStore")

	private struct WeakObserver {
		weak var observer: (any CloudKeyValueStoreObserver)?
	}

	/// Starts telling `observer` of changes. The first one starts the listening.
	func addObserver(_ observer: any CloudKeyValueStoreObserver) {
		observers.removeAll { $0.observer == nil || $0.observer === observer }
		if observers.isEmpty {
			NotificationCenter.default.addObserver(self, selector: #selector(storeDidChangeExternally(_:)), name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store)
		}
		observers.append(WeakObserver(observer: observer))
	}

	/// The last one to go stops the listening.
	func removeObserver(_ observer: any CloudKeyValueStoreObserver) {
		let hadObservers = !observers.isEmpty
		observers.removeAll { $0.observer == nil || $0.observer === observer }
		if hadObservers && observers.isEmpty {
			NotificationCenter.default.removeObserver(self, name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store)
		}
	}

	/// Asks iCloud for changes made elsewhere; they arrive later, as a
	/// change. Calls made together (topics and saved stories starting at
	/// once) ask once.
	func synchronize() {
		guard !hasAskedForChanges else {
			return
		}
		hasAskedForChanges = true
		if !store.synchronize() {
			Self.logger.info("CloudKeyValueStore: key-value storage is not available")
		}
		Task { @MainActor in
			self.hasAskedForChanges = false
		}
	}

	/// The store's values, split by `isOwnKey`.
	func contents(isOwnKey: (String) -> Bool) -> Contents {
		var contents = Contents()
		for (key, value) in store.dictionaryRepresentation {
			if isOwnKey(key), let data = value as? Data {
				contents.ownValues[key] = data
			} else {
				contents.otherKeyCount += 1
				contents.otherByteCount += key.utf8.count + Self.estimatedSize(of: value)
			}
		}
		return contents
	}

	func set(_ data: Data, forKey key: String) {
		store.set(data, forKey: key)
	}

	func removeObject(forKey key: String) {
		store.removeObject(forKey: key)
	}

	// Posted on a background thread.
	@objc nonisolated func storeDidChangeExternally(_ note: Notification) {
		let reason = (note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? NSNumber)?.intValue ?? NSUbiquitousKeyValueStoreServerChange
		let changedKeys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]
		Task { @MainActor in
			self.storeDidChange(reason: reason, changedKeys: changedKeys)
		}
	}
}

private extension CloudKeyValueStore {

	func storeDidChange(reason: Int, changedKeys: [String]?) {
		observers.removeAll { $0.observer == nil }
		// A copy: an observer may stop listening while told.
		let current = observers.compactMap(\.observer)
		for observer in current {
			observer.cloudKeyValueStoreDidChange(reason: reason, changedKeys: changedKeys)
		}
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
