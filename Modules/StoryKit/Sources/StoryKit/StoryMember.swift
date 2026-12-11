//
//  StoryMember.swift
//  StoryKit
//

import Foundation

/// Identifies an article across accounts.
public struct ArticleKey: Sendable, Hashable, Codable, Comparable {

	public let accountID: String
	public let articleID: String

	public init(accountID: String, articleID: String) {
		self.accountID = accountID
		self.articleID = articleID
	}

	public static func < (lhs: ArticleKey, rhs: ArticleKey) -> Bool {
		if lhs.accountID != rhs.accountID {
			return lhs.accountID < rhs.accountID
		}
		return lhs.articleID < rhs.articleID
	}
}

/// An article as the clustering engine sees it: its identity plus the text,
/// language and date that clustering needs.
///
/// `feedID` identifies the source. Two articles with the same `feedID` are
/// never compared with each other, even when they come from different accounts.
public struct StoryMember: Sendable, Hashable, Identifiable {

	public let accountID: String
	public let articleID: String
	public let feedID: String
	public let title: String
	/// A short excerpt of the article body as plain text (no HTML).
	public let leadText: String
	/// Lowercased primary language subtag, such as "en", or nil when unknown.
	/// An unknown language is compared with every language.
	public let language: String?
	public let date: Date

	public var id: ArticleKey {
		ArticleKey(accountID: accountID, articleID: articleID)
	}

	/// `language` may be any BCP 47 or POSIX-style tag ("en-US", "pt_BR");
	/// it is reduced to its lowercased primary subtag.
	public init(accountID: String, articleID: String, feedID: String, title: String, leadText: String, language: String?, date: Date) {
		self.accountID = accountID
		self.articleID = articleID
		self.feedID = feedID
		self.title = title
		self.leadText = leadText
		self.language = StoryMember.normalizedLanguage(language)
		self.date = date
	}

	static func normalizedLanguage(_ language: String?) -> String? {
		guard let language else {
			return nil
		}
		let primary = language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
		let trimmed = primary.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		return trimmed.isEmpty ? nil : trimmed
	}
}

extension StoryMember {

	/// Members are ordered by date, then by key, so that every ordering in
	/// StoryKit is deterministic.
	static func isOrderedBefore(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		if lhs.date != rhs.date {
			return lhs.date < rhs.date
		}
		return lhs.id < rhs.id
	}
}
