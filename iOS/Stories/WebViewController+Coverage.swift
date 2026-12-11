//
//  WebViewController+Coverage.swift
//  Wireloom
//
//  Opens the article behind a link in the article view's Coverage section,
//  the AI Summary panel on Story when the link is the section’s summary link,
//  or the Coverage Gap panel for Show Coverage Gap and the gap card’s Show Details.
//

import UIKit
import Articles
import StorySummarizer

extension WebViewController {

	/// Shows the article a Coverage section link points to. In Stories and
	/// Coverage Gaps it replaces the article in the article view and the
	/// timeline stays as it is. Returns false when `url` is not such a link,
	/// and true when it is, even if its article is gone and nothing could be shown.
	func showArticleForCoverageLink(_ url: URL) -> Bool {
		guard ArticleCoverageSection.isCoverageLink(url) else {
			return false
		}
		if ArticleCoverageSection.isSummarizeLink(url) {
			// After this link’s navigation has been cancelled. The link names the action, so it starts.
			DispatchQueue.main.async { [weak self] in
				self?.coordinator?.summarizeCurrentArticle(.story)
			}
			return true
		}
		if ArticleCoverageSection.isGapLink(url) {
			// Show Coverage Gap or Show Details: the Coverage Gap panel, anchored to the link (Coverage Gaps design 8.4).
			gapLinkRect { [weak self] rect, anchorView in
				self?.coordinator?.showCoverageGapForCurrentArticle(from: rect, in: anchorView)
			}
			return true
		}
		guard let linkedArticle = ArticleCoverageSection.article(forLink: url), let coordinator else {
			return true
		}
		// After this link’s navigation has been cancelled: in Stories and Coverage Gaps
		// the article replaces the one in this web view.
		DispatchQueue.main.async {
			coordinator.showCoverageSource(linkedArticle)
		}
		return true
	}
}
