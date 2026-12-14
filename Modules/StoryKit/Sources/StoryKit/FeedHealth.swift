//
//  FeedHealth.swift
//  StoryKit
//
//  The rules behind the Subscriptions screen (Technotes/SubscriptionsHealth.md):
//  whether a feed is stale, how much text it carries, what Reader View
//  found on its site, and the overall health that follows. Pure and
//  Foundation-only, so every threshold is tested here.
//

import Foundation

/// Whether a feed has published lately.
public enum FeedActivity: Sendable, Hashable {
	/// The newest article is within `FeedHealthRules.staleInterval`.
	case active(newestArticleDate: Date)
	/// The newest article is older than `FeedHealthRules.staleInterval`.
	case stale(newestArticleDate: Date)
	/// The feed has no articles. Not stale: when it was added is not known.
	case noArticlesYet

	public var newestArticleDate: Date? {
		switch self {
		case .active(let date), .stale(let date):
			date
		case .noArticlesYet:
			nil
		}
	}

	public var isStale: Bool {
		if case .stale = self {
			return true
		}
		return false
	}
}

/// How much text a feed's articles carry, from their average plain-text length.
public enum FeedTextTier: String, Sendable, Hashable, CaseIterable {
	/// `FeedHealthRules.fullTextMinimumCharacters` and up.
	case fullText
	/// From `FeedHealthRules.partialTextMinimumCharacters`.
	case partial
	/// Below `FeedHealthRules.partialTextMinimumCharacters`.
	case shortExcerpts
	/// No articles to measure.
	case noRecentArticles
}

/// What one Reader View extraction found on a feed's site.
public enum ReaderViewOutcome: String, Sendable, Hashable, CaseIterable {
	/// The page gave at least `FeedHealthRules.readerViewMinimumCharacters` of text.
	case works
	/// The site refused (401, 402, 403, 429, 451), or gave less text than that.
	case blocked
}

/// A feed's Reader View status: its latest recorded outcome, with the date.
public enum ReaderViewStatus: Sendable, Hashable {
	case notTried
	case works(Date)
	case blocked(Date)

	public init(outcome: ReaderViewOutcome?, date: Date?) {
		switch (outcome, date) {
		case (.works, .some(let date)):
			self = .works(date)
		case (.blocked, .some(let date)):
			self = .blocked(date)
		default:
			self = .notTried
		}
	}

	public var date: Date? {
		switch self {
		case .notTried:
			nil
		case .works(let date), .blocked(let date):
			date
		}
	}
}

/// A feed's overall health. Ordered worst first, so sorting ascending puts
/// the feeds that need attention at the top.
public enum FeedHealthLevel: Int, Sendable, Hashable, CaseIterable, Comparable {
	/// Stale, or the feed's address returns an HTTP error.
	case needsAttention
	/// Active, but the feed carries only short excerpts and Reader View is
	/// blocked or has not been tried.
	case limited
	/// Everything else, including feeds with no articles yet.
	case healthy

	public static func < (lhs: FeedHealthLevel, rhs: FeedHealthLevel) -> Bool {
		lhs.rawValue < rhs.rawValue
	}
}

/// How much text a feed carries, as measured.
public struct FeedTextMeasurement: Sendable, Hashable {

	public let tier: FeedTextTier
	/// Average plain-text length in characters; nil when there was nothing to measure.
	public let averageCharacterCount: Int?
	/// The number of articles measured.
	public let articleCount: Int

	public static let noRecentArticles = FeedTextMeasurement(averageCharacterCount: nil, articleCount: 0)

	public init(averageCharacterCount: Int?, articleCount: Int) {
		self.averageCharacterCount = averageCharacterCount
		self.articleCount = articleCount
		self.tier = FeedHealthRules.textTier(averageCharacterCount: averageCharacterCount)
	}

	/// The average as words; nil when there was nothing to measure.
	public var averageWordCount: Int? {
		averageCharacterCount.map { FeedHealthRules.wordCount(characterCount: $0) }
	}
}

public enum FeedHealthRules {

	// MARK: - Thresholds

	/// A feed is stale when its newest article is older than this: 30 days.
	public static let staleInterval: TimeInterval = 30 * 24 * 60 * 60

	/// Articles this recent are measured for feed text: 48 hours.
	public static let recentTextInterval: TimeInterval = 48 * 60 * 60
	/// With fewer recent articles than this, the newest `fallbackArticleCount` are measured instead.
	public static let minimumRecentArticleCount = 3
	public static let fallbackArticleCount = 10
	/// At most this many recent articles are measured per feed, the newest,
	/// so a very busy feed costs no more than a quiet one.
	public static let maximumRecentArticleCount = 50
	/// Feed text is cut to this many characters before it is measured, as
	/// AI summaries cut it.
	public static let maximumTextLength = 100_000

