//
//  SourceCatalog.swift
//  Wireloom
//
//  Loads the bundled catalog of well-known news sources
//  (SourceCatalog.json): each outlet's name, site, category, country,
//  language and one to four of its own feeds. The source picker in
//  onboarding and Add Feed is built on it. The catalog holds no lean
//  labels: those come from SourceLeanSuggestions by domain.
//  See Technotes/SourceCatalog.md for how the catalog was made.
//

import Foundation
import os
import RSCore

/// The fixed list of catalog categories, in display order.
enum SourceCatalogCategory: String, CaseIterable, Codable, Sendable, Hashable, Identifiable {
	case national = "National"
	case world = "World"
	case politics = "Politics"
	case business = "Business"
	case technology = "Technology"
	case scienceAndHealth = "Science & Health"
	case localAndRegional = "Local & Regional"
	case opinionAndAnalysis = "Opinion & Analysis"

	var id: String {
		rawValue
	}

	/// The localized name, from `SourceCatalogStrings`.
	var name: String {
		SourceCatalogStrings.categoryName(self)
	}
}

/// How much of each article a feed carries, measured when the catalog was checked:
/// `full` is 1,500 characters of plain text or more per item on average,
/// `partial` 600 or more, `excerpt` less than 600.
enum SourceTextLevel: String, CaseIterable, Codable, Sendable, Hashable {
	case full
	case partial
	case excerpt

	/// "Full articles", "Partial text" or "Short excerpts".
	var name: String {
		SourceCatalogStrings.textLevelName(self)
	}

	/// Full first: the order a preset prefers.
	var preferenceRank: Int {
		switch self {
		case .full:
			0
		case .partial:
			1
		case .excerpt:
			2
		}
	}
}

/// One of a source's feeds.
struct SourceCatalogFeed: Codable, Sendable, Hashable, Identifiable {
	/// Such as "Top Stories", "World" or "Politics".
	let title: String
	let url: String
	/// Exactly one feed per source is the default: its main or top-stories feed.
	let isDefault: Bool
	let textLevel: SourceTextLevel

	var id: String {
		url
	}
}

/// One outlet in the catalog.
struct SourceCatalogSource: Codable, Sendable, Hashable, Identifiable {
	/// A stable slug, such as "new-york-times".
	let id: String
	let name: String
	let homePageURL: String
	/// The outlet's domain, in the lean table's key format ("nytimes.com").
	let domain: String
	let category: SourceCatalogCategory
	/// ISO 3166 alpha-2, such as "US".
	let country: String
	/// BCP 47, such as "en".
	let language: String
	let feeds: [SourceCatalogFeed]

	/// The feed selected when the source is selected.
	var defaultFeed: SourceCatalogFeed? {
		feeds.first { $0.isDefault } ?? feeds.first
	}

	/// Every feed but the default, in catalog order.
	var otherFeeds: [SourceCatalogFeed] {
		let defaultURL = defaultFeed?.url
		return feeds.filter { $0.url != defaultURL }
	}

	/// The default feed's text level.
	var textLevel: SourceTextLevel {
		defaultFeed?.textLevel ?? .excerpt
	}
}

struct SourceCatalog: Sendable {

	let version: Int
	/// The day the feeds were last checked, as "YYYY-MM-DD".
	let generated: String
	/// Sorted by category, then name.
	let sources: [SourceCatalogSource]

	private let sourceIndexesByDomain: [String: Int]
	private let sourceIndexesByFeedURL: [String: Int]

	static let resourceName = "SourceCatalog"
	static let empty = SourceCatalog(version: 0, generated: "", sources: [])

