//
//  ListKeyboardValidation.swift
//  Wireloom
//
//  The lists’ arrow and Return commands (Technotes/iOSNavigation.md,
//  "Keyboard") are offered only where they do something. The commands are
//  the lists’ own (the shortcut plists and KeyboardManager); whether each
//  does something now is the coordinator’s (SceneCoordinator, "Keyboard").
//  A command a list declines here passes up the responder chain, where
//  nothing else answers it, so it is neither performed nor listed.
//
//  Mark All as Read is declined in Stories and Coverage Gaps, where only
//  opening a story marks it read (Technotes/ReadingModel.md).
//

import UIKit

extension MainFeedCollectionViewController {

	override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
		if action == #selector(navigateToTimeline(_:)) {
			return coordinator?.canNavigateToTimeline ?? false
		}
		if action == #selector(markAllAsRead(_:)), !(coordinator?.canMarkAllAsReadInTimeline ?? false) {
			return false
		}
		return super.canPerformAction(action, withSender: sender)
	}
}

extension MainTimelineViewController {

	override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
		if action == #selector(navigateToSidebar(_:)) {
			return coordinator?.canNavigateToFeeds ?? false
		}
		if action == #selector(navigateToDetail(_:)) {
			return coordinator?.canNavigateToDetail ?? false
		}
		// The timeline also has markAllAsRead(_ articles:), which is not the command.
		if action == #selector(markAllAsRead(_:) as (Any?) -> Void), !(coordinator?.canMarkAllAsReadInTimeline ?? false) {
			return false
		}
		return super.canPerformAction(action, withSender: sender)
	}
}

extension CoordinatedNavigationController {

	override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
		if action == #selector(markAllAsReadAndGoToNextUnread(_:)), !(coordinator?.canMarkAllAsReadInTimeline ?? false) {
			return false
		}
		return super.canPerformAction(action, withSender: sender)
	}
}