	public static let fullTextMinimumCharacters = 1500
	public static let partialTextMinimumCharacters = 600

	/// Reader View text shorter than this is a teaser: the site is treated as blocked.
	public static let readerViewMinimumCharacters = 600
	/// HTTP statuses with which a site refuses Reader View.
	public static let blockingHTTPStatusCodes: Set<Int> = [401, 402, 403, 429, 451]

	/// Characters per word, for showing an average length in words.
	public static let charactersPerWord = 6

	// MARK: - Activity

	public static func activity(newestArticleDate: Date?, now: Date) -> FeedActivity {
		guard let newestArticleDate else {
			return .noArticlesYet
		}
		if now.timeIntervalSince(newestArticleDate) > staleInterval {
			return .stale(newestArticleDate: newestArticleDate)
		}
		return .active(newestArticleDate: newestArticleDate)
	}

	/// Whether the feed's last download got an HTTP error (400 and up).
	public static func isHTTPError(_ responseCode: Int?) -> Bool {
		guard let responseCode else {
			return false
		}
		return responseCode >= 400
	}

	// MARK: - Feed text

	/// Which of a feed's articles to measure, given their dates newest first:
	/// those from the last `recentTextInterval` (up to `maximumRecentArticleCount`),
	/// or, when there are fewer than `minimumRecentArticleCount` of them,
	/// the newest `fallbackArticleCount`. Returns indexes into `dates`.
	public static func indexesToMeasure(datesNewestFirst dates: [Date], now: Date) -> Range<Int> {
		let cutoff = now.addingTimeInterval(-recentTextInterval)
		let recentCount = dates.prefix(maximumRecentArticleCount).prefix { $0 >= cutoff }.count
		if recentCount >= minimumRecentArticleCount {
			return 0..<recentCount
		}
		return 0..<min(dates.count, fallbackArticleCount)
	}

	/// The measurement for these plain-text lengths, one per article measured.
	public static func measurement(characterCounts: [Int]) -> FeedTextMeasurement {
		guard !characterCounts.isEmpty else {
			return .noRecentArticles
		}
		let total = characterCounts.reduce(0, +)
		let average = Int((Double(total) / Double(characterCounts.count)).rounded())
		return FeedTextMeasurement(averageCharacterCount: average, articleCount: characterCounts.count)
	}

	public static func textTier(averageCharacterCount: Int?) -> FeedTextTier {
		guard let averageCharacterCount else {
			return .noRecentArticles
		}
		if averageCharacterCount >= fullTextMinimumCharacters {
			return .fullText
		}
		if averageCharacterCount >= partialTextMinimumCharacters {
			return .partial
		}
		return .shortExcerpts
	}

	/// Characters shown as words: characters / 6, rounded.
	public static func wordCount(characterCount: Int) -> Int {
		Int((Double(characterCount) / Double(charactersPerWord)).rounded())
	}

	/// The length of plain text as measured: runs of white space count as one
	/// character, and white space at either end does not count.
	public static func normalizedCharacterCount(_ text: String) -> Int {
		var count = 0
		var isInWhitespace = false
		var hasContent = false
		for character in text {
			if character.isWhitespace {
				isInWhitespace = true
				continue
			}
			if isInWhitespace && hasContent {
				count += 1
			}
			isInWhitespace = false
			hasContent = true
			count += 1
		}
		return count
	}

	// MARK: - Reader View

	/// The outcome of an extraction that gave text of this many characters (normalised).
	public static func readerViewOutcome(extractedCharacterCount: Int) -> ReaderViewOutcome {
		extractedCharacterCount >= readerViewMinimumCharacters ? .works : .blocked
	}

	/// The outcome of an extraction that failed with this HTTP status: blocked
	/// for a refusal, nil (nothing recorded) for any other status.
	public static func readerViewOutcome(httpStatusCode: Int) -> ReaderViewOutcome? {
		blockingHTTPStatusCodes.contains(httpStatusCode) ? .blocked : nil
	}

	// MARK: - Overall

	public static func health(activity: FeedActivity, responseCode: Int?, textTier: FeedTextTier, readerViewStatus: ReaderViewStatus) -> FeedHealthLevel {
		if activity.isStale || isHTTPError(responseCode) {
			return .needsAttention
		}
		if case .active = activity, textTier == .shortExcerpts {
			switch readerViewStatus {
			case .blocked, .notTried:
				return .limited
			case .works:
				break
			}
		}
		return .healthy
	}
}
