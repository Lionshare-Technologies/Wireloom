//
//  DetailWebViewController+Coverage.swift
//  Wireloom
//
//  Opens the article behind a link in the article view's Coverage section,
//  the AI Summary panel on Story when the link is the section’s summary link,
//  or the Coverage Gap panel for the section’s Show Details; and Settings on
//  Topics for a topic in the Topics block.
//

import AppKit
import Articles
import StorySummarizer

extension DetailWebViewController {

	/// Shows the article a Coverage section link points to, in the main
	/// window. In Stories and Coverage Gaps it replaces the article in the
	/// article pane and the list stays as it is. Returns false when `url` is not such a link, and true when it
	/// is, even if its article is gone and nothing could be shown.
	func showArticleForCoverageLink(_ url: URL) -> Bool {
		guard ArticleCoverageSection.isCoverageLink(url) else {
			return false
		}
		if ArticleCoverageSection.isSummarizeLink(url) {
			// After this link’s navigation has been cancelled. The link names the action, so it starts.
			DispatchQueue.main.async { [weak self] in
				let mainWindowController = self?.view.window?.windowController as? MainWindowController
				mainWindowController?.summarize(.story)
			}
			return true
		}
		if ArticleCoverageSection.isGapLink(url) {
			// Show Details: the Coverage Gap popover, anchored to the button (Coverage Gaps design 8.4).
			gapLinkRect { [weak self] rect, anchorView in
				let mainWindowController = self?.view.window?.windowController as? MainWindowController
				mainWindowController?.showCoverageGapPopover(relativeTo: rect, of: anchorView)
			}
			return true
		}
		if ArticleTopicsSection.isTopicLink(url) {
			// A topic under the article: Settings opens on Topics with it selected,
			// after this link’s navigation has been cancelled.
			let topicID = ArticleTopicsSection.topicID(forLink: url)
			DispatchQueue.main.async {
				TopicsPreferences.show(topicID: topicID)
			}
			return true
		}
		guard let linkedArticle = ArticleCoverageSection.article(forLink: url),
			  let mainWindowController = view.window?.windowController as? MainWindowController else {
			return true
		}
		mainWindowController.showCoverageSource(linkedArticle)
		return true
	}
}
