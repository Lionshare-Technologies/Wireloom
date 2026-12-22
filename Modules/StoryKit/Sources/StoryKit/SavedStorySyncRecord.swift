//
//  SavedStorySyncRecord.swift
//  StoryKit
//
//  The record that carries one save to the reader's other devices, in
//  SavedStories.json and in iCloud key-value storage. Story IDs are made by
//  each device's own grouping and differ between devices, so a save names a
//  few of its story's articles (its anchors) by feed URL and article ID, which
//  are the same on every device that gets the feed the same way. Records use
//  the topic records' machinery (TopicSyncRecord, TopicSyncJSON): a format
//  version, a modification time, unknown fields kept. See
//  Technotes/ReadingModel.md, Sync.
//

import Foundation

/// One article a save names: its feed's URL, its article ID, and its title
/// and date, to find it by when the article ID differs.
public struct SavedStoryAnchor: Sendable, Hashable {

	/// The feed's URL (a story member's `feedID`).
	public let sourceID: String
	public let articleID: String
	/// At most `maximumTitleLength` characters.
	public let title: String
	/// In whole seconds since 1970.
	public let date: Date?

	public static let maximumTitleLength = 80
	static let maximumSourceIDBytes = 400
	static let maximumArticleIDBytes = 200

	/// Nil when the feed URL or article ID is too long to sync.
	public init?(sourceID: String, articleID: String, title: String, date: Date?) {
		guard !sourceID.isEmpty, !articleID.isEmpty, sourceID.utf8.count <= Self.maximumSourceIDBytes, articleID.utf8.count <= Self.maximumArticleIDBytes else {
			return nil
		}
		self.sourceID = sourceID
		self.articleID = articleID
		self.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumTitleLength))
		self.date = date.map { Date(timeIntervalSince1970: $0.timeIntervalSince1970.rounded()) }
	}

	public init?(member: StoryMember) {
		self.init(sourceID: member.feedID, articleID: member.articleID, title: member.title, date: member.date)
	}

	init?(json: TopicSyncJSON) {
		guard case .object(let fields) = json,
			  let sourceID = fields[SavedStorySyncField.source]?.stringValue,
			  let articleID = fields[SavedStorySyncField.article]?.stringValue else {
			return nil
		}
		let title = fields[SavedStorySyncField.title]?.stringValue ?? ""
		let date = fields[SavedStorySyncField.date]?.numberValue.flatMap { $0.isFinite ? Date(timeIntervalSince1970: $0) : nil }
		self.init(sourceID: sourceID, articleID: articleID, title: title, date: date)
	}

	var json: TopicSyncJSON {
		var fields: [String: TopicSyncJSON] = [
			SavedStorySyncField.source: .string(sourceID),
			SavedStorySyncField.article: .string(articleID)
		]
		if !title.isEmpty {
			fields[SavedStorySyncField.title] = .string(title)
		}
		if let date {
			fields[SavedStorySyncField.date] = .number(date.timeIntervalSince1970)
		}
		return .object(fields)
	}

	/// The anchors of a story being saved: `lead` (the article its row shows)
	/// first, then the newest article of each other source, then the newest
	/// others, at most `SavedStorySyncRecord.maximumAnchorCount`.
	public static func anchors(for story: Story, lead: StoryMember? = nil) -> [SavedStoryAnchor] {
		var chosen = [StoryMember]()
		var chosenKeys = Set<ArticleKey>()
		func choose(_ member: StoryMember) {
			guard chosen.count < SavedStorySyncRecord.maximumAnchorCount, !chosenKeys.contains(member.id), SavedStoryAnchor(member: member) != nil else {
				return
			}
			chosen.append(member)
			chosenKeys.insert(member.id)
		}
		let newestFirst = story.members.reversed()
		if let lead, story.contains(lead.id) {
			choose(lead)
		} else if let newest = newestFirst.first {
			choose(newest)
		}
		var sources = Set(chosen.map(\.feedID))
		for member in newestFirst where !sources.contains(member.feedID) {
			choose(member)
			sources.insert(member.feedID)
		}
		for member in newestFirst {
			choose(member)
		}
		return chosen.compactMap { SavedStoryAnchor(member: $0) }
	}
}

