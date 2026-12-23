//
//  TopicSyncState.swift
//  StoryKit
//
//  The reader's follows and custom topics as records, the merge of two such
//  states, and the local file that holds them. See Technotes/Topics.md, Sync.
//

import Foundation

/// Every follow and custom topic record one side (this device, or iCloud) holds.
public struct TopicSyncState: Sendable, Hashable {

	/// Follow records by topic ID, built in or custom. Includes IDs this
	/// version does not know (a newer catalog, or a custom topic whose record
	/// has not arrived yet); they are kept, never shown.
	public var follows: [String: TopicFollowRecord]
	/// Custom topic records by topic ID ("user." and a UUID), deleted ones included.
	public var customTopics: [String: CustomTopicRecord]

	public static let empty = TopicSyncState(follows: [:], customTopics: [:])

	/// How long an unfollow or a deletion is remembered. A device that comes
	/// back after longer than this, with an older state, can bring back what
	/// it still has.
	public static let tombstoneRetention: TimeInterval = 90 * 24 * 60 * 60

	public init(follows: [String: TopicFollowRecord], customTopics: [String: CustomTopicRecord]) {
		self.follows = follows
		self.customTopics = customTopics
	}

	// MARK: - Merging

	/// For each topic, the record that wins (`TopicSyncRecord.wins(over:)`).
	/// Commutative, associative and idempotent.
	public static func merge(local: TopicSyncState, remote: TopicSyncState) -> TopicSyncState {
		TopicSyncState(follows: mergeRecords(local.follows, remote.follows), customTopics: mergeRecords(local.customTopics, remote.customTopics))
	}

	public func merged(with other: TopicSyncState) -> TopicSyncState {
		Self.merge(local: self, remote: other)
	}

	/// Without tombstones last changed more than `retention` before `now`.
	public func pruned(now: Date, retention: TimeInterval = TopicSyncState.tombstoneRetention) -> TopicSyncState {
		let horizon = now.timeIntervalSince1970 - retention
		return TopicSyncState(
			follows: follows.filter { !($0.value.isTombstone && $0.value.modifiedTime < horizon) },
			customTopics: customTopics.filter { !($0.value.isTombstone && $0.value.modifiedTime < horizon) }
		)
	}

	/// Only the records changed after `time`.
	public func changed(after time: Double) -> TopicSyncState {
		TopicSyncState(follows: follows.filter { $0.value.modifiedTime > time }, customTopics: customTopics.filter { $0.value.modifiedTime > time })
	}

	// MARK: - What the reader sees

	/// IDs followed, known to this version or not.
	public var followedTopicIDs: Set<String> {
		Set(follows.filter { $0.value.isFollowed }.keys)
	}

	/// Custom topics that exist, unordered.
	public var liveCustomTopics: [Topic] {
		customTopics.compactMap { id, record in
			record.topic(id: id)
		}
	}

	// MARK: - Local changes

	/// Follows or unfollows a topic. Does nothing when already so.
	public mutating func setFollowed(_ isFollowed: Bool, topicID: String, now: Date) {
		let previous = follows[topicID]
		if let previous, previous.isUnderstood, previous.isFollowed == isFollowed {
			return
		}
		guard isFollowed || previous != nil else {
			return
		}
		follows[topicID] = TopicFollowRecord(isFollowed: isFollowed, modifiedTime: Self.nextModifiedTime(after: previous?.modifiedTime, now: now), keeping: previous)
	}

	/// Adds or replaces a custom topic's definition.
	public mutating func saveCustomTopic(_ topic: Topic, now: Date) {
		guard Self.isValidCustomTopicID(topic.id) else {
			return
		}
		let previous = customTopics[topic.id]
		customTopics[topic.id] = CustomTopicRecord(topic: topic, modifiedTime: Self.nextModifiedTime(after: previous?.modifiedTime, now: now), keeping: previous)
	}

	/// Deletes a custom topic and unfollows it.
	public mutating func deleteCustomTopic(id: String, now: Date) {
		guard Self.isValidCustomTopicID(id) else {
			return
		}
		let previous = customTopics[id]
		customTopics[id] = CustomTopicRecord.tombstone(modifiedTime: Self.nextModifiedTime(after: previous?.modifiedTime, now: now))
		setFollowed(false, topicID: id, now: now)
	}

	/// The time for a local change: now, in whole milliseconds, but always
	/// after the record it replaces. A change made after seeing another
	/// device's record therefore wins over it even when this device's clock
	/// is behind.
	public static func nextModifiedTime(after previous: Double?, now: Date) -> Double {
		let current = (now.timeIntervalSince1970 * 1000).rounded() / 1000
		guard let previous, previous.isFinite else {
			return current
		}
		let afterPrevious = ((previous * 1000).rounded(.down) + 1) / 1000
		return max(current, afterPrevious > previous ? afterPrevious : previous.nextUp)
	}

	/// "user." and more, at most 50 bytes in all, so the key-value store key fits.
	public static func isValidCustomTopicID(_ id: String) -> Bool {
		id.hasPrefix(Topic.customIDPrefix) && id.utf8.count > Topic.customIDPrefix.utf8.count && TopicKeyValueFormat.key(forCustomTopicID: id) != nil
	}

	static func isValidFollowID(_ id: String) -> Bool {
		!id.isEmpty && id.utf8.count <= 200
	}
}

extension TopicSyncState {

