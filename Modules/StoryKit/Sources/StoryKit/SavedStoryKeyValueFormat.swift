//
//  SavedStoryKeyValueFormat.swift
//  StoryKit
//
//  How saved stories are laid out in iCloud key-value storage, next to the
//  topics, and which writes bring it up to date within the share of the
//  store they may take. Pure: the app reads and writes the store. See
//  Technotes/ReadingModel.md, Sync.
//

import Foundation

public enum SavedStoryKeyValueFormat {

	/// Followed by a save ID; one value per save, a JSON record.
	public static let keyPrefix = "saved."

	/// The most saved stories may take of the store, tombstones included,
	/// so topics always keep the rest: 300 KB and 500 keys of 1 MB and 1,024.
	public static let shareLimits = KeyValueStoreBudget.Limits(keyCount: 500, byteCount: 300_000)

	public static func isSavedStoryKey(_ key: String) -> Bool {
		key.hasPrefix(keyPrefix)
	}

	/// The key for a save, or nil for an unusable save ID.
	public static func key(forSaveID saveID: String) -> String? {
		guard SavedStorySyncRecord.isValidSaveID(saveID) else {
			return nil
		}
		let key = keyPrefix + saveID
		return key.utf8.count <= KeyValueStoreBudget.maximumKeyBytes ? key : nil
	}

	/// The records in the store's saved-story keys. Other keys, malformed
	/// values and malformed records are ignored.
	public static func decode(_ values: [String: Data]) -> [String: SavedStorySyncRecord] {
		var records = [String: SavedStorySyncRecord]()
		for (key, data) in values where isSavedStoryKey(key) {
			let saveID = String(key.dropFirst(keyPrefix.count))
			guard SavedStorySyncRecord.isValidSaveID(saveID), let fields = TopicSyncJSON.decodeObject(from: data), let record = SavedStorySyncRecord(fields: fields) else {
				continue
			}
			records[saveID] = record
		}
		return records
	}

	public static func encodedRecord(_ record: SavedStorySyncRecord) -> Data {
		TopicSyncJSON.encodedData(.object(record.fields))
	}

	/// The writes that bring the store up to date with `pushing`.
	///
	/// - Parameters:
	///   - pushing: the records this device may send.
	///   - remote: the store's current saved-story keys and values.
	///   - otherKeyCount: how many keys the store holds besides these (topics).
	///   - otherByteCount: the bytes those keys and their values take.
	///
	/// What is written is the merge of the store's records and `pushing`, so
	/// a write never loses a record another device put there; nothing but
	/// old tombstones is ever removed. A tombstone is not written for a save
	/// the store never had. Writes that would take saved stories past
	/// `shareLimits`, or the store past its limits, are skipped, newest
	/// records first in line, so the oldest saves stay on this device only.
	public static func plan(pushing: [String: SavedStorySyncRecord], remote: [String: Data], otherKeyCount: Int = 0, otherByteCount: Int = 0, now: Date) -> SavedStoryKeyValuePlan {
		let remoteRecords = decode(remote)
		let desired = SavedStoriesState.prunedSyncRecords(SavedStoriesState.mergedSyncRecords(remoteRecords, pushing), now: now)

		var plan = SavedStoryKeyValuePlan()
		var budget = KeyValueStoreBudget(ownValues: remote.filter { isSavedStoryKey($0.key) }, otherKeyCount: otherKeyCount, otherByteCount: otherByteCount, ownLimits: shareLimits)

		// Tombstones old enough to forget.
		for (saveID, _) in remoteRecords where desired[saveID] == nil {
			guard let key = key(forSaveID: saveID), let data = remote[key] else {
				continue
			}
			plan.removals.append(key)
			budget.remove(key: key, existing: data)
		}
		plan.removals.sort()

		var candidates = [(key: String, data: Data, time: Double)]()
		for (saveID, record) in desired where remoteRecords[saveID] != record {
			guard let key = key(forSaveID: saveID) else {
				continue
			}
			if record.isTombstone && remote[key] == nil {
				continue
			}
			candidates.append((key, encodedRecord(record), record.modifiedTime))
		}
		candidates.sort { lhs, rhs in
			lhs.time != rhs.time ? lhs.time > rhs.time : lhs.key < rhs.key
		}

		for candidate in candidates {
			guard budget.admit(key: candidate.key, data: candidate.data, existing: remote[candidate.key]) else {
				plan.skippedKeys.append(candidate.key)
				continue
			}
			plan.writes[candidate.key] = candidate.data
		}
		return plan
	}
}

/// Changes to make to the key-value store.
public struct SavedStoryKeyValuePlan: Sendable, Hashable {
	public var writes = [String: Data]()
	public var removals = [String]()
	/// Writes left out to stay within the limits.
	public var skippedKeys = [String]()

	public var isEmpty: Bool {
		writes.isEmpty && removals.isEmpty
	}
}
