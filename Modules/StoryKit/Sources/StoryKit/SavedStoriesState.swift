//
//  SavedStoriesState.swift
//  StoryKit
//
//  The stories the reader saved on this device (Technotes/ReadingModel.md).
//  A save belongs to a story, not to an article: it follows the story when the
//  story's lead article changes, and when the story is merged into another.
//  The app keeps this in a file and reaches other devices through stars.
//

import Foundation

/// One saved story.
public struct SavedStoryRecord: Sendable, Hashable, Codable {

	public var storyID: String
	public var savedAt: Date
	/// Articles whose star stands for this save: the article starred when the
	/// story was saved here, or whose star arrived from another device.
	/// Unstarring any of them unsaves the story.
	public var starredArticleKeys: Set<ArticleKey>
	/// Those of `starredArticleKeys` that were starred for the save, so
	/// unsaving unstars them. An article the reader had starred already stays
	/// starred.
	public var articleKeysStarredForSave: Set<ArticleKey>
	/// Notify Me of Updates.
	public var notifiesOfUpdates: Bool
	/// The story's sources when the reader last opened it, or saved it.
	public var seenSourceIDs: Set<String>
	/// When each source was first seen in the story on this device.
	public var sourceFirstSeenAt: [String: Date]
	/// Every article seen in the story, so the save can find the story again
	/// if its ID changes.
	public var articleKeys: Set<ArticleKey>

	public init(story: Story, savedAt: Date, starredArticleKeys: Set<ArticleKey>, articleKeysStarredForSave: Set<ArticleKey>, notifiesOfUpdates: Bool = false) {
		self.storyID = story.id
		self.savedAt = savedAt
		self.starredArticleKeys = starredArticleKeys
		self.articleKeysStarredForSave = articleKeysStarredForSave.intersection(starredArticleKeys)
		self.notifiesOfUpdates = notifiesOfUpdates
		self.seenSourceIDs = story.feedIDs
		var sourceFirstSeenAt = [String: Date]()
		for feedID in story.feedIDs {
			sourceFirstSeenAt[feedID] = savedAt
		}
		self.sourceFirstSeenAt = sourceFirstSeenAt
		self.articleKeys = Set(story.members.map(\.id)).union(starredArticleKeys)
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
		starredArticleKeys.formUnion(other.starredArticleKeys)
		articleKeysStarredForSave.formUnion(other.articleKeysStarredForSave)
		notifiesOfUpdates = notifiesOfUpdates || other.notifiesOfUpdates
		seenSourceIDs.formIntersection(other.seenSourceIDs)
		for (sourceID, date) in other.sourceFirstSeenAt {
			sourceFirstSeenAt[sourceID] = min(date, sourceFirstSeenAt[sourceID] ?? date)
		}
		articleKeys.formUnion(other.articleKeys)
	}
}

/// Every saved story, as the app stores it. Version 1.
public struct SavedStoriesState: Sendable, Hashable, Codable {

	public static let currentVersion = 1

	public var version: Int
	public private(set) var recordsByStoryID: [String: SavedStoryRecord]

	public init(records: [SavedStoryRecord] = []) {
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
	}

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

	/// The saved story whose save `articleKey`'s star stands for.
	public func storyID(starredFor articleKey: ArticleKey) -> String? {
		recordsByStoryID.values.filter { $0.starredArticleKeys.contains(articleKey) }.map(\.storyID).min()
	}

	/// Saves `story`, or adds `starredArticleKeys` to its save. Returns false
	/// when nothing changed.
	@discardableResult
	public mutating func save(_ story: Story, starredArticleKeys: Set<ArticleKey>, articleKeysStarredForSave: Set<ArticleKey>, now: Date) -> Bool {
		let record = SavedStoryRecord(story: story, savedAt: now, starredArticleKeys: starredArticleKeys, articleKeysStarredForSave: articleKeysStarredForSave)
		guard var existing = recordsByStoryID[story.id] else {
			recordsByStoryID[story.id] = record
			return true
		}
		let before = existing
		existing.starredArticleKeys.formUnion(record.starredArticleKeys)
		existing.articleKeysStarredForSave.formUnion(record.articleKeysStarredForSave)
		existing.articleKeys.formUnion(record.articleKeys)
		recordsByStoryID[story.id] = existing
		return existing != before
	}

	/// Removes the save. Returns its record, whose `articleKeysStarredForSave`
	/// the app unstars, or nil when the story was not saved.
	@discardableResult
	public mutating func unsave(storyID: String) -> SavedStoryRecord? {
		recordsByStoryID.removeValue(forKey: storyID)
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

	/// Follows the stories after they changed. A save whose story no longer
	/// exists moves to the story that now holds its articles (the stories
	/// merged); two saves that end on one story become one. Sources new to a
	/// saved story are dated `now`. A save whose articles are in no story is
	/// kept, unchanged, in case the story comes back.
	///
	/// Returns true when anything changed.
	@discardableResult
	public mutating func update(storyWithID: (String) -> Story?, storyContaining: (ArticleKey) -> Story?, now: Date) -> Bool {
		var updated = [String: SavedStoryRecord]()
		for storyID in recordsByStoryID.keys.sorted() {
			guard var record = recordsByStoryID[storyID] else {
				continue
			}
			var story = storyWithID(storyID)
			if story == nil {
				for articleKey in record.articleKeys.sorted() {
					if let containingStory = storyContaining(articleKey) {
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
		guard updated != recordsByStoryID else {
			return false
		}
		recordsByStoryID = updated
		return true
	}
}
