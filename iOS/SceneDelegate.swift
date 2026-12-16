//
//  AppDelegate.swift
//  NetNewsWire
//
//  Created by Maurice Parker on 6/28/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit
import UserNotifications

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

	var window: UIWindow?
	var coordinator: SceneCoordinator!

	/// Wireloom: the tabs. `coordinator` is the Feeds tab’s.
	private var router: SceneRouter?

	// UIWindowScene delegate

	func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {

		window!.tintColor = Assets.Colors.primaryAccent

		let rootViewController = window!.rootViewController as! RootSplitViewController
		rootViewController.presentsWithGesture = true
		rootViewController.showsSecondaryOnlyButton = true
		rootViewController.preferredDisplayMode = UISplitViewController.DisplayMode(rawValue: AppDefaults.splitViewPreferredDisplayMode) ?? .oneBesideSecondary

		// On first run, show all three columns so the sidebar is visible.
		if AppDefaults.isFirstRun {
			rootViewController.preferredDisplayMode = .twoBesideSecondary
		}

		connectTabs(feedsSplitViewController: rootViewController, connectionOptions: connectionOptions)
	}

	func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
		appDelegate.resumeIfNecessary()
		router?.handle(shortcutItem)
		completionHandler(true)
	}

	func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
		appDelegate.resumeIfNecessary()
		router?.handle(userActivity)
	}

	func sceneDidEnterBackground(_ scene: UIScene) {
		router?.didEnterBackground()
		appDelegate.prepareAccountsForBackground()
	}

	func sceneWillEnterForeground(_ scene: UIScene) {
		appDelegate.resumeIfNecessary()
		appDelegate.prepareAccountsForForeground()
		router?.resetFocus()
	}

	func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? {
		router?.stateRestorationActivity
	}

	// API

	func handle(_ response: UNNotificationResponse) {
		appDelegate.resumeIfNecessary()
		router?.handle(response)
	}

	func suspend() {
		router?.suspend()
	}

	func cleanUp(conditional: Bool) {
		router?.cleanUp(conditional: conditional)
	}

	// Handle Opening of URLs

	func scene(_ scene: UIScene, openURLContexts urlContexts: Set<UIOpenURLContext>) {
		router?.open(urlContexts)
	}
}

private extension SceneDelegate {

	/// Wireloom: the storyboard’s split view becomes the Feeds tab.
	func connectTabs(feedsSplitViewController: RootSplitViewController, connectionOptions: UIScene.ConnectionOptions) {
		let router = SceneRouter(feedsSplitViewController: feedsSplitViewController)
		self.router = router
		coordinator = router.feedsCoordinator

		// An external action (notification tap, URL, shortcut, or user activity) dictates navigation, so the
		// selection isn’t restored as well. <https://github.com/Ranchero-Software/NetNewsWire/issues/4638>
		let hasPendingExternalAction = connectionOptions.notificationResponse != nil ||
			connectionOptions.urlContexts.first?.url != nil ||
			connectionOptions.shortcutItem != nil ||
			!connectionOptions.userActivities.isEmpty

		if let window {
			router.start(in: window, restoresFeedsSelection: !hasPendingExternalAction)
		}

		updateUserInterfaceStyle()

		NotificationCenter.default.addObserver(self, selector: #selector(handleUserInterfaceColorPaletteDidUpdate(_:)), name: .userInterfaceColorPaletteDidUpdate, object: nil)

		if connectionOptions.urlContexts.first?.url != nil {
			router.open(connectionOptions.urlContexts)
			return
		}

		if let shortcutItem = connectionOptions.shortcutItem {
			router.handle(shortcutItem)
			return
		}

		if let notificationResponse = connectionOptions.notificationResponse {
			router.handle(notificationResponse)
			return
		}

		if let userActivity = connectionOptions.userActivities.first {
			router.handle(userActivity)
		}
	}

	@objc func handleUserInterfaceColorPaletteDidUpdate(_ notification: Notification) {
		assert(Thread.isMainThread)
		Task {
			updateUserInterfaceStyle()
		}
	}

	@MainActor func updateUserInterfaceStyle() {
		switch AppDefaults.userInterfaceColorPalette {
		case .automatic:
			self.window?.overrideUserInterfaceStyle = .unspecified
		case .light:
			self.window?.overrideUserInterfaceStyle = .light
		case .dark:
			self.window?.overrideUserInterfaceStyle = .dark
		}
	}
}
