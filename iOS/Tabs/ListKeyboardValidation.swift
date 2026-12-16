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

import UIKit

extension MainFeedCollectionViewController {

	override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
		if action == #selector(navigateToTimeline(_:)) {
			return coordinator?.canNavigateToTimeline ?? false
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
		return super.canPerformAction(action, withSender: sender)
	}
}
