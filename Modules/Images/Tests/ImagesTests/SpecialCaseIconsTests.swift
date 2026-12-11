//
//  SpecialCaseIconsTests.swift
//  ImagesTests
//
//  Wireloom: which feeds’ icons are left unused.
//

import Foundation
import Testing
import RSWeb
@testable import Images

struct SpecialCaseIconsTests {

	@Test func openRSSFeedUsesAnIconOnAnotherHost() {
		let feedURL = "https://openrss.org/feed/www.cnn.com"

		#expect(!SpecialCase.skipsIcon(feedURL: feedURL, iconOrHomePageURL: "https://www.cnn.com/media/sites/cnn/apple-touch-icon.png"))
		#expect(!SpecialCase.skipsIcon(feedURL: feedURL, iconOrHomePageURL: "https://www.cnn.com"))
	}

	@Test func openRSSFeedSkipsAnIconOnOpenRSS() {
		#expect(SpecialCase.skipsIcon(feedURL: "https://openrss.org/feed/www.cnn.com", iconOrHomePageURL: "https://openrss.org/icon.png"))
	}

	@Test func otherListedHostsAreSkippedAsBefore() {
		#expect(SpecialCase.skipsIcon(feedURL: "https://xkcd.com/rss.xml", iconOrHomePageURL: "https://imgs.example.com/icon.png"))
		#expect(SpecialCase.skipsIcon(feedURL: "https://example.com/feed", iconOrHomePageURL: "https://xkcd.com/"))
	}

	@Test func unlistedFeedsAreNotSkipped() {
		#expect(!SpecialCase.skipsIcon(feedURL: "https://example.com/feed", iconOrHomePageURL: "https://example.com/icon.png"))
	}
}
