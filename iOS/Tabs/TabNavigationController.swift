//
//  TabNavigationController.swift
//  Wireloom
//
//  The one navigation stack of a tab (Technotes/iOSNavigation.md). Feeds:
//  the feeds list, then a timeline. Stories, Coverage Gaps and Search: the
//  timeline. The article is presented over the stack as a cover, in its own
//  navigation controller (ArticleNavigationController). Its SceneCoordinator
//  changes the stack (SceneCoordinator+Stack.swift); this controller answers
//  the keyboard commands and menu actions that reach it through the
//  responder chain (CoordinatedNavigationController), and does a tab’s
//  first-appearance work.
//

import UIKit

final class TabNavigationController: CoordinatedNavigationController {

	/// The Mark All as Read confirmation points at the timeline’s button.
	override var markAllAsReadConfirmationAnchor: UIBarButtonItem? {
		coordinator?.timelineMarkAllAsReadButton
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		guard let coordinator else {
			return
		}
		NavigationLog.log("tab appeared: \(coordinator.role.logName), depth \(viewControllers.count), top \(topViewController.map { String(describing: type(of: $0)) } ?? "none")")
		coordinator.router?.tabDidAppear(coordinator)
		coordinator.resetFocus()
	}
}
