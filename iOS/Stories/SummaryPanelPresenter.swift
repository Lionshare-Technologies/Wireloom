//
//  SummaryPanelPresenter.swift
//  Wireloom
//
//  Shows the AI Summary panel over the article (design 4): a sheet with
//  medium and large detents on iPhone and in compact width, and a 400 point
//  popover from the Summarize button in regular width on iPad. The
//  containers are the system's own; nothing here draws a background.
//

import UIKit
import SwiftUI
import Articles
import StoryKit
import StorySummarizer

@MainActor final class SummaryPanelPresenter: NSObject {

	weak var coordinator: SceneCoordinator?

	private var model: SummaryPanelModel?
	private weak var panelViewController: UIViewController?

	/// True while the panel is on screen.
	var isShowing: Bool {
		panelViewController?.presentingViewController != nil
	}

	/// Shows the panel for `article` on `scope`. When it is already showing,
	/// it moves to that article and scope.
	func show(article: Article, scope: SummaryScope, from sourceItem: (any UIPopoverPresentationControllerSourceItem)?, in viewController: UIViewController) {
		if isShowing, let model {
			model.show(article, scope: scope)
			return
		}
		guard viewController.presentedViewController == nil else {
			return
		}

		let usesPopover = sourceItem != nil && viewController.traitCollection.horizontalSizeClass == .regular
		let panelModel = makeModel(article: article, scope: scope, container: usesPopover ? .popover : .sheet)
		let hostingController = UIHostingController(rootView: SummaryPanelView(model: panelModel))
		if #available(iOS 26, *) {
			// The system's glass sheet and popover show through.
			hostingController.view.backgroundColor = UIColor.clear
		}

		if usesPopover {
			hostingController.modalPresentationStyle = .popover
			hostingController.sizingOptions = [.preferredContentSize]
			if let popover = hostingController.popoverPresentationController {
				popover.sourceItem = sourceItem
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
		model.show(article, scope: nil)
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

extension SummaryPanelPresenter: UIPopoverPresentationControllerDelegate {

	func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
		model = nil
		panelViewController = nil
	}

	/// A popover that adapts to a sheet (compact width, Slide Over) takes the
	/// sheet's header, and gets the popover's back when it is a popover again.
	func presentationController(_ presentationController: UIPresentationController, willPresentWithAdaptiveStyle style: UIModalPresentationStyle, transitionCoordinator: UIViewControllerTransitionCoordinator?) {
		guard presentationController.presentedViewController.modalPresentationStyle == .popover else {
			return
		}
		model?.container = style == .none ? .popover : .sheet
	}
}

private extension SummaryPanelPresenter {

	/// Medium and large detents, opening at medium, or at large when Dynamic
	/// Type is an accessibility size. The article stays readable and
	/// scrollable behind the medium sheet.
	static func configure(_ sheet: UISheetPresentationController, traitCollection: UITraitCollection) {
		sheet.detents = [.medium(), .large()]
		sheet.prefersGrabberVisible = true
		sheet.largestUndimmedDetentIdentifier = .medium
		sheet.prefersScrollingExpandsWhenScrolledToEdge = true
		let isAccessibilitySize = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		sheet.selectedDetentIdentifier = isAccessibilitySize ? .large : .medium
	}

	func makeModel(article: Article, scope: SummaryScope, container: SummaryPanelContainer) -> SummaryPanelModel {
		let panelModel = SummaryPanelModel(article: article, scope: scope, container: container)
		panelModel.closeHandler = { [weak self] in
			self?.dismiss()
		}
		panelModel.openSettingsHandler = { [weak self] in
			self?.dismiss {
				self?.coordinator?.showStoriesSettings()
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
		panelModel.openInBrowserHandler = { [weak self] article in
			self?.coordinator?.showBrowserForArticle(article)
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
}
