//
//  FeedHealthTests.swift
//  StoryKitTests
//
//  The Subscriptions screen's rules (Technotes/SubscriptionsHealth.md).
//

import Foundation
import Testing
import StoryKit

@Suite struct FeedHealthTests {

	private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

	private func daysAgo(_ days: Double) -> Date {
		now.addingTimeInterval(-days * 24 * 60 * 60)
	}

	private func hoursAgo(_ hours: Double) -> Date {
		now.addingTimeInterval(-hours * 60 * 60)
	}

	// MARK: - Activity

	/// The activity of a feed fetched successfully, as most are.
	private func activity(_ newestArticleDate: Date?) -> FeedActivity {
		FeedHealthRules.activity(newestArticleDate: newestArticleDate, lastFetchFailed: false, isThrottled: false, nextAttemptDate: nil, hasBeenFetched: true, now: now)
	}

	@Test func staleAfterThirtyDays() {
		#expect(FeedHealthRules.staleInterval == 30 * 24 * 60 * 60)
		#expect(activity(daysAgo(29)) == .active(newestArticleDate: daysAgo(29)))
		#expect(activity(daysAgo(30)) == .active(newestArticleDate: daysAgo(30)))
		#expect(activity(daysAgo(31)) == .stale(newestArticleDate: daysAgo(31)))
		#expect(activity(daysAgo(31)).isStale)
		#expect(activity(daysAgo(31)).needsAttention)
		#expect(!activity(daysAgo(29)).needsAttention)
	}

	@Test func fetchedFeedWithNoArticles() {
		let result = activity(nil)
		#expect(result == .noArticles)
		#expect(!result.isStale)
		#expect(result.needsAttention)
		#expect(result.newestArticleDate == nil)
		#expect(result.nextAttemptDate == nil)
	}

	@Test func feedWithNoArticlesWaitingToSync() {
		let nextAttempt = now.addingTimeInterval(20 * 60)
		let activity = FeedHealthRules.activity(newestArticleDate: nil, lastFetchFailed: false, isThrottled: true, nextAttemptDate: nextAttempt, hasBeenFetched: false, now: now)
		#expect(activity == .waitingToSync(nextAttemptDate: nextAttempt))
		#expect(activity.nextAttemptDate == nextAttempt)
		#expect(activity.needsAttention)
		let unknownDate = FeedHealthRules.activity(newestArticleDate: nil, lastFetchFailed: false, isThrottled: true, nextAttemptDate: nil, hasBeenFetched: false, now: now)
		#expect(unknownDate == .waitingToSync(nextAttemptDate: nil))
	}

	@Test func feedWithNoArticlesThatCouldNotBeFetched() {
		let activity = FeedHealthRules.activity(newestArticleDate: nil, lastFetchFailed: true, isThrottled: false, nextAttemptDate: nil, hasBeenFetched: true, now: now)
		#expect(activity == .couldNotBeFetched)
		#expect(activity.needsAttention)
	}

	@Test func feedWithNoArticlesNotFetchedYet() {
		let activity = FeedHealthRules.activity(newestArticleDate: nil, lastFetchFailed: false, isThrottled: false, nextAttemptDate: nil, hasBeenFetched: false, now: now)
		#expect(activity == .notFetchedYet)
		#expect(activity.needsAttention)
	}

	/// Error, then throttled, then empty, then not fetched yet.
	@Test func reasonsForNoArticlesInOrder() {
		let nextAttempt = now.addingTimeInterval(60)
		func reason(failed: Bool, throttled: Bool, fetched: Bool) -> FeedActivity {
			FeedHealthRules.activity(newestArticleDate: nil, lastFetchFailed: failed, isThrottled: throttled, nextAttemptDate: nextAttempt, hasBeenFetched: fetched, now: now)
		}
		#expect(reason(failed: true, throttled: true, fetched: true) == .couldNotBeFetched)
		#expect(reason(failed: true, throttled: true, fetched: false) == .couldNotBeFetched)
		#expect(reason(failed: true, throttled: false, fetched: false) == .couldNotBeFetched)
		#expect(reason(failed: false, throttled: true, fetched: true) == .waitingToSync(nextAttemptDate: nextAttempt))
		#expect(reason(failed: false, throttled: true, fetched: false) == .waitingToSync(nextAttemptDate: nextAttempt))
		#expect(reason(failed: false, throttled: false, fetched: true) == .noArticles)
		#expect(reason(failed: false, throttled: false, fetched: false) == .notFetchedYet)
	}

