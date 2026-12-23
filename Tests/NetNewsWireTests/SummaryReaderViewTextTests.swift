//
//  SummaryReaderViewTextTests.swift
//  NetNewsWireTests
//
//  Feed text by default, Reader View text by consent (Technotes/PrePublishPlan.md,
//  workstream B): the "Limited source text." warning, how it replaces the
//  notices that say the same thing, and the wording of the warning and the
//  disclaimer. The gatherer and the stored record are tested in their own
//  packages (StorySummarizer, StoriesDatabase).
//

import Foundation
import Testing
import StoryKit

@testable import NetNewsWire

@MainActor struct SummaryReaderViewTextTests {

	private let shortText = "A short excerpt from the feed."
	private let longText = String(repeating: "The full text of the article, as the feed carries it. ", count: 20)

	// MARK: - Warning

	@Test func warningFromFeedText() throws {
		#expect(SummaryIncompleteDataWarning(feedTexts: [longText], isArticleScope: true) == nil)
		#expect(SummaryIncompleteDataWarning(feedTexts: [], isArticleScope: false) == nil)

		let article = try #require(SummaryIncompleteDataWarning(feedTexts: [shortText], isArticleScope: true))
		#expect(article == SummaryIncompleteDataWarning(shortSourceCount: 1, totalSourceCount: 1, isArticleScope: true))
		#expect(article.isEverySource)

		let story = try #require(SummaryIncompleteDataWarning(feedTexts: [shortText, longText, "", longText, longText], isArticleScope: false))
		#expect(story == SummaryIncompleteDataWarning(shortSourceCount: 2, totalSourceCount: 5, isArticleScope: false))
		#expect(!story.isEverySource)
	}

	@Test func warningFromAStoredSummary() throws {
		// 120 characters, 2,400, and a source that was not read.
		let story = try #require(SummaryIncompleteDataWarning(textLengths: [120, 2_400, 0], isArticleScope: false))
		#expect(story == SummaryIncompleteDataWarning(shortSourceCount: 2, totalSourceCount: 3, isArticleScope: false))
		#expect(SummaryIncompleteDataWarning(textLengths: [600, 2_400], isArticleScope: false) == nil)
		#expect(SummaryIncompleteDataWarning(textLengths: [599], isArticleScope: true) != nil)
	}

	// MARK: - Hiding the warning

	@Test func warningHiddenWhenTurnedOffOrHiddenForTheTarget() {
		let warning = SummaryIncompleteDataWarning(shortSourceCount: 2, totalSourceCount: 5, isArticleScope: false)
		#expect(SummaryIncompleteDataWarning.visible(warning, warnsAboutLimitedSourceText: true, isHidden: false) == warning)
		#expect(SummaryIncompleteDataWarning.visible(warning, warnsAboutLimitedSourceText: false, isHidden: false) == nil)
		#expect(SummaryIncompleteDataWarning.visible(warning, warnsAboutLimitedSourceText: true, isHidden: true) == nil)
		#expect(SummaryIncompleteDataWarning.visible(nil, warnsAboutLimitedSourceText: true, isHidden: false) == nil)
	}

	@Test func hiddenWarningsKeepTheMostRecent() {
		var hidden = HiddenLimitedSourceTextWarnings(capacity: 3)
		for key in ["a", "b", "c"] {
			hidden.insert(key)
		}
		#expect(hidden.keys == ["a", "b", "c"])

		// Hiding again moves it to the most recent, without a duplicate.
		hidden.insert("a")
		#expect(hidden.keys == ["b", "c", "a"])

		// Past the cap, the oldest goes.
		hidden.insert("d")
		#expect(hidden.keys == ["c", "a", "d"])
		#expect(!hidden.contains("b"))
		#expect(hidden.contains("d"))
	}

	@Test func hiddenWarningsAreCappedWhenRead() {
		let stored = (0..<600).map { "story\t\($0)" }
		let hidden = HiddenLimitedSourceTextWarnings(keys: stored)
		#expect(HiddenLimitedSourceTextWarnings.defaultCapacity == 500)
		#expect(hidden.keys.count == 500)
		#expect(hidden.keys.first == "story\t100")
		#expect(hidden.contains("story\t599"))
		#expect(!hidden.contains("story\t99"))
	}

