//
//  CoordinatedNavigationController.swift
//  Wireloom
//
//  The keyboard commands and menu actions that RootSplitViewController
//  answered, for both navigation controllers a coordinator owns: its tab’s
//  stack (TabNavigationController) and the article cover
//  (ArticleNavigationController), so the selectors in KeyboardManager and
//  the shortcut plists reach the coordinator whichever is on screen
//  (Technotes/iOSNavigation.md).
//

import UIKit
import StorySummarizer

class CoordinatedNavigationController: UINavigationController {

	/// Set before the view loads.
	weak var coordinator: SceneCoordinator?

	/// Where the Mark All as Read confirmation points on iPad. Nil: at this controller’s view.
	var markAllAsReadConfirmationAnchor: UIBarButtonItem? {
		nil
	}

	// MARK: Keyboard Shortcuts

	@objc func scrollOrGoToNextUnread(_ sender: Any?) {
		coordinator?.scrollOrGoToNextUnread()
	}

	@objc func scrollUp(_ sender: Any?) {
		coordinator?.scrollUp()
	}

	@objc func goToPreviousUnread(_ sender: Any?) {
		coordinator?.selectPrevUnread()
	}

	@objc func nextUnread(_ sender: Any?) {
		coordinator?.selectNextUnread()
	}

	@objc func markRead(_ sender: Any?) {
		coordinator?.markAsReadForCurrentArticle()
	}

	@objc func markUnreadAndGoToNextUnread(_ sender: Any?) {
		coordinator?.markAsUnreadForCurrentArticle()
		coordinator?.selectNextUnread()
	}

	@objc func markAllAsReadAndGoToNextUnread(_ sender: Any?) {
		// Wireloom: does nothing in Stories and Coverage Gaps.
		guard let coordinator, coordinator.canMarkAllAsReadInTimeline else {
			return
		}
		if !coordinator.isTimelineUnreadAvailable {
			coordinator.selectNextUnread()
			return
		}
		let articlesToMark = coordinator.articles
		let title = NSLocalizedString("Mark All as Read", comment: "Command")

		let completion: () -> Void = { [weak coordinator] in
			guard let coordinator else {
				return
			}
			coordinator.markAsReadAndShowSidebar(articlesToMark) {
				coordinator.selectNextUnread()
			}
		}

		// Anchor to the Mark All as Read button (keyboard shortcut has no source view).
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5370>
		// Wireloom: over the article cover the list’s button is not on screen, so the cover’s view.
		if let markAllAsReadButton = markAllAsReadConfirmationAnchor {
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: markAllAsReadButton, completion: completion)
		} else {
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: view as UIView, completion: completion)
		}
	}

	@objc func markAboveAsRead(_ sender: Any?) {
		coordinator?.markAboveAsRead()
	}

	@objc func markBelowAsRead(_ sender: Any?) {
		coordinator?.markBelowAsRead()
	}

	@objc func markUnread(_ sender: Any?) {
		coordinator?.markAsUnreadForCurrentArticle()
	}

	@objc func goToPreviousSubscription(_ sender: Any?) {
		coordinator?.selectPrevFeed()
	}

	@objc func goToNextSubscription(_ sender: Any?) {
		coordinator?.selectNextFeed()
	}

	@objc func openInBrowser(_ sender: Any?) {
		coordinator?.showBrowserForCurrentArticle()
	}

	@objc func openInAppBrowser(_ sender: Any?) {
		coordinator?.showInAppBrowser()
	}

	@objc func articleSearch(_ sender: Any?) {
		coordinator?.showSearch()
	}

	@objc func addNewFeed(_ sender: Any?) {
		coordinator?.showAddFeed()
	}

	@objc func addNewFolder(_ sender: Any?) {
		coordinator?.showAddFolder()
	}

	@objc func cleanUp(_ sender: Any?) {
		coordinator?.cleanUp(conditional: false)
	}

	@objc func toggleReadFeedsFilter(_ sender: Any?) {
		coordinator?.toggleReadFeedsFilter()
	}

	@objc func toggleReadArticlesFilter(_ sender: Any?) {
		coordinator?.toggleReadArticlesFilter()
	}

	@objc func refresh(_ sender: Any?) {
		appDelegate.manualRefresh(errorHandler: ErrorHandler.present(self))
	}

	@objc func goToSettings(_ sender: Any?) {
		coordinator?.showSettings()
	}

	@objc func toggleRead(_ sender: Any?) {
		coordinator?.toggleReadForCurrentArticle()
	}

	@objc func toggleReaderView(_ sender: Any?) {
		coordinator?.toggleReaderViewForCurrentArticle()
	}

	// Wireloom: ⌘Y and ⇧⌘Y open the AI Summary panel on the named scope.
	@objc func summarizeArticle(_ sender: Any?) {
		coordinator?.summarizeCurrentArticle(.article)
	}

	@objc func summarizeStory(_ sender: Any?) {
		coordinator?.summarizeCurrentArticle(.story)
	}

	@objc func toggleStarred(_ sender: Any?) {
		coordinator?.toggleStarredForCurrentArticle()
	}
}
