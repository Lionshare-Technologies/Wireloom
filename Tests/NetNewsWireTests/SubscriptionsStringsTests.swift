//
//  SubscriptionsStringsTests.swift
//  NetNewsWireTests
//
//  The wording of the Subscriptions screen (Technotes/SubscriptionsHealth.md).
//  The rules themselves are tested in StoryKit (FeedHealthTests).
//

import Foundation
import Testing
import StoryKit

@testable import NetNewsWire

@MainActor struct SubscriptionsStringsTests {

	private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

	@Test func names() {
		#expect(SubscriptionsStrings.title == "Subscriptions")
		#expect(SubscriptionsStrings.healthName(.needsAttention) == "Needs Attention")
		#expect(SubscriptionsStrings.healthName(.limited) == "Limited")
		#expect(SubscriptionsStrings.healthName(.healthy) == "Healthy")
		#expect(SubscriptionsStrings.filterName(.all) == "All")
		#expect(SubscriptionsStrings.filterName(.limited) == "Limited")
		#expect(SubscriptionsStrings.feedTextName(.fullText) == "Full text")
		#expect(SubscriptionsStrings.feedTextName(.partial) == "Partial text")
		#expect(SubscriptionsStrings.feedTextName(.shortExcerpts) == "Short excerpts")
		#expect(SubscriptionsStrings.feedTextName(.noRecentArticles) == "No recent articles")
		#expect(SubscriptionsStrings.readerViewName(.works(now)) == "Works")
		#expect(SubscriptionsStrings.readerViewName(.blocked(now)) == "Blocked")
		#expect(SubscriptionsStrings.readerViewName(.notTried) == "Not tried yet")
	}

	@Test func numbers() {
		#expect(SubscriptionsStrings.feedError(404) == "Feed error (404)")
		#expect(SubscriptionsStrings.averageWords(250) == "About 250 words per article")
	}

	@Test func activity() {
		let threeDaysAgo = now.addingTimeInterval(-3 * 24 * 60 * 60)
		#expect(SubscriptionsStrings.lastArticle(threeDaysAgo, now: now) == "Last article 3 days ago")
		#expect(SubscriptionsStrings.activityText(.noArticles, now: now) == "No articles")
		#expect(SubscriptionsStrings.activityText(.waitingToSync(nextAttemptDate: now), now: now) == "Waiting to sync")
		#expect(SubscriptionsStrings.activityText(.couldNotBeFetched, now: now) == "Could not be fetched")
		#expect(SubscriptionsStrings.activityText(.notFetchedYet, now: now) == "Not fetched yet")
		let fortyDaysAgo = now.addingTimeInterval(-40 * 24 * 60 * 60)
		#expect(SubscriptionsStrings.activityText(.stale(newestArticleDate: fortyDaysAgo), now: now).hasPrefix("Stale, last article "))
	}

	@Test func everyHealthLevelHasAnExplanation() {
		for level in FeedHealthLevel.allCases {
			#expect(!SubscriptionsStrings.healthExplanation(level).isEmpty)
		}
	}

	@Test func filtersMatchHealth() {
		#expect(SubscriptionFilter.all.includes(.limited))
		#expect(SubscriptionFilter.needsAttention.includes(.needsAttention))
		#expect(!SubscriptionFilter.needsAttention.includes(.healthy))
		#expect(SubscriptionFilter.healthy.includes(.healthy))
		#expect(!SubscriptionFilter.limited.includes(.healthy))
	}
}
