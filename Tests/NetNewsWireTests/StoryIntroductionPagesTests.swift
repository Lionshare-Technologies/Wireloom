//
//  StoryIntroductionPagesTests.swift
//  NetNewsWireTests
//
//  The introduction's pages (Technotes/PrePublishDesign.md 6): their order,
//  which are still to show, when the iCloud page is left out, the default of
//  the iCloud page's switch, and its footer.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor struct StoryIntroductionPagesTests {

	// MARK: - Pending pages

	@Test func newUserGetsAllFourInOrder() {
		let pages = StoryIntroduction.pendingPages(shownPages: [], showsCloudPage: true)
		#expect(pages == [.welcome, .summaries, .cloud, .sources])
	}

	@Test func existingUserGetsOnlyUnseenPages() {
		let pages = StoryIntroduction.pendingPages(shownPages: [.welcome, .summaries, .sources], showsCloudPage: true)
		#expect(pages == [.cloud])
	}

	@Test func unseenPagesKeepTheirOrder() {
		let pages = StoryIntroduction.pendingPages(shownPages: [.summaries], showsCloudPage: true)
		#expect(pages == [.welcome, .cloud, .sources])
	}

	@Test func cloudPageIsSkippedWhenNotNeeded() {
		#expect(StoryIntroduction.pendingPages(shownPages: [], showsCloudPage: false) == [.welcome, .summaries, .sources])
		#expect(StoryIntroduction.pendingPages(shownPages: [.welcome, .summaries, .sources], showsCloudPage: false).isEmpty)
	}

	@Test func nothingPendingOnceAllShown() {
		let pages = StoryIntroduction.pendingPages(shownPages: Set(StoryIntroduction.Page.allCases), showsCloudPage: true)
		#expect(pages.isEmpty)
	}

	@Test func pageAfter() {
		let pages: [StoryIntroduction.Page] = [.welcome, .cloud, .sources]
		#expect(StoryIntroduction.page(after: .welcome, in: pages) == .cloud)
		#expect(StoryIntroduction.page(after: .cloud, in: pages) == .sources)
		#expect(StoryIntroduction.page(after: .sources, in: pages) == nil)
		#expect(StoryIntroduction.page(after: .summaries, in: pages) == nil)
	}

	// MARK: - Welcome

	@Test func welcomeTopics() {
		let topics = StoryIntroduction.topics
		#expect(topics.map(\.symbolName) == ["square.stack.3d.up.fill", "circle.lefthalf.filled", "list.bullet"])
		#expect(topics.map(\.title) == ["Stories", "Coverage Gaps", "Feeds"])
		#expect(Set(topics.map(\.id)).count == topics.count)
		#expect(!topics.map(\.id).contains(StoryIntroduction.leanLabelsTopic.id))
	}

	// MARK: - iCloud page

	@Test func switchIsOnOnlyWhenTheLocalAccountHasNoFeeds() {
		#expect(CloudIntroductionModel.turnsOffLocalAccountByDefault(localFeedCount: 0))
		#expect(!CloudIntroductionModel.turnsOffLocalAccountByDefault(localFeedCount: 1))
		#expect(!CloudIntroductionModel.turnsOffLocalAccountByDefault(localFeedCount: 12))
	}

	@Test func localAccountFooter() {
		#expect(CloudIntroductionStrings.localAccountFooter(turnsOffLocalAccount: true, accountName: "On My iPhone", feedCount: 0) == "Your feeds will be kept in iCloud only. You can turn the account back on in Settings.")
		#expect(CloudIntroductionStrings.localAccountFooter(turnsOffLocalAccount: false, accountName: "On My iPhone", feedCount: 12) == "“On My iPhone” has 12 feeds. They stay on this device and are not moved to iCloud.")
		#expect(CloudIntroductionStrings.localAccountFooter(turnsOffLocalAccount: false, accountName: "On My Mac", feedCount: 1) == "“On My Mac” has 1 feed. It stays on this device and is not moved to iCloud.")
		#expect(CloudIntroductionStrings.localAccountSwitchLabel(accountName: "On My Mac") == "Turn Off “On My Mac”")
	}
}
