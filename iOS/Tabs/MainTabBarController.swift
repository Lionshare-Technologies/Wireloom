//
//  MainTabBarController.swift
//  Wireloom
//
//  The window’s root view controller in the tab layout. The tabs and what
//  they show are SceneRouter’s; this tells the router when the user
//  selects a tab.
//

import UIKit

final class MainTabBarController: UITabBarController {

	weak var router: SceneRouter?

	/// The article view hides the status bar in full screen, through its split view controller.
	override var childForStatusBarHidden: UIViewController? {
		selectedViewController
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		delegate = self
		if #available(iOS 26.0, *) {
			tabBarMinimizeBehavior = .onScrollDown
		}
	}
}

// MARK: - UITabBarControllerDelegate

extension MainTabBarController: UITabBarControllerDelegate {

	func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
		router?.userDidSelect(selectedTab)
	}
}
