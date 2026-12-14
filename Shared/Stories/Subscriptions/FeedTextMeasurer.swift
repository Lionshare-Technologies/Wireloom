//
//  FeedTextMeasurer.swift
//  Wireloom
//
//  How much text each feed carries (Technotes/SubscriptionsHealth.md): the
//  average length of the plain text of its recent articles, made plain the
//  way AI summaries make feed text plain (`StoryMemberFactory.plainText`).
//  Computed on demand, never stored.
//

import Foundation
import RSCore
import Account
import ArticlesDatabase
import StoryKit

enum FeedTextMeasurer {

	/// Feeds are fetched this many at a time, so the text held at once stays
	/// bounded and the account's database queue is never held for long.
	static let feedsPerFetch = 50

	/// The measurement for each of `feeds` that has articles, by feed ID.
	/// Feeds with no articles are missing: they have no recent articles.
	@MainActor static func measurements(for account: Account, feeds: [Feed], now: Date) async -> [String: FeedTextMeasurement] {
		let cutoffDate = now.addingTimeInterval(-FeedHealthRules.recentTextInterval)
		var measurements = [String: FeedTextMeasurement]()
		for chunk in feeds.map(\.feedID).chunked(into: feedsPerFetch) {
			let samples = await account.fetchRecentArticleTexts(feedIDs: Set(chunk), since: cutoffDate, minimumCountPerFeed: FeedHealthRules.fallbackArticleCount, maximumCountPerFeed: FeedHealthRules.maximumRecentArticleCount, maximumTextLength: FeedHealthRules.maximumTextLength)
			let chunkMeasurements = await measure(samples, now: now)
			measurements.merge(chunkMeasurements) { current, _ in current }
		}
		return measurements
	}

	/// Groups samples by feed (they arrive newest first within each feed),
	/// picks the articles to measure, and measures their plain text.
	@concurrent static func measure(_ samples: [ArticleTextSample], now: Date) async -> [String: FeedTextMeasurement] {
		var samplesByFeedID = [String: [ArticleTextSample]]()
		for sample in samples {
			samplesByFeedID[sample.feedID, default: []].append(sample)
		}

		var measurements = [String: FeedTextMeasurement]()
		for (feedID, feedSamples) in samplesByFeedID {
			let indexes = FeedHealthRules.indexesToMeasure(datesNewestFirst: feedSamples.map(\.date), now: now)
			let characterCounts = indexes.map { index in
				let plainText = StoryMemberFactory.plainText(feedSamples[index].text, maximumLength: FeedHealthRules.maximumTextLength)
				return FeedHealthRules.normalizedCharacterCount(plainText)
			}
			measurements[feedID] = FeedHealthRules.measurement(characterCounts: characterCounts)
		}
		return measurements
	}
}
