//
//  SummaryPanelModel.swift
//  Wireloom
//
//  The state behind the AI Summary panel (design 4 and 5): the article it
//  is about, which scope is in view, and what `StorySummaryController` says
//  each scope shows. It follows `.StorySummaryDidChange` and
//  `.StoriesDidChange`, and turns the panel's buttons into calls on the
//  controller. It never starts a request any other way, and switching
//  scope starts nothing.
//
//  The host (the sheet or popover presenter) sets the handlers for what
//  only it can do: open Stories settings, open another source's article,
//  open the article's page, and close the panel.
//

import Foundation
import SwiftUI
import Observation
import Articles
import StoryKit
import StorySummarizer
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// How the panel is hosted, which decides its header (design 4.1).
enum SummaryPanelContainer: Hashable, Sendable {
	/// A sheet: navigation title, More and Close.
	case sheet
	/// A popover: a header row with More, and no close button.
	case popover
}

/// Which of its layouts a scope shows.
enum SummaryStateKind: Hashable, Sendable {
	case disabled
	case checking
	case idle
	case reading
	case writing
	case done
	case failed
}

extension SummaryScopeState {

	var kind: SummaryStateKind {
		switch self {
		case .disabled:
			.disabled
		case .checking:
			.checking
		case .idle:
			.idle
		case .reading:
			.reading
		case .writing:
			.writing
		case .done:
			.done
		case .failed:
			.failed
		}
	}

	/// The finished summary this state shows, if it shows one.
	var display: SummaryDisplay? {
		if case .done(let display) = self {
			return display
		}
		return nil
	}
}

@MainActor @Observable final class SummaryPanelModel {

	/// The article the panel is about.
	private(set) var article: Article
	/// The scope in view.
	private(set) var scope: SummaryScope
	private(set) var articleState = SummaryScopeState.checking
	private(set) var storyState = SummaryScopeState.checking
	/// True when the article's story has two or more sources: the scope switch shows.
	private(set) var hasStoryScope = false
	/// The story's coverage, for the idle state's bar and line.
	private(set) var storyCoverage: CoverageSummary?
	var container: SummaryPanelContainer

	/// Counters the view gives haptic feedback on (design 7).
	private(set) var successCount = 0
	private(set) var failureCount = 0
	private(set) var stopCount = 0

	@ObservationIgnored var openSettingsHandler: (() -> Void)?
	@ObservationIgnored var openSourceHandler: ((ArticleKey) -> Void)?
	@ObservationIgnored var openInBrowserHandler: ((Article) -> Void)?
	@ObservationIgnored var closeHandler: (() -> Void)?
	/// Shows the Use Reader View Text disclaimer over the panel.
	@ObservationIgnored var useReaderViewTextHandler: (() -> Void)?
	/// Mac: told the popover's height whenever its content's height changes.
	@ObservationIgnored var popoverHeightHandler: ((CGFloat) -> Void)?
	/// The tallest the popover may be. On iPad the presenter lowers it in a short window.
	var popoverMaximumHeight: CGFloat = SummaryPanelMetrics.popoverMaximumHeight