	/// A feed with articles is active or stale, whatever its last fetch did.
	@Test func articlesOutweighFetchState() {
		let recent = hoursAgo(2)
		let failed = FeedHealthRules.activity(newestArticleDate: recent, lastFetchFailed: true, isThrottled: true, nextAttemptDate: nil, hasBeenFetched: false, now: now)
		#expect(failed == .active(newestArticleDate: recent))
		let old = daysAgo(40)
		let staleAndFailed = FeedHealthRules.activity(newestArticleDate: old, lastFetchFailed: true, isThrottled: false, nextAttemptDate: nil, hasBeenFetched: true, now: now)
		#expect(staleAndFailed == .stale(newestArticleDate: old))
	}

	@Test func httpErrorsAreFourHundredAndUp() {
		#expect(!FeedHealthRules.isHTTPError(nil))
		#expect(!FeedHealthRules.isHTTPError(200))
		#expect(!FeedHealthRules.isHTTPError(304))
		#expect(FeedHealthRules.isHTTPError(400))
		#expect(FeedHealthRules.isHTTPError(404))
		#expect(FeedHealthRules.isHTTPError(410))
		#expect(FeedHealthRules.isHTTPError(503))
	}

	// MARK: - Feed text

	@Test func tiers() {
		#expect(FeedHealthRules.textTier(averageCharacterCount: nil) == .noRecentArticles)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 0) == .shortExcerpts)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 599) == .shortExcerpts)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 600) == .partial)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 1499) == .partial)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 1500) == .fullText)
		#expect(FeedHealthRules.textTier(averageCharacterCount: 40_000) == .fullText)
	}

	@Test func measurementAveragesAndCountsWords() {
		let measurement = FeedHealthRules.measurement(characterCounts: [500, 700, 1203])
		#expect(measurement.averageCharacterCount == 801)
		#expect(measurement.articleCount == 3)
		#expect(measurement.tier == .partial)
		#expect(measurement.averageWordCount == 134)
		#expect(FeedHealthRules.measurement(characterCounts: []) == .noRecentArticles)
		#expect(FeedTextMeasurement.noRecentArticles.tier == .noRecentArticles)
		#expect(FeedTextMeasurement.noRecentArticles.averageWordCount == nil)
	}

	@Test func wordsAreSixCharactersRounded() {
		#expect(FeedHealthRules.wordCount(characterCount: 0) == 0)
		#expect(FeedHealthRules.wordCount(characterCount: 2) == 0)
		#expect(FeedHealthRules.wordCount(characterCount: 3) == 1)
		#expect(FeedHealthRules.wordCount(characterCount: 600) == 100)
		#expect(FeedHealthRules.wordCount(characterCount: 1500) == 250)
	}

	@Test func recentArticlesAreMeasuredWhenThereAreThree() {
		let dates = [hoursAgo(1), hoursAgo(20), hoursAgo(47), hoursAgo(49), hoursAgo(100)]
		#expect(FeedHealthRules.indexesToMeasure(datesNewestFirst: dates, now: now) == 0..<3)
	}

	@Test func newestTenWhenFewerThanThreeAreRecent() {
		let dates = [hoursAgo(1), hoursAgo(20)] + (1...12).map { daysAgo(Double($0) + 2) }
		#expect(FeedHealthRules.indexesToMeasure(datesNewestFirst: dates, now: now) == 0..<10)
		let fewDates = [daysAgo(5), daysAgo(6)]
		#expect(FeedHealthRules.indexesToMeasure(datesNewestFirst: fewDates, now: now) == 0..<2)
		#expect(FeedHealthRules.indexesToMeasure(datesNewestFirst: [], now: now).isEmpty)
	}

	@Test func recentArticlesAreCapped() {
		let dates = (0..<80).map { hoursAgo(Double($0) * 0.5) }
		#expect(FeedHealthRules.indexesToMeasure(datesNewestFirst: dates, now: now) == 0..<FeedHealthRules.maximumRecentArticleCount)
	}

	@Test func whiteSpaceRunsCountOnce() {
		#expect(FeedHealthRules.normalizedCharacterCount("") == 0)
		#expect(FeedHealthRules.normalizedCharacterCount("   \n ") == 0)
		#expect(FeedHealthRules.normalizedCharacterCount("abc") == 3)
		#expect(FeedHealthRules.normalizedCharacterCount("  a \n\n\t b  ") == 3)
		#expect(FeedHealthRules.normalizedCharacterCount("one two") == 7)
	}

