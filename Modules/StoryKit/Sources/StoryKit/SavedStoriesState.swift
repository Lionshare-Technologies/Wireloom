//
//  SavedStoriesState.swift
//  StoryKit
//
//  The stories the reader saved (Technotes/ReadingModel.md, Saved stories).
//  A save belongs to a story, not to an article: it follows the story when the
//  story's lead article changes, and when the story is merged into another.
//
//  Two kinds of record: what this device knows of its saved stories, by story
//  ID (SavedStoryRecord: Notify Me of Updates, the sources seen, the articles
//  seen), and the synced records, by save ID (SavedStorySyncRecord), which
//  name each save's articles so other devices can find their own story for
//  it. Stars have nothing to do with saves.
//

import Foundation

/// One saved story on this device.
public struct SavedStoryRecord: Sendable, Hashable, Codable {

	public var storyID: String
	public var savedAt: Date
	/// The synced records this save stands for. Usually one; more when two
	/// saved stories merged here, or the story was saved on two devices.
	/// Empty only in a file written before saves synced, until the story is
	/// found again and given a record.
	public var saveIDs: Set<String>
	/// Notify Me of Updates. Per device: never synced.
	public var notifiesOfUpdates: Bool
	/// The story's sources when the reader last opened it, or saved it.
	public var seenSourceIDs: Set<String>
	/// When each source was first seen in the story on this device.
	public var sourceFirstSeenAt: [String: Date]
	/// Every article seen in the story, so the save can find the story again
	/// if its ID changes.
	public var articleKeys: Set<ArticleKey>

	public init(story: Story, savedAt: Date, saveIDs: Set<String>, notifiesOfUpdates: Bool = false) {
		self.storyID = story.id
		self.savedAt = savedAt
		self.saveIDs = saveIDs
		self.notifiesOfUpdates = notifiesOfUpdates
		self.seenSourceIDs = story.feedIDs
		var sourceFirstSeenAt = [String: Date]()
		for feedID in story.feedIDs {
			sourceFirstSeenAt[feedID] = savedAt
		}
		self.sourceFirstSeenAt = sourceFirstSeenAt
		self.articleKeys = Set(story.members.map(\.id))
	}

	private enum CodingKeys: String, CodingKey {
		case storyID, savedAt, saveIDs, notifiesOfUpdates, seenSourceIDs, sourceFirstSeenAt, articleKeys
	}

	/// Also reads the records of 1.2 alphas, which had no save IDs and named
	/// starred articles; the stars are ignored.
	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		storyID = try container.decode(String.self, forKey: .storyID)
		savedAt = try container.decode(Date.self, forKey: .savedAt)
		saveIDs = try container.decodeIfPresent(Set<String>.self, forKey: .saveIDs) ?? []
		notifiesOfUpdates = try container.decodeIfPresent(Bool.self, forKey: .notifiesOfUpdates) ?? false
		seenSourceIDs = try container.decodeIfPresent(Set<String>.self, forKey: .seenSourceIDs) ?? []
		sourceFirstSeenAt = try container.decodeIfPresent([String: Date].self, forKey: .sourceFirstSeenAt) ?? [:]
		articleKeys = try container.decodeIfPresent(Set<ArticleKey>.self, forKey: .articleKeys) ?? []
	}

	/// True when the story has a source the reader has not seen in it.
	public func hasUpdate(_ story: Story) -> Bool {
		!story.feedIDs.isSubset(of: seenSourceIDs)
	}

	/// Sources first seen in the story after `date`, earliest first.
	public func sourceIDs(firstSeenAfter date: Date) -> [String] {
		sourceFirstSeenAt.filter { $0.value > date }.sorted { lhs, rhs in
			if lhs.value != rhs.value {
				return lhs.value < rhs.value
			}
			return lhs.key < rhs.key
		}.map(\.key)
	}

	/// Folds another record for the same story into this one, when two saved
	/// stories have become one.
	mutating func absorb(_ other: SavedStoryRecord) {
		savedAt = min(savedAt, other.savedAt)
		saveIDs.formUnion(other.saveIDs)
		notifiesOfUpdates = notifiesOfUpdates || other.notifiesOfUpdates
		seenSourceIDs.formIntersection(other.seenSourceIDs)
		for (sourceID, date) in other.sourceFirstSeenAt {
			sourceFirstSeenAt[sourceID] = min(date, sourceFirstSeenAt[sourceID] ?? date)
		}
		articleKeys.formUnion(other.articleKeys)
	}
}

