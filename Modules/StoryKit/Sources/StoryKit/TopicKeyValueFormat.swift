//
//  TopicKeyValueFormat.swift
//  StoryKit
//
//  How topic records are laid out in iCloud key-value storage
//  (NSUbiquitousKeyValueStore), and which writes bring it up to date within
//  its limits. Pure: the app reads and writes the store. See
//  Technotes/Topics.md, Sync.
//

import Foundation

public enum TopicKeyValueFormat {

	/// One value: a JSON object of follow records by topic ID.
	public static let followsKey = "topics.follows"
	/// Followed by a custom topic's ID; one value per custom topic, a JSON record.
	public static let customTopicKeyPrefix = "topics.custom."

	// The store's limits are 1 MB in all, 1 MB a value and 1,024 keys;
	// keys are at most 64 bytes. A little is kept back.
	public static let maximumKeyBytes = 64
	public static let maximumTotalBytes = 1_000_000
	public static let maximumValueBytes = 1_000_000
	public static let maximumKeyCount = 1_024

	public static func isTopicKey(_ key: String) -> Bool {
		key == followsKey || key.hasPrefix(customTopicKeyPrefix)
	}

	/// The key for a custom topic, or nil when it would be too long.
	public static func key(forCustomTopicID id: String) -> String? {
		let key = customTopicKeyPrefix + id
		return key.utf8.count <= maximumKeyBytes ? key : nil
	}

	/// The records in the store's topic keys. Other keys, malformed values
	/// and malformed records are ignored.
	public static func decode(_ values: [String: Data]) -> TopicSyncState {
		var state = TopicSyncState.empty
		if let data = values[followsKey], let object = TopicSyncJSON.decodeObject(from: data) {
			for (id, value) in object where TopicSyncState.isValidFollowID(id) {
				if case .object(let fields) = value, let record = TopicFollowRecord(fields: fields) {
					state.follows[id] = record
				}
			}
		}
		for (key, data) in values where key.hasPrefix(customTopicKeyPrefix) {
			let id = String(key.dropFirst(customTopicKeyPrefix.count))
			guard TopicSyncState.isValidCustomTopicID(id), let fields = TopicSyncJSON.decodeObject(from: data), let record = CustomTopicRecord(fields: fields) else {
				continue
			}
			state.customTopics[id] = record
		}
		return state
	}

	public static func encodedFollows(_ follows: [String: TopicFollowRecord]) -> Data {
		TopicSyncJSON.encodedData(.object(follows.mapValues { .object($0.fields) }))
	}

	public static func encodedRecord(_ record: CustomTopicRecord) -> Data {
		TopicSyncJSON.encodedData(.object(record.fields))
	}

	/// The writes that bring the store up to date with `pushing`.
	///
	/// - Parameters:
	///   - pushing: the records this device may send.
	///   - remote: the store's current topic keys and values.
	///   - otherKeyCount: how many keys the store holds besides topic keys.
	///   - otherByteCount: the bytes those keys and their values take.
	///
	/// What is written is the merge of the store's records and `pushing`, so a
	/// write never loses a record another device put there. Old tombstones
	/// are removed. Writes that would break the store's limits are skipped,
	/// newest records first in line, the follows before any topic.
	public static func plan(pushing: TopicSyncState, remote: [String: Data], otherKeyCount: Int = 0, otherByteCount: Int = 0, now: Date) -> TopicKeyValuePlan {
		let remoteState = decode(remote)
		let desired = remoteState.merged(with: pushing).pruned(now: now)

		var plan = TopicKeyValuePlan()
		var keyCount = otherKeyCount + remote.count
		var byteCount = otherByteCount + remote.reduce(0) { $0 + $1.key.utf8.count + $1.value.count }

		// Tombstones old enough to forget.
		for (id, _) in remoteState.customTopics where desired.customTopics[id] == nil {
			guard let key = key(forCustomTopicID: id), let data = remote[key] else {
				continue
			}
			plan.removals.append(key)
			keyCount -= 1
			byteCount -= key.utf8.count + data.count
		}
		plan.removals.sort()

		var candidates = [(key: String, data: Data, time: Double)]()
		if desired.follows != remoteState.follows, !(desired.follows.isEmpty && remote[followsKey] == nil) {
			candidates.append((followsKey, encodedFollows(desired.follows), .infinity))
		}
		for (id, record) in desired.customTopics where remoteState.customTopics[id] != record {
			guard let key = key(forCustomTopicID: id) else {
				continue
			}
			candidates.append((key, encodedRecord(record), record.modifiedTime))
		}
		candidates.sort { lhs, rhs in
			lhs.time != rhs.time ? lhs.time > rhs.time : lhs.key < rhs.key
		}

		for candidate in candidates {
			let existing = remote[candidate.key]
			let size = candidate.key.utf8.count + candidate.data.count
			let newKeyCount = keyCount + (existing == nil ? 1 : 0)
			let newByteCount = byteCount - (existing.map { candidate.key.utf8.count + $0.count } ?? 0) + size
			guard candidate.data.count <= maximumValueBytes, newKeyCount <= maximumKeyCount, newByteCount <= maximumTotalBytes else {
				plan.skippedKeys.append(candidate.key)
				continue
			}
			plan.writes[candidate.key] = candidate.data
			keyCount = newKeyCount
			byteCount = newByteCount
		}
		return plan
	}
}

/// Changes to make to the key-value store.
public struct TopicKeyValuePlan: Sendable, Hashable {
	public var writes = [String: Data]()
	public var removals = [String]()
	/// Writes left out to stay within the store's limits.
	public var skippedKeys = [String]()

	public var isEmpty: Bool {
		writes.isEmpty && removals.isEmpty
	}
}
