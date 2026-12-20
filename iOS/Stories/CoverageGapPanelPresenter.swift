//
//  CoverageGapPanelPresenter.swift
//  Wireloom
//
//  Shows the Coverage Gap panel over the article
//  (Technotes/CoverageGapsDesign.md 8.2 and 8.4), as the AI Summary panel
//  is shown: a sheet with medium and large detents on iPhone and in compact
//  width, and a 440 point popover on iPad, anchored to the link that was
//  tapped in the page, or else to the Summarize button. The containers are
//  the system's own. The sheet draws no background; the popover's is opaque
//  (`PanelPopover`), so the article does not show through.
//

import UIKit
import SwiftUI
import Articles
import Account
import StoryKit

@MainActor final class CoverageGapPanelPresenter: NSObject {

	weak var coordinator: SceneCoordinator?

	private var model: CoverageGapPanelModel?
	private weak var panelViewController: UIViewController?

	/// True while the panel is on screen.
	var isShowing: Bool {
		panelViewController?.presentingViewController != nil
	}

	/// Shows the panel for `article`. In regular width it is a popover from
	/// `sourceRect` in `sourceView` or, without one, from `sourceItem`;
	/// otherwise a sheet. When it is already showing, it moves to the article.
	func show(article: Article, sourceRect: CGRect?, in sourceView: UIView?, sourceItem: (any UIPopoverPresentationControllerSourceItem)?, in viewController: UIViewController) {
		if isShowing, let model {
			model.show(article)
			return
		}
		guard viewController.presentedViewController == nil, CoverageGapModel.shared.detail(for: article) != nil else {
			return
		}

		let hasAnchor = (sourceRect != nil && sourceView != nil) || sourceItem != nil
		let usesPopover = hasAnchor && viewController.traitCollection.horizontalSizeClass == .regular
		let panelModel = makeModel(article: article, container: usesPopover ? .popover : .sheet)
		let hostingController = UIHostingController(rootView: CoverageGapPanelView(model: panelModel))

		if usesPopover {
			hostingController.modalPresentationStyle = .popover
			hostingController.sizingOptions = [.preferredContentSize]
			panelModel.popoverMaximumHeight = PanelPopover.maximumHeight(forWindowHeight: viewController.view.window?.bounds.height)
			if let popover = hostingController.popoverPresentationController {
				if let sourceRect, let sourceView {
					popover.sourceView = sourceView
					popover.sourceRect = sourceRect
				} else {
					popover.sourceItem = sourceItem
				}
				popover.delegate = self
				// In compact width the popover becomes the sheet.
				Self.configure(popover.adaptiveSheetPresentationController, traitCollection: viewController.traitCollection)
			}
		} else {
			hostingController.modalPresentationStyle = .pageSheet
			if let sheet = hostingController.sheetPresentationController {
				Self.configure(sheet, traitCollection: viewController.traitCollection)
			}
			hostingController.presentationController?.delegate = self
		}
		// Opaque in a popover: the system's glass popover lets the article show through the text.
		PanelPopover.applyBackground(to: hostingController, isPopover: usesPopover)

		model = panelModel
		panelViewController = hostingController
		viewController.present(hostingController, animated: true)
	}

	/// The article view moved to another article: the panel follows it, and
	/// closes when there is no article.
	func articleDidChange(_ article: Article?) {
		guard isShowing, let model else {
			return
		}
		guard let article else {
			dismiss()
			return
		}
		model.show(article)
	}

	/// The article view was laid out, as after a rotation or a window resize: the popover's
	/// height limit follows the window of height `windowHeight`.
	func updatePopoverHeight(forWindowHeight windowHeight: CGFloat?) {
		guard let model else {
			return
		}
		let maximumHeight = PanelPopover.maximumHeight(forWindowHeight: windowHeight)
		guard model.popoverMaximumHeight != maximumHeight else {
			return
		}
		model.popoverMaximumHeight = maximumHeight
	}

	func dismiss(completion: (() -> Void)? = nil) {
		guard let panelViewController, panelViewController.presentingViewController != nil else {
			model = nil
			completion?()
			return
		}
		model = nil
		self.panelViewController = nil
		panelViewController.dismiss(animated: true, completion: completion)
	}
}