public enum SavedStorySyncField {
	public static let version = TopicSyncField.version
	public static let modified = TopicSyncField.modified
	public static let deleted = TopicSyncField.deleted
	public static let savedAt = "savedAt"
	public static let anchors = "anchors"
	public static let source = "source"
	public static let article = "article"
	public static let title = "title"
	public static let date = "date"
}

/// One save, or the fact that it was removed (a tombstone).
public struct SavedStorySyncRecord: TopicSyncRecord {

	public static let currentVersion = 1
	public static let maximumAnchorCount = 3
	private static let knownFields: Set<String> = [SavedStorySyncField.version, SavedStorySyncField.modified, SavedStorySyncField.deleted, SavedStorySyncField.savedAt, SavedStorySyncField.anchors]

	public let fields: [String: TopicSyncJSON]
	public let version: Int
	public let modifiedTime: Double

	/// A stored record, or nil when it is malformed.
	public init?(fields: [String: TopicSyncJSON]) {
		guard let parsed = Self.versionAndTime(of: fields) else {
			return nil
		}
		let version = parsed.version
		if version <= Self.currentVersion {
			let deleted = fields[SavedStorySyncField.deleted]
			guard deleted == nil || deleted?.boolValue != nil else {
				return nil
			}
			if deleted?.boolValue != true {
				guard case .array(let anchors)? = fields[SavedStorySyncField.anchors], anchors.contains(where: { SavedStoryAnchor(json: $0) != nil }) else {
					return nil
				}
				if let savedAt = fields[SavedStorySyncField.savedAt] {
					guard savedAt.numberValue != nil else {
						return nil
					}
				}
			}
		}
		self.fields = fields
		self.version = version
		self.modifiedTime = parsed.time
	}

	/// A save naming `anchors`.
	public init(anchors: [SavedStoryAnchor], savedAt: Date, modifiedTime: Double, keeping previous: SavedStorySyncRecord? = nil) {
		var fields = [String: TopicSyncJSON]()
		if let previous, previous.isLive {
			fields = previous.unknownFields(known: Self.knownFields)
		}
		fields[SavedStorySyncField.version] = .number(Double(Self.currentVersion))
		fields[SavedStorySyncField.modified] = .number(modifiedTime)
		fields[SavedStorySyncField.savedAt] = .number(savedAt.timeIntervalSince1970.rounded())
		fields[SavedStorySyncField.anchors] = .array(anchors.prefix(Self.maximumAnchorCount).map(\.json))
		self.fields = fields
		self.version = Self.currentVersion
		self.modifiedTime = modifiedTime
	}

	/// A record saying the save was removed.
	public static func tombstone(modifiedTime: Double) -> SavedStorySyncRecord {
		SavedStorySyncRecord(tombstoneAt: modifiedTime)
	}

	private init(tombstoneAt modifiedTime: Double) {
		self.fields = [
			SavedStorySyncField.version: .number(Double(Self.currentVersion)),
			SavedStorySyncField.modified: .number(modifiedTime),
			SavedStorySyncField.deleted: .bool(true)
		]
		self.version = Self.currentVersion
		self.modifiedTime = modifiedTime
	}

	public var isUnderstood: Bool {
		version <= Self.currentVersion
	}

	public var isDeleted: Bool {
		isUnderstood && fields[SavedStorySyncField.deleted]?.boolValue == true
	}

	/// A save this version reads.
	public var isLive: Bool {
		isUnderstood && !isDeleted
	}

	public var precedence: Int {
		if !isUnderstood {
			return 2
		}
		return isDeleted ? 1 : 0
	}

	public var isTombstone: Bool {
		isDeleted
	}

	/// The articles the save names; empty for a tombstone or a newer format.
	public var anchors: [SavedStoryAnchor] {
		guard isLive, case .array(let values)? = fields[SavedStorySyncField.anchors] else {
			return []
		}
		return values.compactMap { SavedStoryAnchor(json: $0) }
	}

	/// When the story was saved, on whichever device saved it.
	public var savedAt: Date {
		if let time = fields[SavedStorySyncField.savedAt]?.numberValue {
			return Date(timeIntervalSince1970: time)
		}
		return modified
	}

