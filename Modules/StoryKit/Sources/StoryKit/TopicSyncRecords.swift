//
//  TopicSyncRecords.swift
//  StoryKit
//
//  The records that carry the reader's follows and custom topics, on disk
//  (Topics.json) and in iCloud key-value storage. Each record has a format
//  version and a modification time, and keeps any field it does not know, so
//  a record written by a newer Wireloom passes through this one unchanged.
//  See Technotes/Topics.md, Sync.
//

import Foundation

// MARK: - JSON

/// Any JSON value.
public enum TopicSyncJSON: Sendable, Hashable, Codable {
	case null
	case bool(Bool)
	case number(Double)
	case string(String)
	case array([TopicSyncJSON])
	case object([String: TopicSyncJSON])

	public init(from decoder: Decoder) throws {
		let container = try decoder.singleValueContainer()
		if container.decodeNil() {
			self = .null
		} else if let value = try? container.decode(Bool.self) {
			self = .bool(value)
		} else if let value = try? container.decode(Double.self) {
			self = .number(value)
		} else if let value = try? container.decode(String.self) {
			self = .string(value)
		} else if let value = try? container.decode([TopicSyncJSON].self) {
			self = .array(value)
		} else if let value = try? container.decode([String: TopicSyncJSON].self) {
			self = .object(value)
		} else {
			throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a JSON value")
		}
	}

	public func encode(to encoder: Encoder) throws {
		var container = encoder.singleValueContainer()
		switch self {
		case .null:
			try container.encodeNil()
		case .bool(let value):
			try container.encode(value)
		case .number(let value):
			try container.encode(value)
		case .string(let value):
			try container.encode(value)
		case .array(let value):
			try container.encode(value)
		case .object(let value):
			try container.encode(value)
		}
	}

	/// The same text for the same value, different text for different
	/// values. Only used to order two records deterministically.
	var canonicalText: String {
		switch self {
		case .null:
			return "z"
		case .bool(let value):
			return value ? "t" : "f"
		case .number(let value):
			return "n\(value);"
		case .string(let value):
			return "s\(value.utf8.count):\(value)"
		case .array(let values):
			return "a\(values.count)[" + values.map(\.canonicalText).joined() + "]"
		case .object(let values):
			let keys = values.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
			let body = keys.map { key in
				TopicSyncJSON.string(key).canonicalText + (values[key]?.canonicalText ?? "")
			}
			return "o\(values.count){" + body.joined() + "}"
		}
	}

	var boolValue: Bool? {
		if case .bool(let value) = self {
			return value
		}
		return nil
	}

	var numberValue: Double? {
		if case .number(let value) = self {
			return value
		}
		return nil
	}

	var stringValue: String? {
		if case .string(let value) = self {
			return value
		}
		return nil
	}

	/// The value as a whole number, when it is one that fits an Int.
	var integerValue: Int? {
		guard let number = numberValue, number.isFinite, number.rounded() == number, abs(number) < 1e15 else {
			return nil
		}
		return Int(number)
	}

	static func decodeObject(from data: Data) -> [String: TopicSyncJSON]? {
		guard let value = try? JSONDecoder().decode(TopicSyncJSON.self, from: data), case .object(let object) = value else {
			return nil
		}
		return object
	}

	static func encodedData(_ value: TopicSyncJSON, pretty: Bool = false) -> Data {
		let encoder = JSONEncoder()
		encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
		// Encoding a JSON value whose numbers are all finite cannot fail;
		// records never hold a non-finite number.
		return (try? encoder.encode(value)) ?? Data("{}".utf8)
	}

	/// Whether every number is finite, as JSON needs.
	var isEncodable: Bool {
		switch self {
		case .number(let value):
			return value.isFinite
		case .array(let values):
			return values.allSatisfy(\.isEncodable)
		case .object(let values):
			return values.values.allSatisfy(\.isEncodable)
		default:
			return true
		}
	}
}

// MARK: - Records

/// What follow and custom topic records have in common.
public protocol TopicSyncRecord: Sendable, Hashable {
	/// Every field of the record, known or not, as stored.
	var fields: [String: TopicSyncJSON] { get }
	/// The record's format version. A version above `currentVersion` was
	/// written by a newer Wireloom: it is kept and synced, never shown.
	var version: Int { get }
	/// When the record was last changed, in seconds since 1970.
	var modifiedTime: Double { get }
	/// Breaks a tie of `modifiedTime` before the record's content does.
	var precedence: Int { get }
	/// A record that only says something is gone (an unfollow or a deleted
	/// topic), which can be dropped once old enough.
	var isTombstone: Bool { get }
}

public enum TopicSyncField {
	public static let version = "version"
	public static let modified = "modified"
	public static let followed = "followed"
	public static let deleted = "deleted"
	public static let name = "name"
	public static let keywords = "keywords"
	public static let minimumMatches = "minimumMatches"
}

extension TopicSyncRecord {

	public var modified: Date {
		Date(timeIntervalSince1970: modifiedTime)
	}

	/// Whether this record should be kept over `other`, a record for the same
	/// thing. Later modification wins; on a tie, higher precedence (a newer
	/// format, then a tombstone); then the content, so any two devices pick
	/// the same record. A total order: merging is commutative, associative
	/// and idempotent.
	public func wins(over other: Self) -> Bool {
		if modifiedTime != other.modifiedTime {
			return modifiedTime > other.modifiedTime
		}
		if precedence != other.precedence {
			return precedence > other.precedence
		}
		let lhs = TopicSyncJSON.object(fields).canonicalText
		let rhs = TopicSyncJSON.object(other.fields).canonicalText
		return !lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
	}

