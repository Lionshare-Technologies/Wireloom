//
//  Topic.swift
//  StoryKit
//

import Foundation

/// A word or phrase that stands for a set of keywords. An article whose title
/// and text contain enough of the keywords is assigned the topic; a story has
/// the topics of all its articles. See Technotes/Topics.md for the matching rules.
public struct Topic: Sendable, Hashable, Identifiable, Codable {

	/// Built-in topics have a stable slug such as "wl.economy"; topics the
	/// reader makes have "user." followed by a UUID string.
	public let id: String
	public var name: String
	/// Words or phrases as the reader typed them: trimmed, without empty
	/// entries, de-duplicated case-insensitively, in their original order.
	public var keywords: [String] {
		didSet {
			let cleaned = Topic.cleanedKeywords(keywords)
			if cleaned != keywords {
				keywords = cleaned
			}
		}
	}
	/// How many distinct keywords must be found. Clamped to 1 through the
	/// number of keywords when matching.
	public var minimumMatches: Int
	public let isBuiltIn: Bool

	public static let builtInIDPrefix = "wl."
	public static let customIDPrefix = "user."

	public init(id: String, name: String, keywords: [String], minimumMatches: Int, isBuiltIn: Bool) {
		self.id = id
		self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
		self.keywords = Topic.cleanedKeywords(keywords)
		self.minimumMatches = minimumMatches
		self.isBuiltIn = isBuiltIn
	}

	public init(from decoder: Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		let id = try container.decode(String.self, forKey: .id)
		let name = try container.decode(String.self, forKey: .name)
		let keywords = try container.decode([String].self, forKey: .keywords)
		let minimumMatches = try container.decodeIfPresent(Int.self, forKey: .minimumMatches) ?? Topic.defaultMinimumMatches
		let isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
		self.init(id: id, name: name, keywords: keywords, minimumMatches: minimumMatches, isBuiltIn: isBuiltIn)
	}

	/// A new topic made by the reader, with a fresh ID.
	public static func makeCustom(name: String, keywords: [String], minimumMatches: Int) -> Topic {
		Topic(id: customIDPrefix + UUID().uuidString, name: name, keywords: keywords, minimumMatches: minimumMatches, isBuiltIn: false)
	}

	public static let defaultMinimumMatches = 2

	/// `minimumMatches` clamped to 1 through the number of keywords (1 when
	/// there are none).
	public var effectiveMinimumMatches: Int {
		max(1, min(minimumMatches, keywords.count))
	}

	/// Trims each keyword, drops empty ones and drops later duplicates that
	/// differ only in case or diacritics. Order is kept.
	public static func cleanedKeywords(_ keywords: [String]) -> [String] {
		var seen = Set<String>()
		var cleaned = [String]()
		for keyword in keywords {
			let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmed.isEmpty else {
				continue
			}
			let folded = TopicText.fold(trimmed)
			guard seen.insert(folded).inserted else {
				continue
			}
			cleaned.append(trimmed)
		}
		return cleaned
	}
}
