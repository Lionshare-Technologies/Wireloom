//
//  SummaryPopoverController.swift
//  Wireloom
//
//  Shows the AI Summary panel on Mac (design 4): a popover from the
//  Summarize toolbar item, 400 points wide and as tall as its content
//  between 220 and 640 points. Clicking elsewhere in the window closes it,
//  and so does Escape. The popover is the system's own; nothing here draws
//  a background.
//

import AppKit
import SwiftUI
import Articles
import StoryKit
import StorySummarizer

@MainActor final class SummaryPopoverController: NSObject, NSPopoverDelegate {

	weak var mainWindowController: MainWindowController?

	private var popover: NSPopover?
	private var model: SummaryPanelModel?

	/// True while the popover is on screen.
	var isShowing: Bool {
		popover?.isShown ?? false
	}

	/// Shows the panel for `article` on `scope`, from `positioningRect` of
	/// `anchorView`. When it is already showing, it moves to that article and scope.
	func show(article: Article, scope: SummaryScope, relativeTo positioningRect: NSRect, of anchorView: NSView) {
		if isShowing, let model {
			model.show(article, scope: scope)
			return
		}

		let panelModel = makeModel(article: article, scope: scope)
		let hostingController = NSHostingController(rootView: SummaryPanelView(model: panelModel))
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
		model.show(article, scope: nil)
	}

	func close() {
		popover?.performClose(nil)
	}

	// MARK: - NSPopoverDelegate

	func popoverDidClose(_ notification: Notification) {
		popover = nil
		model = nil
	}
}

private extension SummaryPopoverController {

	func makeModel(article: Article, scope: SummaryScope) -> SummaryPanelModel {
		let panelModel = SummaryPanelModel(article: article, scope: scope, container: .popover)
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
		panelModel.openSourceHandler = { [weak self] articleKey in
			guard let sourceArticle = ArticleCoverageSection.article(for: articleKey) else {
				return
			}
			self?.mainWindowController?.showCoverageSource(sourceArticle)
		}
		panelModel.openInBrowserHandler = { article in
			guard let link = article.preferredLink else {
				return
			}
			Browser.open(link, inBackground: false)
		}
		return panelModel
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