/// How saved stories find this device's stories.
public struct SavedStoryLookup {

	public var storyWithID: (String) -> Story?
	public var storyContaining: (ArticleKey) -> Story?
	/// The IDs of the stories holding a synced record's anchors (`SavedStoryIndex`).
	public var storyIDsMatching: (SavedStorySyncRecord) -> Set<String>

	public init(storyWithID: @escaping (String) -> Story?, storyContaining: @escaping (ArticleKey) -> Story?, storyIDsMatching: @escaping (SavedStorySyncRecord) -> Set<String>) {
		self.storyWithID = storyWithID
		self.storyContaining = storyContaining
		self.storyIDsMatching = storyIDsMatching
	}

	/// Over a list of stories, for tests and small sets.
	public init(stories: [Story]) {
		var storiesByID = [String: Story]()
		var storiesByArticle = [ArticleKey: Story]()
		for story in stories {
			storiesByID[story.id] = story
			for member in story.members {
				storiesByArticle[member.id] = story
			}
		}
		let index = SavedStoryIndex(stories: stories)
		self.init(storyWithID: { storiesByID[$0] }, storyContaining: { storiesByArticle[$0] }, storyIDsMatching: { index.storyIDs(matching: $0) })
	}
}

/// Every saved story, and the synced records, as the app stores them in
/// SavedStories.json. Version 2; version 1 (1.2 alphas) is read too.
public struct SavedStoriesState: Sendable, Hashable, Codable {

	public static let currentVersion = 2

	/// How long a removed save is remembered, as for topics.
	public static let tombstoneRetention: TimeInterval = TopicSyncState.tombstoneRetention

	public var version: Int
	public private(set) var recordsByStoryID: [String: SavedStoryRecord]
	/// By save ID: saves made here and elsewhere, live or removed. A live
	/// record that names no story here yet is kept as it is (pending) and
	/// synced onward.
	public private(set) var syncRecords: [String: SavedStorySyncRecord]
	/// Set when the iCloud account changed after this device had synced with
	/// one: records last changed before then are not sent to the new account.
	public var accountChangeCutoff: Double?
	/// Whether this device has received data from the current iCloud account.
	public var hasSyncedWithAccount: Bool

	public init(records: [SavedStoryRecord] = [], syncRecords: [String: SavedStorySyncRecord] = [:]) {
		self.version = Self.currentVersion
		var recordsByStoryID = [String: SavedStoryRecord]()
		for record in records {
			if var existing = recordsByStoryID[record.storyID] {
				existing.absorb(record)
				recordsByStoryID[record.storyID] = existing
			} else {
				recordsByStoryID[record.storyID] = record
			}
		}
		self.recordsByStoryID = recordsByStoryID
		self.syncRecords = syncRecords
		self.accountChangeCutoff = nil
		self.hasSyncedWithAccount = false
	}

	// MARK: - Reading and writing