	@Test func hiddenWarningKeysDifferByTarget() {
		let article = SummaryTarget.article(ArticleKey(accountID: "account", articleID: "story-1"))
		let story = SummaryTarget.story("story-1")
		#expect(article.hiddenWarningKey != story.hiddenWarningKey)
		#expect(story.hiddenWarningKey == SummaryTarget.story("story-1").hiddenWarningKey)
	}

	// MARK: - Notices

	@Test func feedTextOnlyReplacesTheReadNotices() {
		// The setting is still off: the warning says it, so no notice does.
		#expect(SummaryNotice.readNotices(usedFeedTextOnly: true, usedLowDataMode: false, isArticleScope: true, notFullyReadCount: 1, totalCount: 1, usesReaderViewText: false).isEmpty)
		#expect(SummaryNotice.readNotices(usedFeedTextOnly: true, usedLowDataMode: false, isArticleScope: false, notFullyReadCount: 3, totalCount: 5, usesReaderViewText: false).isEmpty)

		// Turned on since: offer to write it again, with Update.
		let afterConsent = SummaryNotice.readNotices(usedFeedTextOnly: true, usedLowDataMode: false, isArticleScope: false, notFullyReadCount: 3, totalCount: 5, usesReaderViewText: true)
		#expect(afterConsent == [.writtenFromFeedTextOnly])
		#expect(SummaryNotice.writtenFromFeedTextOnly.isOutOfDate)
		#expect(SummaryNotice.writtenFromFeedTextOnly.hasUpdateButton)
		#expect(StorySummaryStrings.text(for: .writtenFromFeedTextOnly) == "This summary was written only from the text in the feed.")
	}

	@Test func otherSummariesKeepTheirNotices() {
		for usesReaderViewText in [false, true] {
			#expect(SummaryNotice.readNotices(usedFeedTextOnly: false, usedLowDataMode: true, isArticleScope: true, notFullyReadCount: 1, totalCount: 1, usesReaderViewText: usesReaderViewText) == [.lowDataMode])
			#expect(SummaryNotice.readNotices(usedFeedTextOnly: false, usedLowDataMode: false, isArticleScope: true, notFullyReadCount: 1, totalCount: 1, usesReaderViewText: usesReaderViewText) == [.articleFromFeedText])
			#expect(SummaryNotice.readNotices(usedFeedTextOnly: false, usedLowDataMode: false, isArticleScope: false, notFullyReadCount: 2, totalCount: 5, usesReaderViewText: usesReaderViewText) == [.sourcesNotFullyRead(count: 2, total: 5)])
			#expect(SummaryNotice.readNotices(usedFeedTextOnly: false, usedLowDataMode: false, isArticleScope: false, notFullyReadCount: 0, totalCount: 5, usesReaderViewText: usesReaderViewText).isEmpty)
		}
	}

	// MARK: - Wording

	@Test func warningText() {
		let article = SummaryIncompleteDataWarning(shortSourceCount: 1, totalSourceCount: 1, isArticleScope: true)
		let someSources = SummaryIncompleteDataWarning(shortSourceCount: 3, totalSourceCount: 5, isArticleScope: false)
		let allSources = SummaryIncompleteDataWarning(shortSourceCount: 4, totalSourceCount: 4, isArticleScope: false)

		#expect(StorySummaryStrings.incompleteDataWarningTitle == "Limited source text.")
		#expect(StorySummaryStrings.incompleteDataWarningText(for: article) == "Wireloom is working only from the text in the feed, which is short for this article. This summary may be incomplete.")
		#expect(StorySummaryStrings.incompleteDataWarningText(for: someSources) == "Wireloom is working only from the text in the feed, which is short for 3 of 5 sources. This summary may be incomplete.")
		#expect(StorySummaryStrings.incompleteDataWarningText(for: allSources) == "Wireloom is working only from the text in the feed, which is short for all 4 sources. This summary may be incomplete.")
		#expect(StorySummaryStrings.incompleteDataWarningText(for: someSources, isCoverageGap: true) == "Wireloom is working only from the text in the feed, which is short for 3 of 5 sources. This analysis may be incomplete.")
		#expect(StorySummaryStrings.useReaderViewTextButtonTitle == "Use Reader View Text…")
	}

