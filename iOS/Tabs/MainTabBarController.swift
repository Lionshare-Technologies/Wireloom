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

	/// The article view hides the status bar in full screen, through its tab’s navigation controller.
	override var childForStatusBarHidden: UIViewController? {
		selectedViewController
	}

	/// As the Mac’s Go menu: ⌘1 Stories, ⌘2 Coverage Gaps, ⌘3 Starred, ⌘4 Today, ⌘5 All Unread, ⌘6 Feeds.
	/// Stories, Coverage Gaps and Feeds select their tab; Starred, Today and All Unread open in the Feeds tab.
	/// Each is left out while its tab or smart feed is hidden in Settings. Here, not in KeyboardManager, so
	/// they work in every tab. Settings keeps ⌘, and Search ⌥⌘F (KeyboardManager).
	override var keyCommands: [UIKeyCommand]? {
		let smartFeeds = SmartFeedsController.shared
		var keyCommands = [UIKeyCommand]()
		for (input, tabID) in [("1", SceneRouter.Tab.stories), ("2", SceneRouter.Tab.coverageGaps)] {
			if let keyCommand = selectTabKeyCommand(input: input, tabID: tabID) {
				keyCommands.append(keyCommand)
			}
		}
		let goToSmartFeeds: [(input: String, title: String, isShown: Bool, action: Selector)] = [
			("3", NSLocalizedString("Go To Starred", comment: "Go To Starred"), smartFeeds.isShown(smartFeeds.starredFeed), #selector(goToStarredFromKeyboard(_:))),
			("4", NSLocalizedString("Go To Today", comment: "Go To Today"), smartFeeds.isShown(smartFeeds.todayFeed), #selector(goToTodayFromKeyboard(_:))),
			("5", NSLocalizedString("Go To All Unread", comment: "Go To All Unread"), smartFeeds.isShown(smartFeeds.unreadFeed), #selector(goToAllUnreadFromKeyboard(_:)))
		]
		for goToSmartFeed in goToSmartFeeds where goToSmartFeed.isShown {
			let keyCommand = UIKeyCommand(title: goToSmartFeed.title, action: goToSmartFeed.action, input: goToSmartFeed.input, modifierFlags: .command)
			keyCommand.wantsPriorityOverSystemBehavior = true
			keyCommands.append(keyCommand)
		}
		if let keyCommand = selectTabKeyCommand(input: "6", tabID: .feeds) {
			keyCommands.append(keyCommand)
		}
		return keyCommands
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
		guard let identifier = sender.propertyList as? String, let tab = tabs.first(where: { $0.identifier == identifier }) else {
			return
		}
		guard selectedTab !== tab else {
			return
		}
		selectedTab = tab
		router?.userDidSelect(tab)
	}

	@objc func goToStarredFromKeyboard(_ sender: Any?) {
		router?.show(.feeds) { coordinator in
			coordinator.selectStarredFeed()
		}
	}

	@objc func goToTodayFromKeyboard(_ sender: Any?) {
		router?.show(.feeds) { coordinator in
			coordinator.selectTodayFeed()
		}
	}

	@objc func goToAllUnreadFromKeyboard(_ sender: Any?) {
		router?.show(.feeds) { coordinator in
			coordinator.selectAllUnreadFeed()
		}
	}
}

private extension MainTabBarController {

	/// Nil while the tab is hidden (Show Stories and Show Coverage Gaps).
	func selectTabKeyCommand(input: String, tabID: SceneRouter.Tab) -> UIKeyCommand? {
		guard let tab = tabs.first(where: { $0.identifier == tabID.rawValue }) else {
			return nil
		}
		let keyCommand = UIKeyCommand(title: tab.title, action: #selector(selectTabFromKeyboard(_:)), input: input, modifierFlags: .command, propertyList: tabID.rawValue)
		keyCommand.wantsPriorityOverSystemBehavior = true
		return keyCommand
	}
}

// MARK: - UITabBarControllerDelegate

extension MainTabBarController: UITabBarControllerDelegate {

	func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
		if previousTab === selectedTab {
			router?.userDidReselect(selectedTab)
			return
		}
		router?.userDidSelect(selectedTab)
	}

	/// The iPad sidebar’s Feeds group owns no view controllers: the router opens its rows in the Feeds tab.
	func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
		router?.shouldSelect(tab) ?? true
	}
}