	private enum CodingKeys: String, CodingKey {
		case version, recordsByStoryID, syncRecords, accountChangeCutoff, hasSyncedWithAccount
	}

	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		version = Self.currentVersion
		recordsByStoryID = try container.decodeIfPresent([String: SavedStoryRecord].self, forKey: .recordsByStoryID) ?? [:]
		var syncRecords = [String: SavedStorySyncRecord]()
		let storedSyncRecords = try container.decodeIfPresent([String: TopicSyncJSON].self, forKey: .syncRecords) ?? [:]
		for (saveID, value) in storedSyncRecords where SavedStorySyncRecord.isValidSaveID(saveID) {
			if case .object(let fields) = value, let record = SavedStorySyncRecord(fields: fields) {
				syncRecords[saveID] = record
			}
		}
		self.syncRecords = syncRecords
		accountChangeCutoff = try container.decodeIfPresent(Double.self, forKey: .accountChangeCutoff)
		hasSyncedWithAccount = try container.decodeIfPresent(Bool.self, forKey: .hasSyncedWithAccount) ?? false
	}

	public func encode(to encoder: Encoder) throws {
		var container = encoder.container(keyedBy: CodingKeys.self)
		try container.encode(Self.currentVersion, forKey: .version)
		try container.encode(recordsByStoryID, forKey: .recordsByStoryID)
		try container.encode(syncRecords.mapValues { TopicSyncJSON.object($0.fields) }, forKey: .syncRecords)
		try container.encodeIfPresent(accountChangeCutoff, forKey: .accountChangeCutoff)
		try container.encode(hasSyncedWithAccount, forKey: .hasSyncedWithAccount)
	}

	// MARK: - Questions

	public var savedStoryIDs: Set<String> {
		Set(recordsByStoryID.keys)
	}

	public var isEmpty: Bool {
		recordsByStoryID.isEmpty
	}

	public func record(forStoryID storyID: String) -> SavedStoryRecord? {
		recordsByStoryID[storyID]
	}

	public func isSaved(storyID: String) -> Bool {
		recordsByStoryID[storyID] != nil
	}

	/// The articles of every saved story on this device (all those ever seen
	/// in it), article IDs by account ID: the articles the accounts' cleanup
	/// keeps. Unsaving a story releases them.
	public var protectedArticleIDsByAccountID: [String: Set<String>] {
		var articleIDsByAccountID = [String: Set<String>]()
		for record in recordsByStoryID.values {
			for articleKey in record.articleKeys {
				articleIDsByAccountID[articleKey.accountID, default: []].insert(articleKey.articleID)
			}
		}
		return articleIDsByAccountID
	}

	/// Live records no story here stands for yet.
	public var pendingSaveIDs: Set<String> {
		let attached = Set(recordsByStoryID.values.flatMap(\.saveIDs))
		return Set(syncRecords.filter { $0.value.isLive && !attached.contains($0.key) }.keys)
	}

	// MARK: - Local changes

	/// Saves `story`, naming `lead` (the article its row shows) and a few
	/// more of its articles in a new synced record. Returns false when it was
	/// already saved.
	@discardableResult
	public mutating func save(_ story: Story, lead: StoryMember? = nil, now: Date) -> Bool {
		guard recordsByStoryID[story.id] == nil else {
			return false
		}
		let saveIDs: Set<String> = makeSyncRecord(for: story, lead: lead, savedAt: now, now: now).map { [$0] } ?? []
		recordsByStoryID[story.id] = SavedStoryRecord(story: story, savedAt: now, saveIDs: saveIDs)
		return true
	}

	/// Removes the save, and every synced save that names one of the story's
	/// articles here, with tombstones, so other devices remove it too. Another
	/// saved story here that shared one of those records (its articles were
	/// split between two stories) stays saved, under a record of its own.
	/// Returns false when the story was not saved.
	@discardableResult
	public mutating func unsave(storyID: String, lookup: SavedStoryLookup, now: Date) -> Bool {
		guard let record = recordsByStoryID.removeValue(forKey: storyID) else {
			return false
		}
		var removedSaveIDs = record.saveIDs
		for (saveID, syncRecord) in syncRecords where syncRecord.isLive && lookup.storyIDsMatching(syncRecord).contains(storyID) {
			removedSaveIDs.insert(saveID)
		}
		for saveID in removedSaveIDs.sorted() {
			guard let syncRecord = syncRecords[saveID], syncRecord.isLive else {
				continue
			}
			syncRecords[saveID] = .tombstone(modifiedTime: TopicSyncState.nextModifiedTime(after: syncRecord.modifiedTime, now: now))
		}
		for otherStoryID in recordsByStoryID.keys.sorted() {
			guard var other = recordsByStoryID[otherStoryID], !other.saveIDs.isDisjoint(with: removedSaveIDs) else {
				continue
			}
			other.saveIDs.subtract(removedSaveIDs)
			if other.saveIDs.isEmpty, let story = lookup.storyWithID(otherStoryID), let saveID = makeSyncRecord(for: story, lead: nil, savedAt: other.savedAt, now: now) {
				other.saveIDs.insert(saveID)
			}
			recordsByStoryID[otherStoryID] = other
		}
		return true
	}

	@discardableResult
	public mutating func setNotifiesOfUpdates(_ notifies: Bool, storyID: String) -> Bool {
		guard var record = recordsByStoryID[storyID], record.notifiesOfUpdates != notifies else {
			return false
		}
		record.notifiesOfUpdates = notifies
		recordsByStoryID[storyID] = record
		return true
	}

	/// The reader opened the story: its sources are seen.
	@discardableResult
	public mutating func markSeen(_ story: Story) -> Bool {
		guard var record = recordsByStoryID[story.id], record.seenSourceIDs != story.feedIDs else {
			return false
		}
		record.seenSourceIDs = story.feedIDs
		recordsByStoryID[story.id] = record
		return true
	}

	// MARK: - Following the stories and the synced records

	/// Brings the saves in line with the stories and the synced records:
	///
	/// - A save whose story no longer exists moves to the story that now
	///   holds its articles (the stories merged); two saves that end on one
	///   story become one. Sources new to a saved story are dated `now`. A
	///   save whose articles are in no story is kept, unchanged, in case the
	///   story comes back.
	/// - A save all of whose synced records were removed (on another device)
	///   is removed here.
	/// - Every live synced record saves each story here that holds one of its
	///   anchors, with Notify Me of Updates off. A record whose anchors are
	///   in no story here stays pending, untouched.
	/// - A save without a synced record (from a 1.2 alpha) gets one.
	///
	/// Returns true when anything changed.
	@discardableResult
	public mutating func update(lookup: SavedStoryLookup, now: Date) -> Bool {
		let before = self
		followStories(lookup: lookup, now: now)
		applySyncRecords(lookup: lookup, now: now)
		return self != before
	}

	// MARK: - Sync

	/// Merges records from iCloud into this device's: for each save ID, the
	/// record that wins (`TopicSyncRecord.wins(over:)`). Old tombstones are
	/// dropped. Call `update(lookup:now:)` afterwards to apply them.
	/// Returns true when the records changed.
	@discardableResult
	public mutating func mergeSyncRecords(_ remote: [String: SavedStorySyncRecord], now: Date) -> Bool {
		let merged = Self.prunedSyncRecords(TopicSyncState.mergeRecords(syncRecords, remote.filter { SavedStorySyncRecord.isValidSaveID($0.key) }), now: now)
		guard merged != syncRecords else {
			return false
		}
		syncRecords = merged
		return true
	}

	/// The merge of two sets of records. Commutative, associative and idempotent.
	public static func mergedSyncRecords(_ lhs: [String: SavedStorySyncRecord], _ rhs: [String: SavedStorySyncRecord]) -> [String: SavedStorySyncRecord] {
		TopicSyncState.mergeRecords(lhs, rhs)
	}

	/// Without tombstones last changed more than `retention` before `now`.
	public static func prunedSyncRecords(_ records: [String: SavedStorySyncRecord], now: Date, retention: TimeInterval = SavedStoriesState.tombstoneRetention) -> [String: SavedStorySyncRecord] {
		let horizon = now.timeIntervalSince1970 - retention
		return records.filter { !($0.value.isTombstone && $0.value.modifiedTime < horizon) }
	}

	/// The records that may be sent to iCloud.
	public var pushableSyncRecords: [String: SavedStorySyncRecord] {
		guard let accountChangeCutoff else {
			return syncRecords
		}
		return syncRecords.filter { $0.value.modifiedTime > accountChangeCutoff }
	}

	/// The iCloud account changed (or was signed out of). What this device
	/// holds stays here; if it came from an account, it is not sent to the
	/// next one. As for topics (`TopicUserData.accountDidChange`).
	public mutating func accountDidChange(now: Date) {
		if hasSyncedWithAccount {
			accountChangeCutoff = TopicSyncState.nextModifiedTime(after: nil, now: now)
		}
		hasSyncedWithAccount = false
	}
}

