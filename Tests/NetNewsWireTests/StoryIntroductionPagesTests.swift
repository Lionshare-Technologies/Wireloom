//
//  StoryIntroductionPagesTests.swift
//  NetNewsWireTests
//
//  The introduction's pages (Technotes/PrePublishDesign.md 6): their order,
//  which are still to show, when the iCloud and Topics pages are left out,
//  the steps of one run (`StoryIntroductionFlow`), the default of the iCloud
//  page's switch, and its footer.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor struct StoryIntroductionPagesTests {

	// MARK: - Pending pages

	@Test func newUserGetsAllFourInOrder() {
		let pages = StoryIntroduction.pendingPages(completedPages: [], showsCloudPage: true, includesTopicsPage: false)
		#expect(pages == [.welcome, .summaries, .cloud, .sources])
	}

	@Test func existingUserGetsOnlyUnseenPages() {
		let pages = StoryIntroduction.pendingPages(completedPages: [.welcome, .summaries, .sources], showsCloudPage: true, includesTopicsPage: false)
		#expect(pages == [.cloud])
	}

	@Test func unseenPagesKeepTheirOrder() {
		let pages = StoryIntroduction.pendingPages(completedPages: [.summaries], showsCloudPage: true, includesTopicsPage: false)
		#expect(pages == [.welcome, .cloud, .sources])
	}

	@Test func cloudPageIsSkippedWhenNotNeeded() {
		#expect(StoryIntroduction.pendingPages(completedPages: [], showsCloudPage: false, includesTopicsPage: false) == [.welcome, .summaries, .sources])
		#expect(StoryIntroduction.pendingPages(completedPages: [.welcome, .summaries, .sources], showsCloudPage: false, includesTopicsPage: false).isEmpty)
	}

	@Test func nothingPendingOnceAllShown() {
		let pages = StoryIntroduction.pendingPages(completedPages: Set(StoryIntroduction.Page.allCases), showsCloudPage: true, includesTopicsPage: true)
		#expect(pages.isEmpty)
	}

	@Test func topicsPageIsLeftOutWhileSwitchedOff() {
		let pages = StoryIntroduction.pendingPages(completedPages: [], showsCloudPage: true, includesTopicsPage: false)
		#expect(!pages.contains(.topics))
		#expect(!StoryIntroduction.includesTopicsPage)
	}

	@Test func topicsPageComesLastWhenSwitchedOn() {
		let pages = StoryIntroduction.pendingPages(completedPages: [], showsCloudPage: false, includesTopicsPage: true)
		#expect(pages == [.welcome, .summaries, .sources, .topics])
	}

	@Test func topicsPageIsNeverShownAlone() {
		// Someone who finished the introduction before Topics existed.
		let finished: Set<StoryIntroduction.Page> = [.welcome, .summaries, .cloud, .sources]
		#expect(StoryIntroduction.pendingPages(completedPages: finished, showsCloudPage: true, includesTopicsPage: true).isEmpty)
		// Someone who quit halfway gets Topics after the rest.
		let pages = StoryIntroduction.pendingPages(completedPages: [.welcome, .summaries], showsCloudPage: true, includesTopicsPage: true)
		#expect(pages == [.cloud, .sources, .topics])
	}

	@Test func optionalPages() {
		#expect(!StoryIntroduction.Page.welcome.isOptional)
		#expect(!StoryIntroduction.Page.cloud.isOptional)
		#expect(StoryIntroduction.Page.summaries.isOptional)
		#expect(StoryIntroduction.Page.sources.isOptional)
		#expect(StoryIntroduction.Page.topics.isOptional)
	}

	@Test func pageAfter() {
		let pages: [StoryIntroduction.Page] = [.welcome, .cloud, .sources]
		#expect(StoryIntroduction.page(after: .welcome, in: pages) == .cloud)
		#expect(StoryIntroduction.page(after: .cloud, in: pages) == .sources)
		#expect(StoryIntroduction.page(after: .sources, in: pages) == nil)
		#expect(StoryIntroduction.page(after: .summaries, in: pages) == nil)
	}

	// MARK: - Flow

	@Test func flowCountsAndAdvances() {
		let flow = StoryIntroductionFlow(pages: [.welcome, .summaries, .sources], recordsCompletion: false)
		#expect(flow.pageNumber == 1)
		#expect(flow.pageCount == 3)
		#expect(!flow.canGoBack)
		flow.advance()
		#expect(flow.currentPage == .summaries)
		#expect(flow.pageNumber == 2)
		#expect(flow.canGoBack)
		flow.goBack()
		#expect(flow.currentPage == .welcome)
		#expect(!flow.canGoBack)
	}

	@Test func flowIgnoresAStepFromAPageNoLongerCurrent() {
		let flow = StoryIntroductionFlow(pages: [.welcome, .summaries, .sources], recordsCompletion: false)
		flow.advance(from: .welcome)
		// A second tap on Welcome's button while Summaries comes in.
		flow.advance(from: .welcome)
		#expect(flow.currentPage == .summaries)
		#expect(flow.path == [.summaries])
	}

	@Test func flowAppliesChoiceOnAdvanceNotOnSkip() {
		let flow = StoryIntroductionFlow(pages: [.summaries, .sources], recordsCompletion: false)
		let recorder = FlowRecorder()
		flow.applyPendingChoice = { page in
			recorder.appliedPages.append(page)
			return true
		}
		flow.skip()
		#expect(recorder.appliedPages.isEmpty)
		#expect(flow.currentPage == .sources)
		flow.goBack()
		flow.advance()
		#expect(recorder.appliedPages == [.summaries])
	}

	@Test func flowStaysWhenTheChoiceCannotBeApplied() {
		let flow = StoryIntroductionFlow(pages: [.summaries, .sources], recordsCompletion: false)
		flow.applyPendingChoice = { _ in false }
		flow.advance()
		#expect(flow.currentPage == .summaries)
	}

	@Test func welcomeCannotBeSkipped() {
		let flow = StoryIntroductionFlow(pages: [.welcome, .summaries], recordsCompletion: false)
		#expect(!flow.canSkip)
		flow.skip()
		#expect(flow.currentPage == .welcome)
	}

	@Test func flowFinishesOnceAfterTheLastPage() {
		let flow = StoryIntroductionFlow(pages: [.welcome, .sources], recordsCompletion: false)
		let recorder = FlowRecorder()
		flow.finishHandler = {
			recorder.finishCount += 1
		}
		flow.advance()
		flow.advance()
		flow.advance()
		#expect(flow.isFinished)
		#expect(recorder.finishCount == 1)
		#expect(!flow.canGoBack)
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

/// What a flow's handlers were called with.
@MainActor private final class FlowRecorder {
	var appliedPages = [StoryIntroduction.Page]()
	var finishCount = 0
}