	// MARK: - Save IDs

	/// The ID of a save whose first anchor is `anchor`: 32 hexadecimal
	/// digits worked out from its feed URL and article ID, so saving the same
	/// story again, here or elsewhere, uses the same record.
	public static func saveID(for anchor: SavedStoryAnchor) -> String {
		let text = Array("\(anchor.sourceID)\n\(anchor.articleID)".utf8)
		return hexFNV1a(text, basis: 0xCBF2_9CE4_8422_2325) + hexFNV1a(text, basis: 0x6C62_272E_07BB_0142)
	}

	/// Letters, digits, "-" and "_", so the key is plain; at most 50 bytes.
	public static func isValidSaveID(_ id: String) -> Bool {
		!id.isEmpty && id.utf8.count <= 50 && id.unicodeScalars.allSatisfy { scalar in
			(scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar))) || scalar == "-" || scalar == "_"
		}
	}

	private static func hexFNV1a(_ bytes: [UInt8], basis: UInt64) -> String {
		var hash = basis
		for byte in bytes {
			hash ^= UInt64(byte)
			hash = hash &* 0x0000_0100_0000_01B3
		}
		let hex = String(hash, radix: 16)
		return String(repeating: "0", count: 16 - hex.count) + hex
	}
}

// MARK: - Finding a save's stories

/// The stories on this device, indexed for finding the stories a save names.
public struct SavedStoryIndex: Sendable {

	private struct ArticleIndexKey: Hashable {
		let sourceID: String
		let articleID: String
	}

	private struct TitleIndexKey: Hashable {
		let sourceID: String
		let title: String
	}

	private var storyIDsByArticle = [ArticleIndexKey: Set<String>]()
	private var entriesByTitle = [TitleIndexKey: [(storyID: String, date: Date)]]()

	/// Two articles of one feed with the same title are the same article
	/// when their dates are at most this far apart.
	public static let titleMatchDateTolerance: TimeInterval = 3 * 24 * 60 * 60
	/// Titles shorter than this, once normalised, are not matched by title.
	static let minimumTitleMatchLength = 16
	static let titleMatchLength = 60

	public static let empty = SavedStoryIndex(stories: [])

	public init(stories: [Story]) {
		for story in stories {
			for member in story.members {
				storyIDsByArticle[ArticleIndexKey(sourceID: member.feedID, articleID: member.articleID), default: []].insert(story.id)
				if let title = Self.titleKey(member.title) {
					entriesByTitle[TitleIndexKey(sourceID: member.feedID, title: title), default: []].append((story.id, member.date))
				}
			}
		}
	}

	/// The IDs of the stories holding any of the record's anchors: found by
	/// feed URL and article ID; when none is found so, by feed URL and title
	/// with a date within `titleMatchDateTolerance` (an account of another
	/// kind gives the same article another ID). Empty for a tombstone.
	public func storyIDs(matching record: SavedStorySyncRecord) -> Set<String> {
		let anchors = record.anchors
		var storyIDs = Set<String>()
		for anchor in anchors {
			storyIDs.formUnion(storyIDsByArticle[ArticleIndexKey(sourceID: anchor.sourceID, articleID: anchor.articleID)] ?? [])
		}
		guard storyIDs.isEmpty else {
			return storyIDs
		}
		for anchor in anchors {
			guard let date = anchor.date, let title = Self.titleKey(anchor.title) else {
				continue
			}
			for entry in entriesByTitle[TitleIndexKey(sourceID: anchor.sourceID, title: title)] ?? [] where abs(entry.date.timeIntervalSince(date)) <= Self.titleMatchDateTolerance {
				storyIDs.insert(entry.storyID)
			}
		}
		return storyIDs
	}

	/// Lowercased, accents and runs of white space folded, cut to
	/// `titleMatchLength`; nil when too short to tell articles apart.
	static func titleKey(_ title: String) -> String? {
		let folded = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
		let words = folded.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
		let normalized = String(words.joined(separator: " ").prefix(titleMatchLength))
		return normalized.count >= minimumTitleMatchLength ? normalized : nil
	}
}