	/// For each ID, the record that wins. Also merges saved stories' records.
	static func mergeRecords<Record: TopicSyncRecord>(_ lhs: [String: Record], _ rhs: [String: Record]) -> [String: Record] {
		var merged = lhs
		for (id, record) in rhs {
			if let existing = merged[id] {
				if !existing.wins(over: record) {
					merged[id] = record
				}
			} else {
				merged[id] = record
			}
		}
		return merged
	}
}

// MARK: - The local file

/// Everything about topics that is the reader's own, as saved in Topics.json:
/// the records, and what sync needs to remember about the iCloud account.
public struct TopicUserData: Sendable, Hashable {

	public static let currentVersion = 2

	public var state: TopicSyncState
	/// Set when the iCloud account changed after this device had synced with
	/// one: records last changed before then are not sent to the new account.
	public var accountChangeCutoff: Double?
	/// Whether this device has received data from the current iCloud account.
	public var hasSyncedWithAccount: Bool

	public static let empty = TopicUserData(state: .empty)

	public init(state: TopicSyncState, accountChangeCutoff: Double? = nil, hasSyncedWithAccount: Bool = false) {
		self.state = state
		self.accountChangeCutoff = accountChangeCutoff
		self.hasSyncedWithAccount = hasSyncedWithAccount
	}

	/// The records that may be sent to iCloud.
	public var pushableState: TopicSyncState {
		guard let accountChangeCutoff else {
			return state
		}
		return state.changed(after: accountChangeCutoff)
	}

	/// The iCloud account changed (or was signed out of). What this device
	/// holds stays here; if it came from an account, it is not sent to the next one.
	public mutating func accountDidChange(now: Date) {
		if hasSyncedWithAccount {
			accountChangeCutoff = TopicSyncState.nextModifiedTime(after: nil, now: now)
		}
		hasSyncedWithAccount = false
	}

	// MARK: Reading and writing

	private enum Key {
		static let version = "version"
		static let follows = "follows"
		static let customTopics = "customTopics"
		static let followedTopicIDs = "followedTopicIDs"
		static let accountChangeCutoff = "accountChangeCutoff"
		static let hasSyncedWithAccount = "hasSyncedWithAccount"
	}

	public enum ReadError: Error {
		case notAnObject
	}

	/// Reads Topics.json. Version 1 (no dates, written by 1.1 alphas) is
	/// converted, every follow and custom topic dated `now`; `wasConverted`
	/// is then true and the file should be saved. Malformed records are skipped.
	public static func read(_ data: Data, now: Date) throws -> (userData: TopicUserData, wasConverted: Bool) {
		guard let object = TopicSyncJSON.decodeObject(from: data) else {
			throw ReadError.notAnObject
		}
		let version = object[Key.version]?.integerValue ?? 1
		if version < 2 {
			return (convertVersion1(object, now: now), true)
		}

		var state = TopicSyncState.empty
		if case .object(let follows)? = object[Key.follows] {
			for (id, value) in follows where TopicSyncState.isValidFollowID(id) {
				if case .object(let fields) = value, let record = TopicFollowRecord(fields: fields) {
					state.follows[id] = record
				}
			}
		}
		if case .object(let customTopics)? = object[Key.customTopics] {
			for (id, value) in customTopics where TopicSyncState.isValidCustomTopicID(id) {
				if case .object(let fields) = value, let record = CustomTopicRecord(fields: fields) {
					state.customTopics[id] = record
				}
			}
		}
		let cutoff = object[Key.accountChangeCutoff]?.numberValue.flatMap { $0.isFinite ? $0 : nil }
		let hasSynced = object[Key.hasSyncedWithAccount]?.boolValue ?? false
		return (TopicUserData(state: state, accountChangeCutoff: cutoff, hasSyncedWithAccount: hasSynced), false)
	}

	/// The file's contents: pretty JSON, keys sorted.
	public func encoded() -> Data {
		var object: [String: TopicSyncJSON] = [
			Key.version: .number(Double(Self.currentVersion)),
			Key.follows: .object(state.follows.mapValues { .object($0.fields) }),
			Key.customTopics: .object(state.customTopics.mapValues { .object($0.fields) }),
			Key.hasSyncedWithAccount: .bool(hasSyncedWithAccount)
		]
		if let accountChangeCutoff {
			object[Key.accountChangeCutoff] = .number(accountChangeCutoff)
		}
		return TopicSyncJSON.encodedData(.object(object), pretty: true)
	}

	private static func convertVersion1(_ object: [String: TopicSyncJSON], now: Date) -> TopicUserData {
		let time = TopicSyncState.nextModifiedTime(after: nil, now: now)
		var state = TopicSyncState.empty
		// Topics one by one, so one bad topic does not lose the others.
		if case .array(let topics)? = object[Key.customTopics] {
			for value in topics {
				guard let topicData = try? JSONEncoder().encode(value), let topic = try? JSONDecoder().decode(Topic.self, from: topicData) else {
					continue
				}
				guard !topic.isBuiltIn, TopicSyncState.isValidCustomTopicID(topic.id), !topic.name.isEmpty else {
					continue
				}
				state.customTopics[topic.id] = CustomTopicRecord(topic: topic, modifiedTime: time)
			}
		}
		if case .array(let ids)? = object[Key.followedTopicIDs] {
			for id in ids.compactMap(\.stringValue) where TopicSyncState.isValidFollowID(id) {
				state.follows[id] = TopicFollowRecord(isFollowed: true, modifiedTime: time)
			}
		}
		return TopicUserData(state: state)
	}
}
