//
//  ArticleViewController+CoverageGap.swift
//  Wireloom
//
//  Opens the Coverage Gap panel for the article in view
//  (Technotes/CoverageGapsDesign.md 7.2 and 8.4): from the Coverage
//  section's Show Coverage Gap link and the gap card's Show Details,
//  anchored to the link in the page; and from a timeline row's menu.
//

import UIKit
import Articles

extension ArticleViewController {

	/// Shows the Coverage Gap panel. On iPad it is a popover from
	/// `sourceRect` in `sourceView` when the page gave the link's rectangle,
	/// else from the Summarize button; on iPhone a sheet.
	func showCoverageGap(from sourceRect: CGRect?, in sourceView: UIView?) {
		guard let article, CoverageGapModel.shared.detail(for: article) != nil else {
			return
		}
		guard isViewLoaded, view.window != nil else {
			// The article view is not on screen yet. `viewDidAppear` picks this up.
			isCoverageGapPending = true
			return
		}
		if let transitionCoordinator {
			// The article view is on its way in: present once it has arrived.
			transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
				self?.showCoverageGap(from: sourceRect, in: sourceView)
			}
			return
		}
		coverageGapPanelPresenter.coordinator = coordinator
		coverageGapPanelPresenter.show(article: article, sourceRect: sourceRect, in: sourceView, barButtonItem: shownSummarizeBarButtonItem, in: self)
	}
}
