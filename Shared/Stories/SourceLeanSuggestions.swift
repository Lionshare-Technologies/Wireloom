//
//  SourceLeanSuggestions.swift
//  Wireloom
//
//  Loads the bundled starter table of suggested lean labels
//  (SourceLeanSuggestions.json, keyed by domain) and matches feeds to it.
//  See Technotes/SourceLeanSuggestions.md for how the table was made.
//

import Foundation
import Account
import StoryKit

struct SourceLeanSuggestions: Sendable {

	struct Entry: Decodable, Sendable, Hashable {
		let name: String
		let position: String
		/// Why a debatable placement was made. Not shown in the app.
		let note: String?
	}

	/// The axis every entry is on.
	let axisID: String
	let entriesByDomain: [String: Entry]

	static let resourceName = "SourceLeanSuggestions"

	/// The table bundled with the app, or nil if it is missing or unreadable.
	static func bundled(in bundle: Bundle = .main) -> SourceLeanSuggestions? {
		guard let url = bundle.url(forResource: resourceName, withExtension: "json"), let data = try? Data(contentsOf: url) else {
			return nil
		}
		return try? SourceLeanSuggestions(data: data)
	}

	/// Entries whose position is not on the table's axis are dropped.
	init(data: Data) throws {
		let file = try JSONDecoder().decode(File.self, from: data)
		guard let axis = LeanAxis.builtInAxis(withID: file.axis) else {
			throw SuggestionsError.unknownAxis(file.axis)
		}
		var entriesByDomain = [String: Entry]()
		for (domain, entry) in file.sources where axis.position(withID: entry.position) != nil {
			entriesByDomain[Self.normalizedHost(domain)] = entry
		}
		self.axisID = axis.id
		self.entriesByDomain = entriesByDomain
	}

	/// The entry for a host name, trying the host itself and then each parent
	/// domain with at least two labels: "rss.nytimes.com" finds "nytimes.com".
	func entry(forHost host: String) -> Entry? {
		var labels = Self.normalizedHost(host).split(separator: ".")
		while labels.count >= 2 {
			if let match = entriesByDomain[labels.joined(separator: ".")] {
				return match
			}
			labels.removeFirst()
		}
		return nil
	}

	func entry(forURLString urlString: String?) -> Entry? {
		guard let urlString, let host = URL(string: urlString)?.host() else {
			return nil
		}
		return entry(forHost: host)
	}

	static func normalizedHost(_ host: String) -> String {
		var normalized = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
		if normalized.hasPrefix("www.") {
			normalized.removeFirst(4)
		}
		while normalized.hasSuffix(".") {
			normalized.removeLast()
		}
		return normalized
	}
}

@MainActor extension SourceLeanSuggestions {

	/// The suggested label for a feed, from its home page's domain or else its
	/// feed URL's domain.
	func suggestedLabel(for feed: Feed) -> FeedLeanLabel? {
		guard let match = entry(forURLString: feed.homePageURL) ?? entry(forURLString: feed.url) else {
			return nil
		}
		return FeedLeanLabel(axisID: axisID, positionID: match.position, source: .suggested)
	}

	/// Gives each feed the suggested label for its domain. A label the user
	/// chose, or removed, is never touched; an older suggestion is replaced.
	func applySuggestedLabels(to feeds: Set<Feed>) {
		for feed in feeds where feed.acceptsSuggestedLeanLabel {
			guard let label = suggestedLabel(for: feed) else {
				continue
			}
			if feed.leanLabel != label {
				feed.leanLabel = label
			}
		}
	}
}

private extension SourceLeanSuggestions {

	struct File: Decodable {
		let version: Int
		let axis: String
		let sources: [String: Entry]
	}

	enum SuggestionsError: Error {
		case unknownAxis(String)
	}
}