	@Test func hideWarningText() {
		#expect(StorySummaryStrings.hideWarningAccessibilityLabel == "Hide warning")
		#expect(StorySummaryStrings.hideWarningPopoverText == "Hide this warning?")
		#expect(StorySummaryStrings.hideWarningJustThisOneTitle == "Just This One")
		#expect(StorySummaryStrings.hideWarningEverywhereTitle == "For All Articles and Stories")
		#expect(StorySummaryStrings.limitedSourceTextWarningSettingLabel == "Warn About Limited Source Text")
		#expect(StorySummaryStrings.limitedSourceTextWarningSettingFooter == "Shows a warning in AI Summary and Coverage Gap analysis when a feed carries too little text.")
	}

	@Test func disclaimerNamesWhereTheTextGoes() {
		let first = "Wireloom will load each article’s web page on this device and use its full text to write AI Summaries and Coverage Gap analysis, instead of only the text in the feed."
		#if os(macOS)
		let settingsPath = "Settings > Stories"
		#else
		let settingsPath = "Settings > AI Summaries"
		#endif
		let rest = "\n\nSome publishers’ terms of service do not allow their pages to be read or processed by automated tools or AI. Turning this on could violate the terms of service of some of your feeds. You are responsible for checking the terms of the sources you subscribe to.\n\nYou can turn this off at any time in \(settingsPath)."

		#expect(StorySummaryStrings.readerViewTextDisclaimerTitle == "Use Reader View Text for AI Summaries?")
		#expect(StorySummaryStrings.readerViewTextDisclaimerMessage(for: .local) == first + rest)
		#expect(StorySummaryStrings.readerViewTextDisclaimerMessage(for: .claude) == first + " That text is sent to Anthropic with your API key." + rest)
		#expect(StorySummaryStrings.readerViewTextDisclaimerMessage(for: .privateCloudCompute) == first + " That text is sent to Apple’s Private Cloud Compute." + rest)
		#expect(StorySummaryStrings.readerViewTextDisclaimerCancelTitle == "Cancel")
		#expect(StorySummaryStrings.readerViewTextDisclaimerAcceptTitle == "I Understand, Turn On")
	}

	@Test func sourceRowReadsFeedTextInFeedTextOnlyMode() {
		let key = ArticleKey(accountID: "account", articleID: "article")
		var row = SummarySourceRow(id: key, sourceName: "Meridian Post", leanPosition: nil, isCurrentArticle: false, state: .excerptOnly)
		#expect(StorySummaryStrings.text(for: row) == "Excerpt only")

		row.isFromFeedTextOnly = true
		#expect(StorySummaryStrings.text(for: row) == "Feed text")
		#expect(StorySummaryStrings.readingRowAccessibilityValue(row) == "Feed text")
		#expect(StorySummaryStrings.sourceRowAccessibilityLabel(row).contains("feed text"))

		row.state = .notRead
		#expect(StorySummaryStrings.text(for: row) == "Not read")
	}

	@Test func storyAttributionFromFeedTextOnly() {
		let feedTextOnly = StorySummaryStrings.attribution(writer: .claude(modelName: "Claude Opus 5.5"), scope: .story, readCount: 0, excerptCount: 5)
		#expect(feedTextOnly == "Written by Claude Opus 5.5 from the feed text of 5 sources. AI summaries can contain mistakes.")
		let mixed = StorySummaryStrings.attribution(writer: .claude(modelName: "Claude Opus 5.5"), scope: .story, readCount: 3, excerptCount: 2)
		#expect(mixed == "Written by Claude Opus 5.5 from the reader text of 3 sources and the feed excerpts of 2. AI summaries can contain mistakes.")
	}
}