	// MARK: - Reader View

	@Test func readerViewOutcomes() {
		#expect(FeedHealthRules.readerViewOutcome(extractedCharacterCount: 0) == .blocked)
		#expect(FeedHealthRules.readerViewOutcome(extractedCharacterCount: 599) == .blocked)
		#expect(FeedHealthRules.readerViewOutcome(extractedCharacterCount: 600) == .works)
		for code in [401, 402, 403, 429, 451] {
			#expect(FeedHealthRules.readerViewOutcome(httpStatusCode: code) == .blocked)
		}
		for code in [400, 404, 410, 500, 503] {
			#expect(FeedHealthRules.readerViewOutcome(httpStatusCode: code) == nil)
		}
	}

	@Test func readerViewStatusFromStoredOutcome() {
		#expect(ReaderViewStatus(outcome: nil, date: nil) == .notTried)
		#expect(ReaderViewStatus(outcome: .works, date: nil) == .notTried)
		#expect(ReaderViewStatus(outcome: .works, date: now) == .works(now))
		#expect(ReaderViewStatus(outcome: .blocked, date: now) == .blocked(now))
		#expect(ReaderViewStatus.blocked(now).date == now)
		#expect(ReaderViewStatus.notTried.date == nil)
	}

	// MARK: - Overall

	@Test func staleOrErrorNeedsAttention() {
		let stale = FeedActivity.stale(newestArticleDate: daysAgo(40))
		let active = FeedActivity.active(newestArticleDate: hoursAgo(2))
		#expect(FeedHealthRules.health(activity: stale, responseCode: 200, textTier: .fullText, readerViewStatus: .works(now)) == .needsAttention)
		#expect(FeedHealthRules.health(activity: active, responseCode: 404, textTier: .fullText, readerViewStatus: .works(now)) == .needsAttention)
		#expect(FeedHealthRules.health(activity: .couldNotBeFetched, responseCode: 410, textTier: .noRecentArticles, readerViewStatus: .notTried) == .needsAttention)
	}

	/// A failure other than an HTTP status, such as a time-out, also needs attention, articles or not.
	@Test func recordedFetchFailureNeedsAttention() {
		let active = FeedActivity.active(newestArticleDate: hoursAgo(2))
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, hasFetchFailure: true, textTier: .fullText, readerViewStatus: .works(now)) == .needsAttention)
		#expect(FeedHealthRules.health(activity: .couldNotBeFetched, responseCode: nil, hasFetchFailure: true, textTier: .noRecentArticles, readerViewStatus: .notTried) == .needsAttention)
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, hasFetchFailure: false, textTier: .fullText, readerViewStatus: .works(now)) == .healthy)
	}

	@Test func shortExcerptsWithoutReaderViewAreLimited() {
		let active = FeedActivity.active(newestArticleDate: hoursAgo(2))
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, textTier: .shortExcerpts, readerViewStatus: .notTried) == .limited)
		#expect(FeedHealthRules.health(activity: active, responseCode: nil, textTier: .shortExcerpts, readerViewStatus: .blocked(now)) == .limited)
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, textTier: .shortExcerpts, readerViewStatus: .works(now)) == .healthy)
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, textTier: .partial, readerViewStatus: .blocked(now)) == .healthy)
		#expect(FeedHealthRules.health(activity: active, responseCode: 200, textTier: .fullText, readerViewStatus: .notTried) == .healthy)
	}

	@Test func feedsWithNoArticlesNeedAttention() {
		let noArticleActivities: [FeedActivity] = [.noArticles, .notFetchedYet, .waitingToSync(nextAttemptDate: nil), .waitingToSync(nextAttemptDate: now), .couldNotBeFetched]
		for activity in noArticleActivities {
			#expect(FeedHealthRules.health(activity: activity, responseCode: nil, textTier: .noRecentArticles, readerViewStatus: .notTried) == .needsAttention)
			#expect(FeedHealthRules.health(activity: activity, responseCode: 304, textTier: .noRecentArticles, readerViewStatus: .works(now)) == .needsAttention)
		}
	}

	@Test func levelsSortWorstFirst() {
		#expect([FeedHealthLevel.healthy, .needsAttention, .limited].sorted() == [.needsAttention, .limited, .healthy])
	}
}
