//
//  CoverageGapPanelModel.swift
//  Wireloom
//
//  The state behind the Coverage Gap panel (Technotes/CoverageGapsDesign.md
//  8.2, 8.3 and 9): the article it is about, and what `CoverageGapModel`
//  says about its story. It follows `.CoverageGapsDidChange`, so the lock,
//  a gap that closes and the AI comparison as it streams in all show at
//  once, and turns the panel's buttons into calls on the model.
//
//  The host (the sheet or popover presenter) sets the handlers for what
//  only it can do: close the panel, open Stories settings, open a source's
//  article or feed, search, open Feed Lean Labels, Your Feeds by Side and
//  the AI Summary.
//

import Foundation
import SwiftUI
import Observation
import Articles
import Account
import StoryKit
import StorySummarizer
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor @Observable final class CoverageGapPanelModel {

	/// The article the panel is about.
	private(set) var article: Article
	/// Nil when the article's story has fewer than two sources; the panel closes then.
	private(set) var detail: CoverageGapDetail?
	private(set) var aiState = CoverageGapAIState.checking
	/// Words and Names: nil until the comparison has been worked out.
	private(set) var language: SideLanguageComparison?
	private(set) var feedMix: CoverageGapFeedMix
	var container: SummaryPanelContainer

	/// Counters the view gives haptic feedback on, as the AI Summary does.
	private(set) var successCount = 0
	private(set) var failureCount = 0

	@ObservationIgnored var closeHandler: (() -> Void)?
	@ObservationIgnored var openSettingsHandler: (() -> Void)?
	/// Opens the AI summary settings where they have a screen of their own. Nil uses `openSettingsHandler`.
	@ObservationIgnored var openSummarySettingsHandler: (() -> Void)?
	@ObservationIgnored var openSourceHandler: ((ArticleKey) -> Void)?
	@ObservationIgnored var openFeedHandler: ((Feed) -> Void)?
	@ObservationIgnored var searchHandler: ((String) -> Void)?
	@ObservationIgnored var labelFeedsHandler: (() -> Void)?
	@ObservationIgnored var addFeedHandler: (() -> Void)?
	@ObservationIgnored var showFeedsBySideHandler: (() -> Void)?
	@ObservationIgnored var openAISummaryHandler: ((Article) -> Void)?
	/// Shows the Use Reader View Text disclaimer over the panel.
	@ObservationIgnored var useReaderViewTextHandler: (() -> Void)?
	/// Mac: told the popover's height whenever its content's height changes.
	@ObservationIgnored var popoverHeightHandler: ((CGFloat) -> Void)?
	/// The tallest the popover may be. On iPad the presenter lowers it in a short window.
	var popoverMaximumHeight: CGFloat = SummaryPanelMetrics.popoverMaximumHeight

	init(article: Article, container: SummaryPanelContainer) {
		self.article = article
		self.container = container
		self.feedMix = CoverageGapModel.shared.feedMix
		NotificationCenter.default.addObserver(self, selector: #selector(handleCoverageGapsDidChange(_:)), name: .CoverageGapsDidChange, object: nil)
		read(announces: false)
	}

	// MARK: - What shows

	/// Changes when the panel moves to another article, so its content cross-fades.
	var articleIdentity: String {
		article.accountID + "\n" + article.articleID
	}

	var isLocked: Bool {
		if case .locked = detail?.status {
			return true
		}
		return false
	}

	/// True when the story has a gap, open or closed.
	var hasGap: Bool {
		detail?.gap != nil
	}

	/// The key of the article being read, so its row in Sources That Covered It opens nothing.
	var articleKey: ArticleKey {
		ArticleKey(accountID: article.accountID, articleID: article.articleID)
	}

	/// Who would write a new comparison: the current choice, as the idle state's provider line
	/// says it ("Uses Claude Opus 5.5 with your API key."). Empty with summaries Disabled.
	var currentProviderLine: String {
		let choice = StorySummarySettings.choice
		let modelName = choice == .claude ? StorySummarySettings.model(for: .story).displayName : nil
		return CoverageGapStrings.aiProviderLine(choice: choice, modelName: modelName)
	}

	/// The text Copy copies: the status, the chart in words, and the AI comparison.
	var copyText: String? {
		guard let detail else {
			return nil
		}
		var lines = [String]()
		if let cardTitle = detail.cardTitle {
			lines.append(cardTitle)
		}
		if let headline = detail.headline {
			lines.append(headline)
		}
		if let sentence = detail.sentence {
			lines.append(sentence)
		}
		if !isLocked {
			lines.append(detail.sourcesChartAccessibility)
		}
		if let gapText = aiState.gapText {
			lines.append(gapText)
		}
		return lines.isEmpty ? nil : lines.joined(separator: "\n\n")
	}

	// MARK: - Host

	/// Shows `newArticle`; the content cross-fades.
	func show(_ newArticle: Article) {
		let isSameArticle = newArticle.articleID == article.articleID && newArticle.accountID == article.accountID
		article = newArticle
		if isSameArticle {
			read(announces: false)
			return
		}
		withAnimation(SummaryMotion.articleChange) {
			language = nil
			read(announces: false)
		}
	}

	// MARK: - Actions

	/// Compare Coverage with AI, and Try Again.
	func compareCoverage() {
		CoverageGapModel.shared.compareCoverage(article: article)
	}

	/// The one-time confirmation's button.
	func confirmAndCompareCoverage() {
		CoverageGapModel.shared.confirmAndCompareCoverage(article: article)
	}

	func stopComparison() {
		CoverageGapModel.shared.stopComparison(article: article)
	}

	/// Update on a comparison written only from feed text, once Use Reader
	/// View Text is on: writes the story's summary again, as Summarize Again does.
	func rewriteComparison() {
		StorySummaryController.shared.press(.summarizeAgain, scope: .story, article: article)
	}

	/// What the "Limited source text." callout's buttons do in the AI section.
	var limitedTextActions: SummaryLimitedTextActions {
		SummaryLimitedTextActions(useReaderViewText: { [weak self] in
			self?.useReaderViewTextHandler?()
		}, hideJustThisOne: { [weak self] in
			self?.hideLimitedTextWarning()
		}, hideEverywhere: {
			StorySummaryController.shared.hideLimitedSourceTextWarningEverywhere()
		})
	}

	/// Just This One: hides the warning for the article's story.
	func hideLimitedTextWarning() {
		StorySummaryController.shared.hideCoverageGapLimitedSourceTextWarning(article: article)
	}

	/// A row of Sources That Covered It: opens that source's article and closes the panel.
	func openSource(_ row: SummarySourceRow) {
		guard !row.isCurrentArticle else {
			return
		}
		let handler = openSourceHandler
		close()
		handler?(row.id)
	}

	// The handlers below close the panel themselves, in the order their platform needs:
	// on iPhone and iPad what they present waits until the panel has gone.

	/// A row of Your Center Sources That Haven't: goes to the feed.
	func openFeed(_ source: CoverageGapSource) {
		guard let feed = CoverageGapModel.shared.feed(forSourceID: source.id) else {
			return
		}
		guard let openFeedHandler else {
			close()
			return
		}
		openFeedHandler(feed)
	}

	/// Search for This Story: searches every article for the first report's headline.
	func searchForStory() {
		guard let searchText = detail?.searchHeadline else {
			return
		}
		guard let searchHandler else {
			close()
			return
		}
		searchHandler(searchText)
	}

	func labelFeeds() {
		perform(labelFeedsHandler)
	}

	/// The locked content's Add Feed….
	func addFeed() {
		perform(addFeedHandler)
	}

	func showFeedsBySide() {
		perform(showFeedsBySideHandler)
	}

	func openAISummary() {
		guard let openAISummaryHandler else {
			close()
			return
		}
		openAISummaryHandler(article)
	}

	func openSettings() {
		perform(openSettingsHandler)
	}

	/// From the AI section: the settings for how summaries are written and the API key.
	func openSummarySettings() {
		perform(openSummarySettingsHandler ?? openSettingsHandler)
	}

	func close() {
		closeHandler?()
	}

	func copy() {
		guard let text = copyText else {
			return
		}
		#if os(macOS)
		let pasteboard = NSPasteboard.general
		pasteboard.clearContents()
		pasteboard.setString(text, forType: .string)
		#else
		UIPasteboard.general.string = text
		#endif
	}

	// MARK: - Notifications

	@objc func handleCoverageGapsDidChange(_ notification: Notification) {
		read(announces: true)
	}
}

private extension CoverageGapPanelModel {

	/// Runs a host's handler, which closes the panel; with none, just closes it.
	func perform(_ handler: (() -> Void)?) {
		guard let handler else {
			close()
			return
		}
		handler()
	}

	/// Reads everything from the model. Only values that changed are set,
	/// since the notification comes with every word of the comparison.
	func read(announces: Bool) {
		let gapModel = CoverageGapModel.shared
		guard let newDetail = gapModel.detail(for: article) else {
			// The story has fewer than two sources now: there is nothing to show.
			close()
			return
		}
		let newAIState = gapModel.aiState(for: article)
		var newLanguage = language
		if let story = gapModel.story(for: article) {
			newLanguage = gapModel.languageComparison(for: story) ?? language
		}
		let newFeedMix = gapModel.feedMix
		let previousAIState = aiState

		let changes = {
			if self.detail != newDetail {
				self.detail = newDetail
			}
			if self.aiState != newAIState {
				self.aiState = newAIState
			}
			if self.language != newLanguage {
				self.language = newLanguage
			}
			if self.feedMix != newFeedMix {
				self.feedMix = newFeedMix
			}
		}
		let isLayoutChange = Self.kind(of: previousAIState) != Self.kind(of: newAIState)
		// The "Limited source text." callout comes and goes as the section's content does.
		let isWarningChange = (previousAIState.incompleteDataWarning == nil) != (newAIState.incompleteDataWarning == nil)
		if announces && (isLayoutChange || isWarningChange) {
			withAnimation(SummaryMotion.stateChange, changes)
			if isLayoutChange {
				noteChange(from: previousAIState, to: newAIState)
			}
		} else {
			changes()
		}
	}

	/// The AI section's layout, for telling a change of layout from new words.
	static func kind(of state: CoverageGapAIState) -> Int {
		switch state {
		case .hidden:
			0
		case .checking:
			1
		case .notStarted:
			2
		case .confirmation:
			3
		case .unavailable:
			4
		case .reading:
			5
		case .writing:
			6
		case .done:
			7
		case .writtenWithoutComparison:
			8
		case .noComparisonWritten:
			9
		case .failed:
			10
		}
	}

	/// Announcements for VoiceOver (design 12) and the counters for haptics.
	func noteChange(from previousState: CoverageGapAIState, to nextState: CoverageGapAIState) {
		switch nextState {
		case .reading:
			Self.announce(CoverageGapStrings.readingSourcesAnnouncement)
		case .writing:
			Self.announce(CoverageGapStrings.writingComparisonAnnouncement)
		case .done:
			guard previousState.isWorking else {
				return
			}
			successCount += 1
			Self.announce(CoverageGapStrings.comparisonReadyAnnouncement)
		case .failed(let failure):
			guard previousState.isWorking else {
				return
			}
			failureCount += 1
			Self.announce(StorySummaryStrings.failureContent(for: failure).title)
		case .noComparisonWritten:
			guard previousState.isWorking else {
				return
			}
			failureCount += 1
			Self.announce(CoverageGapStrings.noComparisonWrittenText)
		case .hidden, .checking, .notStarted, .confirmation, .unavailable, .writtenWithoutComparison:
			break
		}
	}

	static func announce(_ text: String) {
		AccessibilityNotification.Announcement(text).post()
	}
}
