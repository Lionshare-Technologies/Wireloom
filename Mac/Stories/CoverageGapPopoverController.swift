//
//  CoverageGapPopoverController.swift
//  Wireloom
//
//  Shows the Coverage Gap panel on Mac (Technotes/CoverageGapsDesign.md
//  8.2 and 8.4) as the AI Summary popover is shown: 400 points wide and as
//  tall as its content, anchored to the link that was clicked in the page,
//  or else to the Summarize toolbar item. Clicking elsewhere in the window
//  closes it, and so does Escape.
//

import AppKit
import SwiftUI
import Articles
import Account
import StoryKit

@MainActor final class CoverageGapPopoverController: NSObject, NSPopoverDelegate {

	weak var mainWindowController: MainWindowController?

	private var popover: NSPopover?
	private var model: CoverageGapPanelModel?
	/// Where the popover was last shown from, so it can be shown again
	/// after the Use Reader View Text disclaimer.
	private weak var anchorView: NSView?
	private var anchorRect = NSRect.zero

	/// True while the popover is on screen.
	var isShowing: Bool {
		popover?.isShown ?? false
	}

	/// Shows the panel for `article`, from `positioningRect` of `anchorView`.
	/// When it is already showing, it moves to that article.
	func show(article: Article, relativeTo positioningRect: NSRect, of anchorView: NSView) {
		if isShowing, let model {
			model.show(article)
			return
		}
		guard CoverageGapModel.shared.detail(for: article) != nil else {
			return
		}

		let panelModel = makeModel(article: article)
		let hostingController = NSHostingController(rootView: CoverageGapPanelView(model: panelModel))
		hostingController.sizingOptions = [.preferredContentSize]

		let newPopover = NSPopover()
		newPopover.behavior = .semitransient
		// Height changes animate, unless Reduce Motion is on.
		newPopover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
		newPopover.contentViewController = hostingController
		newPopover.contentSize = NSSize(width: SummaryPanelMetrics.popoverWidth, height: SummaryPanelMetrics.popoverMinimumHeight)
		newPopover.delegate = self

		model = panelModel
		popover = newPopover
		self.anchorView = anchorView
		anchorRect = positioningRect
		// Below the anchor: its bottom edge, whichever way its coordinates run.
		let edge: NSRectEdge = anchorView.isFlipped ? .maxY : .minY
		newPopover.show(relativeTo: positioningRect, of: anchorView, preferredEdge: edge)
	}

	/// The article pane moved to another article: the panel follows it, and
	/// closes when there is no one article.
	func articleDidChange(_ article: Article?) {
		guard isShowing, let model else {
			return
		}
		guard let article else {
			close()
			return
		}
		model.show(article)
	}

	func close() {
		popover?.performClose(nil)
	}

	// MARK: - NSPopoverDelegate

	func popoverDidClose(_ notification: Notification) {
		// A popover closed for the disclaimer may report after its successor is showing.
		guard let closedPopover = notification.object as? NSPopover, closedPopover === popover else {
			return
		}
		popover = nil
		model = nil
	}
}

private extension CoverageGapPopoverController {

	func makeModel(article: Article) -> CoverageGapPanelModel {
		let panelModel = CoverageGapPanelModel(article: article, container: .popover)
		panelModel.closeHandler = { [weak self] in
			self?.close()
		}
		panelModel.popoverHeightHandler = { [weak self] height in
			self?.setContentHeight(height)
		}
		panelModel.openSettingsHandler = { [weak self] in
			self?.close()
			appDelegate.showStoriesPreferences()
		}
		panelModel.useReaderViewTextHandler = { [weak self] in
			self?.showReaderViewTextDisclaimer()
		}
		panelModel.openSourceHandler = { [weak self] articleKey in
			guard let sourceArticle = ArticleCoverageSection.article(for: articleKey) else {
				return
			}
			self?.mainWindowController?.showCoverageSource(sourceArticle)
		}
		panelModel.openFeedHandler = { [weak self] feed in
			self?.close()
			self?.mainWindowController?.selectFeedInSidebar(feed)
		}
		panelModel.searchHandler = { [weak self] searchText in
			self?.close()
			self?.mainWindowController?.searchAllArticles(for: searchText)
		}
		panelModel.labelFeedsHandler = { [weak self] in
			self?.close()
			self?.mainWindowController?.showFeedLeanLabels()
		}
		panelModel.addFeedHandler = { [weak self] in
			self?.close()
			appDelegate.addFeed(nil)
		}
		panelModel.showFeedsBySideHandler = { [weak self] in
			self?.close()
			self?.mainWindowController?.showFeedsBySide()
		}
		panelModel.openAISummaryHandler = { [weak self] _ in
			self?.close()
			self?.mainWindowController?.summarize(.story)
		}
		return panelModel
	}

	/// Use Reader View Text…: the disclaimer, as a sheet on the window that
	/// owns the panel. A sheet takes the window, and a popover over it would
	/// close or be left floating above it, so the popover closes first and
	/// opens again when the sheet has ended: after I Understand, Turn On it
	/// shows the panel without the warning, and with Update on a summary
	/// written from feed text; after Cancel, as it was.
	func showReaderViewTextDisclaimer() {
		guard let model, let window = mainWindowController?.window else {
			return
		}
		let article = model.article
		close()
		ReaderViewTextDisclaimerAlert.beginSheet(for: window) { [weak self] _ in
			// Once the sheet has gone.
			Task { @MainActor in
				self?.showAgain(article: article)
			}
		}
	}

	func showAgain(article: Article) {
		guard !isShowing, let anchorView, anchorView.window != nil else {
			return
		}
		show(article: article, relativeTo: anchorRect, of: anchorView)
	}

	/// The popover grows and shrinks with its content.
	func setContentHeight(_ height: CGFloat) {
		guard let popover else {
			return
		}
		let contentSize = NSSize(width: SummaryPanelMetrics.popoverWidth, height: height)
		if popover.contentSize != contentSize {
			popover.contentSize = contentSize
		}
	}
}