	/// The catalog bundled with the app, read once. A missing or unreadable
	/// catalog gives an empty one, so the picker shows nothing rather than failing.
	static let bundled = SourceCatalog.load(from: .main)

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "SourceCatalog")

	init(version: Int, generated: String, sources: [SourceCatalogSource]) {
		self.version = version
		self.generated = generated
		self.sources = sources
		var sourcesByDomain = [String: Int]()
		var sourcesByFeedURL = [String: Int]()
		for (index, source) in sources.enumerated() {
			let domain = SourceLeanSuggestions.normalizedHost(source.domain)
			if sourcesByDomain[domain] == nil {
				sourcesByDomain[domain] = index
			}
			for feed in source.feeds {
				sourcesByFeedURL[Self.normalizedURLString(feed.url)] = index
			}
		}
		self.sourceIndexesByDomain = sourcesByDomain
		self.sourceIndexesByFeedURL = sourcesByFeedURL
	}

	init(data: Data) throws {
		let file = try JSONDecoder().decode(File.self, from: data)
		self.init(version: file.version, generated: file.generated, sources: file.sources)
	}

	/// The catalog in `bundle`, or an empty catalog, with a log line, when it is missing or unreadable.
	static func load(from bundle: Bundle) -> SourceCatalog {
		guard let url = bundle.url(forResource: resourceName, withExtension: "json") else {
			logger.error("SourceCatalog: \(resourceName, privacy: .public).json is missing from the bundle")
			return .empty
		}
		do {
			return try SourceCatalog(data: Data(contentsOf: url))
		} catch {
			logger.error("SourceCatalog: could not read \(resourceName, privacy: .public).json: \(error.localizedDescription, privacy: .public)")
			return .empty
		}
	}

	// MARK: - Lookup

	/// The source for a domain or host name, trying the host and then each
	/// parent domain with at least two labels: "rss.nytimes.com" finds "nytimes.com".
	func source(forDomain domain: String) -> SourceCatalogSource? {
		var labels = SourceLeanSuggestions.normalizedHost(domain).split(separator: ".")
		while labels.count >= 2 {
			if let index = sourceIndexesByDomain[labels.joined(separator: ".")] {
				return sources[index]
			}
			labels.removeFirst()
		}
		return nil
	}

	/// The source that lists this feed URL, compared after normalising (see `normalizedURLString`).
	func source(forFeedURL urlString: String) -> SourceCatalogSource? {
		guard let index = sourceIndexesByFeedURL[Self.normalizedURLString(urlString)] else {
			return nil
		}
		return sources[index]
	}

	/// The sources in `category`, in catalog order (by name).
	func sources(in category: SourceCatalogCategory) -> [SourceCatalogSource] {
		sources.filter { $0.category == category }
	}

	// MARK: - URLs

	/// A feed or page URL reduced for comparison: no scheme, a lowercased host
	/// without "www.", no fragment, and no trailing slash. The path and query
	/// are kept as they are, because feeds differ by them.
	/// "HTTP://www.Example.com/feed/" and "https://example.com/feed" are equal.
	static func normalizedURLString(_ urlString: String) -> String {
		let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
		guard var components = URLComponents(string: trimmed), let host = components.host, !host.isEmpty else {
			return trimmed.lowercased()
		}
		components.fragment = nil
		var path = components.percentEncodedPath
		while path.hasSuffix("/") {
			path.removeLast()
		}
		var result = SourceLeanSuggestions.normalizedHost(host)
		if let port = components.port, port != 80, port != 443 {
			result += ":\(port)"
		}
		result += path
		if let query = components.percentEncodedQuery, !query.isEmpty {
			result += "?" + query
		}
		return result
	}

	/// The normalised host of a URL ("www.nytimes.com" gives "nytimes.com"), or nil.
	static func normalizedHost(ofURLString urlString: String?) -> String? {
		guard let urlString, let host = URLComponents(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))?.host, !host.isEmpty else {
			return nil
		}
		return SourceLeanSuggestions.normalizedHost(host)
	}

	/// True when `host` is `domain` or one of its subdomains.
	static func host(_ host: String, isWithinDomain domain: String) -> Bool {
		let normalizedHost = SourceLeanSuggestions.normalizedHost(host)
		let normalizedDomain = SourceLeanSuggestions.normalizedHost(domain)
		return normalizedHost == normalizedDomain || normalizedHost.hasSuffix("." + normalizedDomain)
	}
}

private extension SourceCatalog {

	struct File: Decodable {
		let version: Int
		let generated: String
		let sources: [SourceCatalogSource]
	}
}
