//
//  TestHelpers.swift
//  StoriesDatabaseTests
//

import Foundation
import StoryKit

/// A fixed "now", so tests never depend on the clock.
let referenceDate = Date(timeIntervalSinceReferenceDate: 800_000_000)

func hoursBefore(_ hours: Double, _ date: Date = referenceDate) -> Date {
	date.addingTimeInterval(-hours * 60 * 60)
}

func makeMember(_ articleID: String, feedID: String, title: String, leadText: String = "", date: Date = hoursBefore(1), accountID: String = "account-1", language: String? = "en") -> StoryMember {
	StoryMember(accountID: accountID, articleID: articleID, feedID: feedID, title: title, leadText: leadText, language: language, date: date)
}

func makeStory(_ storyID: String, _ members: [StoryMember]) -> Story? {
	Story(id: storyID, members: members)
}

// Two headlines about one event, and one about something else.
let rateHeadlineA = "Norway central bank raises interest rates to fight inflation"
let rateHeadlineB = "Central bank of Norway raises interest rates to fight stubborn inflation"
let unrelatedHeadline = "Local team wins basketball championship after overtime thriller"