// MARK: - UIPopoverPresentationControllerDelegate

extension CoverageGapPanelPresenter: UIPopoverPresentationControllerDelegate {

	func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
		model = nil
		panelViewController = nil
	}

	/// A popover that adapts to a sheet takes the sheet's header, and gets the popover's back.
	func presentationController(_ presentationController: UIPresentationController, willPresentWithAdaptiveStyle style: UIModalPresentationStyle, transitionCoordinator: UIViewControllerTransitionCoordinator?) {
		guard presentationController.presentedViewController.modalPresentationStyle == .popover else {
			return
		}
		let isPopover = style == .none
		model?.container = isPopover ? .popover : .sheet
		PanelPopover.applyBackground(to: presentationController.presentedViewController, isPopover: isPopover)
	}
}

private extension CoverageGapPanelPresenter {

	/// Medium and large detents, opening at medium, or at large at an accessibility text size (design 12).
	static func configure(_ sheet: UISheetPresentationController, traitCollection: UITraitCollection) {
		sheet.detents = [.medium(), .large()]
		sheet.prefersGrabberVisible = true
		sheet.largestUndimmedDetentIdentifier = .medium
		sheet.prefersScrollingExpandsWhenScrolledToEdge = true
		let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		sheet.selectedDetentIdentifier = isAccessibilitySize ? .large : .medium
	}

	func makeModel(article: Article, container: SummaryPanelContainer) -> CoverageGapPanelModel {
		let panelModel = CoverageGapPanelModel(article: article, container: container)
		panelModel.closeHandler = { [weak self] in
			self?.dismiss()
		}
		panelModel.openSettingsHandler = { [weak self] in
			self?.afterDismissing { coordinator in
				coordinator.showStoriesSettings(.coverageGaps)
			}
		}
		// The AI section's links are about the summary choice and the API key.
		panelModel.openSummarySettingsHandler = { [weak self] in
			self?.afterDismissing { coordinator in
				coordinator.showStoriesSettings(.aiSummaries)
			}
		}
		panelModel.useReaderViewTextHandler = { [weak self] in
			self?.showReaderViewTextDisclaimer()
		}
		panelModel.openSourceHandler = { [weak self] articleKey in
			guard let sourceArticle = ArticleCoverageSection.article(for: articleKey) else {
				return
			}
			self?.coordinator?.showCoverageSource(sourceArticle)
		}
		panelModel.openFeedHandler = { [weak self] feed in
			self?.afterDismissing { coordinator in
				coordinator.discloseFeed(feed, animations: [.scroll, .navigation])
			}
		}
		panelModel.searchHandler = { [weak self] searchText in
			self?.afterDismissing { coordinator in
				coordinator.searchAllArticles(for: searchText)
			}
		}
		panelModel.labelFeedsHandler = { [weak self] in
			self?.afterDismissing { coordinator in
				coordinator.showFeedLeanLabels()
			}
		}
		panelModel.addFeedHandler = { [weak self] in
			self?.afterDismissing { coordinator in
				coordinator.showAddFeed()
			}
		}
		panelModel.showFeedsBySideHandler = { [weak self] in
			self?.afterDismissing { coordinator in
				coordinator.showFeedsBySide()
			}
		}
		panelModel.openAISummaryHandler = { [weak self] _ in
			self?.afterDismissing { coordinator in
				coordinator.summarizeCurrentArticle(.story)
			}
		}
		return panelModel
	}

	/// Use Reader View Text…: the disclaimer, over the panel. The panel stays
	/// open; when the setting is turned on its content changes in place.
	func showReaderViewTextDisclaimer() {
		guard let panelViewController, panelViewController.presentedViewController == nil else {
			return
		}
		ReaderViewTextDisclaimerAlert.present(from: panelViewController)
	}

	/// The panel's own close has begun; `action` runs once it is gone, so
	/// what it presents has the screen.
	func afterDismissing(_ action: @escaping (SceneCoordinator) -> Void) {
		guard let coordinator else {
			return
		}
		dismiss {
			action(coordinator)
		}
	}
}
