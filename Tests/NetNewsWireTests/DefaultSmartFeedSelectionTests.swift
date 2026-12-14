//
//  DefaultSmartFeedSelectionTests.swift
//  NetNewsWireTests
//
//  Tests for the smart feed selected when nothing else is: at first launch,
//  and when the restored selection is a smart feed that is now hidden.
//

import Foundation
import Testing

@testable import NetNewsWire

struct DefaultSmartFeedSelectionTests {

	private let stories = "StoriesFeedDelegate"
	private let coverageGaps = "CoverageGapsFeedDelegate"
	private let starred = "StarredFeedDelegate"
	private let today = "TodayFeedDelegate"
	private let allUnread = "UnreadFeed"
	private let subscriptions = "SubscriptionsSidebarItem"

	private func selection(_ shown: [String]) -> String? {
		DefaultSmartFeedSelection.identifier(shown: shown, stories: stories, notArticleLists: [subscriptions])
	}

	@Test func storiesWhenShown() {
		#expect(selection([stories, coverageGaps, starred, today, allUnread, subscriptions]) == stories)
	}

	@Test func storiesEvenWhenNotFirst() {
		#expect(selection([coverageGaps, stories, subscriptions]) == stories)
	}

	@Test func firstShownSmartFeedWhenStoriesIsHidden() {
		#expect(selection([coverageGaps, starred, subscriptions]) == coverageGaps)
		#expect(selection([starred, today, subscriptions]) == starred)
		#expect(selection([allUnread, subscriptions]) == allUnread)
	}

	@Test func neverSubscriptions() {
		#expect(selection([subscriptions]) == nil)
	}

	@Test func noneWhenNothingIsShown() {
		#expect(selection([]) == nil)
	}
}