	init(article: Article, scope: SummaryScope, container: SummaryPanelContainer) {
		self.article = article
		self.scope = scope
		self.container = container
		NotificationCenter.default.addObserver(self, selector: #selector(handleSummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSummaryDidChange(_:)), name: .StoriesDidChange, object: nil)
		readStates(isAnimated: false, announces: false)
	}

	// MARK: - What shows

	/// The state of the scope in view.
	var currentState: SummaryScopeState {
		state(for: scope)
	}

	func state(for summaryScope: SummaryScope) -> SummaryScopeState {
		switch summaryScope {
		case .article:
			articleState
		case .story:
			storyState
		}
	}

	/// Changes when the panel moves to another article, so its content cross-fades.
	var articleIdentity: String {
		article.accountID + "\n" + article.articleID
	}

	/// The finished summary in view, if any.
	var currentDisplay: SummaryDisplay? {
		currentState.display
	}

	/// Summarize Again is offered only when a summary or an error is shown.
	var canSummarizeAgain: Bool {
		let kind = currentState.kind
		return kind == .done || kind == .failed
	}

	/// The text Copy Summary copies. Nil when no summary is shown.
	var copyText: String? {
		currentDisplay.map { StorySummaryStrings.plainText(for: $0) }
	}

	/// The text Share Summary… shares: the summary, its attribution line and
	/// the article's link.
	var shareText: String? {
		guard let text = copyText else {
			return nil
		}
		guard let link = article.preferredLink, !link.isEmpty else {
			return text
		}
		return text + "\n\n" + link
	}

	// MARK: - Host

	/// Shows `newArticle`, on `newScope` when one is given. The scope in
	/// view is kept otherwise, unless the new article has no story summary.
	func show(_ newArticle: Article, scope newScope: SummaryScope?) {
		let isSameArticle = newArticle.articleID == article.articleID && newArticle.accountID == article.accountID
		if isSameArticle {
			article = newArticle
			if let newScope {
				scope = newScope
			}
			readStates(isAnimated: true, announces: false)
			return
		}
		withAnimation(SummaryMotion.articleChange) {
			article = newArticle
			if let newScope {
				scope = newScope
			}
			readStates(isAnimated: false, announces: false)
		}
	}

	// MARK: - Actions

	/// The scope switch. Switching never starts anything.
	func select(_ newScope: SummaryScope) {
		guard newScope != scope, newScope == .article || hasStoryScope else {
			return
		}
		scope = newScope
	}

	/// The idle state's button, Summarize Article or Summarize Story: a
	/// command that names its scope.
	func summarize() {
		StorySummaryController.shared.press(.namedCommand, scope: scope, article: article)
	}

	/// Summarize Again, Update and Try Again.
	func summarizeAgain() {
		StorySummaryController.shared.press(.summarizeAgain, scope: scope, article: article)
	}

	/// The one-time confirmation's primary button.
	func confirmAndSummarize() {
		StorySummaryController.shared.confirmFullTextAndSummarize(scope: scope, article: article)
	}

	func stop() {
		StorySummaryController.shared.stop(scope: scope, article: article)
		stopCount += 1
	}

	/// A button of the error layout.
	func perform(_ action: SummaryFailureAction) {
		switch action {
		case .openSettings:
			openSettings()
		case .tryAgain:
			summarizeAgain()
		case .openInBrowser:
			openInBrowserHandler?(article)
		case .summarizeArticle:
			scope = .article
			StorySummaryController.shared.press(.namedCommand, scope: .article, article: article)
		case .seeOptions:
			// Private Cloud Compute is not built, so the system offers nothing to show.
			break
		case .summarizeOnThisDevice:
			StorySummaryController.shared.summarizeOnThisDevice(scope: scope, article: article)
		}
	}

	/// A row of the Sources card: opens that source's article and closes the panel.
	func openSource(_ row: SummarySourceRow) {
		guard !row.isCurrentArticle else {
			return
		}
		let handler = openSourceHandler
		close()
		handler?(row.id)
	}

	func openSettings() {
		openSettingsHandler?()
	}

	/// What the "Limited source text." callout's buttons do for the scope in view.
	var limitedTextActions: SummaryLimitedTextActions {
		SummaryLimitedTextActions(useReaderViewText: { [weak self] in
			self?.useReaderViewTextHandler?()
		}, hideJustThisOne: { [weak self] in
			self?.hideLimitedTextWarning()
		}, hideEverywhere: {
			StorySummaryController.shared.hideLimitedSourceTextWarningEverywhere()
		})
	}

	/// Just This One: hides the warning for the article or story in view.
	func hideLimitedTextWarning() {
		StorySummaryController.shared.hideLimitedSourceTextWarning(scope: scope, article: article)
	}

	func close() {
		closeHandler?()
	}

	func copySummary() {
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

	@objc func handleSummaryDidChange(_ notification: Notification) {
		readStates(isAnimated: true, announces: true)
	}
}

private extension SummaryPanelModel {

	/// Reads both scopes from the controller. Only values that changed are
	/// set, since the notification this follows comes with every word written.
	func readStates(isAnimated: Bool, announces: Bool) {
		let controller = StorySummaryController.shared
		guard controller.isEnabled else {
			// Summaries were turned off: the panel has no Disabled layout.
			close()
			return
		}

		let story = controller.summarizableStory(for: article)
		let newHasStoryScope = story != nil
		let newCoverage = story.map { StoryCoverageProvider.shared.summary(for: $0) }
		let newScope: SummaryScope = newHasStoryScope ? scope : .article
		let newArticleState = controller.state(for: .article, article: article)
		let newStoryState: SummaryScopeState = newHasStoryScope ? controller.state(for: .story, article: article) : .checking

		let previousState = currentState
		let nextState = newScope == .story ? newStoryState : newArticleState
		let isSameScope = newScope == scope

		let changes = {
			if self.hasStoryScope != newHasStoryScope {
				self.hasStoryScope = newHasStoryScope
			}
			if self.storyCoverage != newCoverage {
				self.storyCoverage = newCoverage
			}
			if self.scope != newScope {
				self.scope = newScope
			}
			if self.articleState != newArticleState {
				self.articleState = newArticleState
			}
			if self.storyState != newStoryState {
				self.storyState = newStoryState
			}
		}

		if isAnimated && Self.animatesChange(from: previousState, to: nextState) {
			withAnimation(SummaryMotion.stateChange, changes)
		} else {
			changes()
		}

		if announces && isSameScope {
			noteChange(from: previousState, to: nextState)
		}
	}

	/// A change of layout fades, and so does the limited-text callout when
	/// it is hidden or shown; a stored summary appears at once (design 5.8).
	static func animatesChange(from previousState: SummaryScopeState, to nextState: SummaryScopeState) -> Bool {
		guard previousState.kind != nextState.kind else {
			// The "Limited source text." callout comes and goes as the content does.
			return (previousState.incompleteDataWarning == nil) != (nextState.incompleteDataWarning == nil)
		}
		if let display = nextState.display {
			return display.isNew
		}
		return true
	}

	/// Announcements for VoiceOver (design 8) and the counters for haptics (design 7).
	func noteChange(from previousState: SummaryScopeState, to nextState: SummaryScopeState) {
		guard previousState.kind != nextState.kind else {
			return
		}
		switch nextState {
		case .reading:
			Self.announce(StorySummaryStrings.readingSourcesAnnouncement)
		case .writing:
			Self.announce(StorySummaryStrings.writingSummaryAnnouncement)
		case .done(let display):
			guard display.isNew, previousState.isWorking else {
				return
			}
			successCount += 1
			Self.announce(StorySummaryStrings.summaryReadyAnnouncement)
		case .failed(let failure):
			guard previousState.isWorking else {
				return
			}
			failureCount += 1
			Self.announce(StorySummaryStrings.failureContent(for: failure).title)
		case .disabled, .checking, .idle:
			break
		}
	}

	static func announce(_ text: String) {
		AccessibilityNotification.Announcement(text).post()
	}
}
