//
//  SummaryReaderViewText.swift
//  Wireloom
//
//  Feed text by default, Reader View text by consent (Technotes/PrePublishPlan.md,
//  workstream B). Until the user accepts the disclaimer and turns on Use Reader
//  View Text, AI Summary and the Coverage Gap AI section load no pages and work
//  only from the text in each feed. When that text is short, the panel warns
//  ("Limited source text."). These are the plain values and rules for that; the
//  words are in `StorySummaryStrings`, the setting in `StorySummarySettings`.
//

import Foundation
import StoryKit
import StorySummarizer

/// "Limited source text.": Use Reader View Text is off and the feed text of at
/// least one source is shorter than `SummarySourceGatherer.minimumFeedTextLength`.
/// Its words come from `StorySummaryStrings.incompleteDataWarningText(for:isCoverageGap:)`;
/// its button, Use Reader View Text…, opens the disclaimer.
struct SummaryIncompleteDataWarning: Hashable, Sendable {
	/// Sources whose feed text is short (or empty).
	let shortSourceCount: Int
	/// Sources the summary reads, or read.
	let totalSourceCount: Int
	/// Article scope: "short for this article". Story scope: "short for 3 of 5 sources".
	let isArticleScope: Bool

	/// "short for all 5 sources" rather than "5 of 5".
	var isEverySource: Bool {
		shortSourceCount >= totalSourceCount
	}
}

extension SummaryIncompleteDataWarning {

	/// The warning for sources not yet summarized, from their feed texts as
	/// stored; nil when none is short.
	init?(feedTexts: [String], isArticleScope: Bool) {
		let counts = SummarySourceGatherer.shortFeedTextCount(feedTexts: feedTexts)
		self.init(counting: counts.shortCount, of: counts.totalCount, isArticleScope: isArticleScope)
	}

	/// The warning for a summary written only from feed text, from the length
	/// of the text it had from each source (0 for a source not read); nil when
	/// none was short.
	init?(textLengths: [Int], isArticleScope: Bool) {
		let shortCount = textLengths.count(where: { SummarySourceGatherer.isShortFeedText(length: $0) })
		self.init(counting: shortCount, of: textLengths.count, isArticleScope: isArticleScope)
	}

	private init?(counting shortCount: Int, of totalCount: Int, isArticleScope: Bool) {
		guard shortCount > 0, totalCount > 0 else {
			return nil
		}
		self.init(shortSourceCount: shortCount, totalSourceCount: totalCount, isArticleScope: isArticleScope)
	}
}

extension SummaryIncompleteDataWarning {

	/// The warning as shown: nil when Warn About Limited Source Text is off,
	/// or when the user hid it for this article or story (Just This One).
	static func visible(_ warning: SummaryIncompleteDataWarning?, warnsAboutLimitedSourceText: Bool, isHidden: Bool) -> SummaryIncompleteDataWarning? {
		guard warnsAboutLimitedSourceText, !isHidden else {
			return nil
		}
		return warning
	}
}

/// The articles and stories whose "Limited source text." warning the user
/// hid with Just This One (design 5.2), as keys, oldest first. Only the most
/// recent `capacity` are kept, so the list stays small in user defaults.
struct HiddenLimitedSourceTextWarnings: Hashable, Sendable {

	static let defaultCapacity = 500

	let capacity: Int
	private(set) var keys: [String]

	init(keys: [String] = [], capacity: Int = Self.defaultCapacity) {
		self.capacity = max(capacity, 0)
		self.keys = Array(keys.suffix(self.capacity))
	}

	func contains(_ key: String) -> Bool {
		keys.contains(key)
	}

	/// Adds `key` as the most recent, moving it there if it is already
	/// listed, and drops the oldest beyond `capacity`.
	mutating func insert(_ key: String) {
		keys.removeAll { $0 == key }
		keys.append(key)
		if keys.count > capacity {
			keys.removeFirst(keys.count - capacity)
		}
	}
}

extension SummaryTarget {

	/// The key under which this target's warning is hidden. The Coverage Gap
	/// section of a story uses the story's key.
	var hiddenWarningKey: String {
		switch self {
		case .article(let articleKey):
			"article\t\(articleKey.accountID)\t\(articleKey.articleID)"
		case .story(let storyID):
			"story\t\(storyID)"
		}
	}
}

extension SummaryNotice {

	/// The notice, if any, that says what text a stored summary was written
	/// from (design 6.2), reconciled with Use Reader View Text:
	///
	/// - Written from feed text only, with the setting still off: none. The
	///   "Limited source text." warning says it instead, when the text was short.
	/// - Written from feed text only, with the setting now on:
	///   `.writtenFromFeedTextOnly`, an out-of-date notice whose Update button
	///   writes it again with Reader View text. Nothing is rewritten by itself.
	/// - Otherwise, as before: Low Data Mode, the article's feed text, or the
	///   story's sources not read in full.
	///
	/// `notFullyReadCount` is the number of sources not read in full: for an
	/// article, 1 when its feed text was used.
	static func readNotices(usedFeedTextOnly: Bool, usedLowDataMode: Bool, isArticleScope: Bool, notFullyReadCount: Int, totalCount: Int, usesReaderViewText: Bool) -> [SummaryNotice] {
		if usedFeedTextOnly {
			return usesReaderViewText ? [.writtenFromFeedTextOnly] : []
		}
		if usedLowDataMode {
			return [.lowDataMode]
		}
		guard notFullyReadCount > 0 else {
			return []
		}
		if isArticleScope {
			return [.articleFromFeedText]
		}
		return [.sourcesNotFullyRead(count: notFullyReadCount, total: totalCount)]
	}
}