private extension SavedStoriesState {

	/// Adds a live record naming the story's articles. Returns its save ID,
	/// or nil when none of its articles can be named.
	mutating func makeSyncRecord(for story: Story, lead: StoryMember?, savedAt: Date, now: Date) -> String? {
		let anchors = SavedStoryAnchor.anchors(for: story, lead: lead)
		guard let first = anchors.first else {
			return nil
		}
		let saveID = SavedStorySyncRecord.saveID(for: first)
		let previous = syncRecords[saveID]
		if let previous, previous.isLive {
			// The same save, from another device or an earlier save here.
			return saveID
		}
		let time = TopicSyncState.nextModifiedTime(after: previous?.modifiedTime, now: now)
		syncRecords[saveID] = SavedStorySyncRecord(anchors: anchors, savedAt: savedAt, modifiedTime: time, keeping: previous)
		return saveID
	}

	mutating func followStories(lookup: SavedStoryLookup, now: Date) {
		var updated = [String: SavedStoryRecord]()
		for storyID in recordsByStoryID.keys.sorted() {
			guard var record = recordsByStoryID[storyID] else {
				continue
			}
			var story = lookup.storyWithID(storyID)
			if story == nil {
				for articleKey in record.articleKeys.sorted() {
					if let containingStory = lookup.storyContaining(articleKey) {
						story = containingStory
						break
					}
				}
			}
			if let story {
				record.storyID = story.id
				for feedID in story.feedIDs where record.sourceFirstSeenAt[feedID] == nil {
					record.sourceFirstSeenAt[feedID] = now
				}
				record.articleKeys.formUnion(story.members.map(\.id))
			}
			if var existing = updated[record.storyID] {
				existing.absorb(record)
				updated[record.storyID] = existing
			} else {
				updated[record.storyID] = record
			}
		}
		recordsByStoryID = updated
	}