	/// Fields this version does not know, kept so a later edit does not
	/// drop what a newer version added.
	func unknownFields(known: Set<String>) -> [String: TopicSyncJSON] {
		fields.filter { !known.contains($0.key) }
	}

	/// The version and time of a stored record, or nil when either is missing or unusable.
	static func versionAndTime(of fields: [String: TopicSyncJSON]) -> (version: Int, time: Double)? {
		guard TopicSyncJSON.object(fields).isEncodable else {
			return nil
		}
		let version: Int
		if let value = fields[TopicSyncField.version] {
			guard let integer = value.integerValue, integer >= 1 else {
				return nil
			}
			version = integer
		} else {
			version = 1
		}
		guard let time = fields[TopicSyncField.modified]?.numberValue, time.isFinite else {
			return nil
		}
		return (version, time)
	}
}

/// Whether the reader follows one topic, built in or custom.
public struct TopicFollowRecord: TopicSyncRecord {

	public static let currentVersion = 1
	private static let knownFields: Set<String> = [TopicSyncField.version, TopicSyncField.modified, TopicSyncField.followed]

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
			guard fields[TopicSyncField.followed]?.boolValue != nil else {
				return nil
			}
		}
		self.fields = fields
		self.version = version
		self.modifiedTime = parsed.time
	}

	public init(isFollowed: Bool, modifiedTime: Double, keeping previous: TopicFollowRecord? = nil) {
		var fields = [String: TopicSyncJSON]()
		if let previous, previous.isUnderstood {
			fields = previous.unknownFields(known: Self.knownFields)
		}
		fields[TopicSyncField.version] = .number(Double(Self.currentVersion))
		fields[TopicSyncField.modified] = .number(modifiedTime)
		fields[TopicSyncField.followed] = .bool(isFollowed)
		self.fields = fields
		self.version = Self.currentVersion
		self.modifiedTime = modifiedTime
	}

	public var isUnderstood: Bool {
		version <= Self.currentVersion
	}

	/// True when followed; false when unfollowed or written by a newer version.
	public var isFollowed: Bool {
		isUnderstood && fields[TopicSyncField.followed]?.boolValue == true
	}

	public var precedence: Int {
		if !isUnderstood {
			return 2
		}
		return isFollowed ? 0 : 1
	}

	public var isTombstone: Bool {
		isUnderstood && !isFollowed
	}
}

/// One of the reader's own topics, or the fact that it was deleted.
public struct CustomTopicRecord: TopicSyncRecord {

	public static let currentVersion = 1
	private static let knownFields: Set<String> = [TopicSyncField.version, TopicSyncField.modified, TopicSyncField.deleted, TopicSyncField.name, TopicSyncField.keywords, TopicSyncField.minimumMatches]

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
			let deleted = fields[TopicSyncField.deleted]
			guard deleted == nil || deleted?.boolValue != nil else {
				return nil
			}
			if deleted?.boolValue != true {
				guard let name = fields[TopicSyncField.name]?.stringValue,
					  !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
					  case .array(let keywords)? = fields[TopicSyncField.keywords],
					  keywords.allSatisfy({ $0.stringValue != nil }) else {
					return nil
				}
				if let minimum = fields[TopicSyncField.minimumMatches] {
					guard minimum.integerValue != nil else {
						return nil
					}
				}
			}
		}
		self.fields = fields
		self.version = version
		self.modifiedTime = parsed.time
	}

	/// A record for a topic's current definition.
	public init(topic: Topic, modifiedTime: Double, keeping previous: CustomTopicRecord? = nil) {
		var fields = [String: TopicSyncJSON]()
		if let previous, previous.isUnderstood, !previous.isDeleted {
			fields = previous.unknownFields(known: Self.knownFields)
		}
		fields[TopicSyncField.version] = .number(Double(Self.currentVersion))
		fields[TopicSyncField.modified] = .number(modifiedTime)
		fields[TopicSyncField.name] = .string(topic.name)
		fields[TopicSyncField.keywords] = .array(topic.keywords.map { .string($0) })
		fields[TopicSyncField.minimumMatches] = .number(Double(topic.minimumMatches))
		self.fields = fields
		self.version = Self.currentVersion
		self.modifiedTime = modifiedTime
	}

	/// A record saying the topic was deleted.
	public static func tombstone(modifiedTime: Double) -> CustomTopicRecord {
		CustomTopicRecord(tombstoneAt: modifiedTime)
	}

	private init(tombstoneAt modifiedTime: Double) {
		self.fields = [
			TopicSyncField.version: .number(Double(Self.currentVersion)),
			TopicSyncField.modified: .number(modifiedTime),
			TopicSyncField.deleted: .bool(true)
		]
		self.version = Self.currentVersion
		self.modifiedTime = modifiedTime
	}

	public var isUnderstood: Bool {
		version <= Self.currentVersion
	}

	public var isDeleted: Bool {
		isUnderstood && fields[TopicSyncField.deleted]?.boolValue == true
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

	/// The topic, or nil when deleted or written by a newer version.
	public func topic(id: String) -> Topic? {
		guard isUnderstood, !isDeleted,
			  let name = fields[TopicSyncField.name]?.stringValue,
			  case .array(let keywordValues)? = fields[TopicSyncField.keywords] else {
			return nil
		}
		let keywords = keywordValues.compactMap(\.stringValue)
		let minimumMatches = fields[TopicSyncField.minimumMatches]?.integerValue ?? Topic.defaultMinimumMatches
		return Topic(id: id, name: name, keywords: keywords, minimumMatches: minimumMatches, isBuiltIn: false)
	}
}
