//
//  OpenRSSOrgPriorityTests.swift
//  RSWebTests
//
//  Wireloom: openrss.org URLs given priority pass DownloadSession's hourly openrss.org limit.
//

import Foundation
import Testing
@testable import RSWeb

@MainActor @Suite struct OpenRSSOrgPriorityTests {

	private let otherURL: URL
	private let openRSSURL1: URL
	private let openRSSURL2: URL

	init() throws {
		otherURL = try #require(URL(string: "https://example.com/feed.xml"))
		openRSSURL1 = try #require(URL(string: "https://openrss.org/www.example.org"))
		openRSSURL2 = try #require(URL(string: "https://openrss.org/www.example.net"))
	}

	@Test func priorityOpenRSSOrgURLPassesWithOtherFeeds() {
		let urls: Set<URL> = [otherURL, openRSSURL1, openRSSURL2]
		let filtered = DownloadSession.filteredURLs(urls, openRSSOrgPriorityURLs: [openRSSURL2])

		#expect(filtered.contains(otherURL))
		#expect(filtered.contains(openRSSURL2))
	}

	@Test func priorityDoesNotAddURLsThatWereNotRequested() {
		let urls: Set<URL> = [otherURL]
		let filtered = DownloadSession.filteredURLs(urls, openRSSOrgPriorityURLs: [openRSSURL1])

		#expect(filtered == [otherURL])
	}

	@Test func atMostOneNonPriorityOpenRSSOrgURLPasses() {
		let urls: Set<URL> = [otherURL, openRSSURL1, openRSSURL2]
		let filtered = DownloadSession.filteredURLs(urls, openRSSOrgPriorityURLs: [])

		#expect(filtered.contains(otherURL))
		#expect(filtered.filter { $0.isOpenRSSOrgURL }.count <= 1)
	}
}
