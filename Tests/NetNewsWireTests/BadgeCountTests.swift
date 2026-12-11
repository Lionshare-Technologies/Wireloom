//
//  BadgeCountTests.swift
//  NetNewsWireTests
//
//  Tests for the Badge Count setting: which list’s unread count is the
//  number on the app’s icon.
//

import Foundation
import Testing

@testable import NetNewsWire

struct BadgeCountTests {

	@Test func choicesAreInTheOrderTheSettingListsThem() {
		let expected: [BadgeCount] = [.stories, .coverageGaps, .today, .allUnread]

		#expect(BadgeCount.allCases == expected)
	}

	@Test func rawValuesAreStable() {
		// The raw values are what is stored in the user defaults.
		#expect(BadgeCount.stories.rawValue == "stories")
		#expect(BadgeCount.coverageGaps.rawValue == "coverageGaps")
		#expect(BadgeCount.today.rawValue == "today")
		#expect(BadgeCount.allUnread.rawValue == "allUnread")
	}

	@Test func eachChoiceCountsItsOwnList() {
		#expect(BadgeCount.stories.unreadCount(stories: 1, coverageGaps: 2, today: 3, allUnread: 4) == 1)
		#expect(BadgeCount.coverageGaps.unreadCount(stories: 1, coverageGaps: 2, today: 3, allUnread: 4) == 2)
		#expect(BadgeCount.today.unreadCount(stories: 1, coverageGaps: 2, today: 3, allUnread: 4) == 3)
		#expect(BadgeCount.allUnread.unreadCount(stories: 1, coverageGaps: 2, today: 3, allUnread: 4) == 4)
	}

	@Test func noStoriesIsZeroAndNeverAnotherList() {
		#expect(BadgeCount.stories.unreadCount(stories: 0, coverageGaps: 2, today: 3, allUnread: 4) == 0)
		#expect(BadgeCount.coverageGaps.unreadCount(stories: 1, coverageGaps: 0, today: 3, allUnread: 4) == 0)
		#expect(BadgeCount.today.unreadCount(stories: 1, coverageGaps: 2, today: 0, allUnread: 4) == 0)
	}
}