	mutating func applySyncRecords(lookup: SavedStoryLookup, now: Date) {
		// Removed elsewhere, or saved before saves synced.
		for storyID in recordsByStoryID.keys.sorted() {
			guard var record = recordsByStoryID[storyID] else {
				continue
			}
			if record.saveIDs.isEmpty {
				if let story = lookup.storyWithID(storyID), let saveID = makeSyncRecord(for: story, lead: nil, savedAt: record.savedAt, now: now) {
					record.saveIDs.insert(saveID)
					recordsByStoryID[storyID] = record
				}
				continue
			}
			// A newer format's record is kept as it is.
			let remaining = record.saveIDs.filter { syncRecords[$0].map { !$0.isDeleted } ?? false }
			if remaining.isEmpty {
				recordsByStoryID[storyID] = nil
			} else if remaining != record.saveIDs {
				record.saveIDs = remaining
				recordsByStoryID[storyID] = record
			}
		}

		// Every live record saves the stories here that hold its anchors.
		for saveID in syncRecords.keys.sorted() {
			guard let syncRecord = syncRecords[saveID], syncRecord.isLive else {
				continue
			}
			for storyID in lookup.storyIDsMatching(syncRecord).sorted() {
				if var record = recordsByStoryID[storyID] {
					if !record.saveIDs.contains(saveID) {
						record.saveIDs.insert(saveID)
						recordsByStoryID[storyID] = record
					}
				} else if let story = lookup.storyWithID(storyID) {
					recordsByStoryID[storyID] = SavedStoryRecord(story: story, savedAt: syncRecord.savedAt, saveIDs: [saveID])
				}
			}
		}
	}
}
