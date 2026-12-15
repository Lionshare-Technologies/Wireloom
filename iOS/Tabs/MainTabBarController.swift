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

	/// ⌘1 to ⌘5 select the tabs, in order. The Go To Today, All Unread and Starred commands
	/// move to ⌘6 to ⌘8 in the tab layout (KeyboardManager).
	override var keyCommands: [UIKeyCommand]? {
		tabs.prefix(5).enumerated().map { index, tab in
			let keyCommand = UIKeyCommand(title: tab.title, action: #selector(selectTabFromKeyboard(_:)), input: String(index + 1), modifierFlags: .command, propertyList: index)
			keyCommand.wantsPriorityOverSystemBehavior = true
			return keyCommand
		}
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		delegate = self
		if UIDevice.current.userInterfaceIdiom == .pad {
			// The tab bar at the top, which the user can turn into a sidebar.
			mode = .tabSidebar
		}
		if #available(iOS 26.0, *) {
			tabBarMinimizeBehavior = .onScrollDown
		}
	}

	@objc func selectTabFromKeyboard(_ sender: UIKeyCommand) {
		guard let index = sender.propertyList as? Int, tabs.indices.contains(index) else {
			return
		}
		let tab = tabs[index]
		guard selectedTab !== tab else {
			return
		}
		selectedTab = tab
		router?.userDidSelect(tab)
	}
}

// MARK: - UITabBarControllerDelegate

extension MainTabBarController: UITabBarControllerDelegate {

	func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
		router?.userDidSelect(selectedTab)
	}

	/// The iPad sidebar’s Feeds group owns no view controllers: the router opens its rows in the Feeds tab.
	func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
		router?.shouldSelect(tab) ?? true
	}
}
