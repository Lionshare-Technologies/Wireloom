//
//  AppDelegate.swift
//  NetNewsWire
//
//  Created by Maurice Parker on 6/28/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit
import UserNotifications
import Account

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

	var window: UIWindow?
	var coordinator: SceneCoordinator!

	/// Wireloom: the tab layout. Nil in the classic layout (`WireloomClassicLayout`), which runs as before.
	/// In the tab layout `coordinator` is the Feeds tab’s.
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

		if SceneRouter.isTabLayout {
			connectTabLayout(feedsSplitViewController: rootViewController, connectionOptions: connectionOptions)
			return
		}

		coordinator = SceneCoordinator(rootSplitViewController: rootViewController)
		rootViewController.coordinator = coordinator
		rootViewController.delegate = coordinator

		// An external action (notification tap, URL, shortcut, or user activity)
		// dictates navigation. Also doing selection restoration — previously selected feed
		// and article — at the same time would start two competing navigations.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4638>
		// Restore the window state, but skip restoring the selection.
		let hasPendingExternalAction = connectionOptions.notificationResponse != nil ||
			connectionOptions.urlContexts.first?.url != nil ||
			connectionOptions.shortcutItem != nil ||
			!connectionOptions.userActivities.isEmpty

		coordinator.restoreWindowState(restoreSelection: !hasPendingExternalAction)

		updateUserInterfaceStyle()

		NotificationCenter.default.addObserver(self, selector: #selector(handleUserInterfaceColorPaletteDidUpdate(_:)), name: .userInterfaceColorPaletteDidUpdate, object: nil)

		if connectionOptions.urlContexts.first?.url != nil {
			self.scene(scene, openURLContexts: connectionOptions.urlContexts)
			return
		}

		if let shortcutItem = connectionOptions.shortcutItem {
			handleShortcutItem(shortcutItem)
			return
		}

		if let notificationResponse = connectionOptions.notificationResponse {
			coordinator.handle(notificationResponse)
			return
		}

		// Handle activities from external sources (Handoff, Spotlight, Siri Shortcuts).
		// Skip handling session.stateRestorationActivity since UserDefaults now handles state restoration.
		if let userActivity = connectionOptions.userActivities.first {
			coordinator.handle(userActivity)
		}
	}

	func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
		appDelegate.resumeIfNecessary()
		handleShortcutItem(shortcutItem)
		completionHandler(true)
	}

	func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
		appDelegate.resumeIfNecessary()
		if let router {
			router.handle(userActivity)
			return
		}
		coordinator.handle(userActivity)
	}

	func sceneDidEnterBackground(_ scene: UIScene) {
		if let router {
			router.didEnterBackground()
		} else {
			coordinator.didEnterBackground()
		}
		appDelegate.prepareAccountsForBackground()
	}

	func sceneWillEnterForeground(_ scene: UIScene) {
		appDelegate.resumeIfNecessary()
		appDelegate.prepareAccountsForForeground()
		if let router {
			router.resetFocus()
		} else {
			coordinator.resetFocus()
		}
	}

	func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? {
		if let router {
			return router.stateRestorationActivity
		}
		return coordinator.stateRestorationActivity
	}

	// API

	func handle(_ response: UNNotificationResponse) {
		appDelegate.resumeIfNecessary()
		if let router {
			router.handle(response)
			return
		}
		coordinator.handle(response)
	}

	func suspend() {
		if let router {
			router.suspend()
			return
		}
		coordinator.suspend()
	}

	func cleanUp(conditional: Bool) {
		if let router {
			router.cleanUp(conditional: conditional)
			return
		}
		coordinator.cleanUp(conditional: conditional)
	}

	// Handle Opening of URLs

	func scene(_ scene: UIScene, openURLContexts urlContexts: Set<UIOpenURLContext>) {
		if let router {
			router.open(urlContexts)
			return
		}
		guard let context = urlContexts.first else { return }

		DispatchQueue.main.async {

			// Theme URLs leave Settings open so the install prompt can appear over it.
			let filename = context.url.standardizedFileURL.path
			if filename.hasSuffix(ArticleTheme.nnwThemeSuffix) {
				self.coordinator.importTheme(filename: filename)
				return
			}

			// Handle theme URLs: wireloom://theme/add?url={url}
			if let urlComponents = URLComponents(url: context.url, resolvingAgainstBaseURL: false), urlComponents.scheme?.lowercased() == "wireloom", urlComponents.host == "theme" {
				if let providedThemeURL = urlComponents.queryItems?.first(where: { $0.name == "url" })?.value, let themeURL = URL(string: providedThemeURL) {
					ArticleThemeDownloader.shared.downloadTheme(from: themeURL)
				}
				return
			}

			DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
				self.coordinator.dismissIfLaunchingFromExternalAction()
			}

			let urlString = context.url.absoluteString

			// Handle the feed: and feeds: schemes
			if urlString.starts(with: "feed:") || urlString.starts(with: "feeds:") {
				let normalizedURLString = urlString.normalizedURL
				if normalizedURLString.mayBeURL {
					self.coordinator.showAddFeed(initialFeed: normalizedURLString, initialFeedName: nil)
				}
				return
			}

			// Wireloom: show the Stories smart feed, or a story’s article (Top Stories widget)
			if urlString.contains(WidgetDeepLink.stories.url.absoluteString) {
				self.coordinator.handleTopStoriesWidgetLink(context.url)
				return
			}

			// Show Unread View or Article
			if urlString.contains(WidgetDeepLink.unread.url.absoluteString) {
				guard let comps = URLComponents(string: urlString ) else { return  }
				let id = comps.queryItems?.first(where: { $0.name == "id" })?.value
				if let id {
					if AccountManager.shared.isSuspended {
						AccountManager.shared.resumeAll()
					}
					// Wireloom: All Unread is hidden by default, so the article opens in its own feed.
					guard SmartFeedsController.shared.isShown(SmartFeedsController.shared.unreadFeed) else {
						self.coordinator.showWidgetArticleInItsFeed(articleID: id, accountID: nil)
						return
					}
					self.coordinator.selectAllUnreadFeed {
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
							self.coordinator.selectArticleInCurrentFeed(id, accountID: nil)
						}
					}
				} else {
					self.coordinator.selectAllUnreadFeed()
				}
				return
			}

			// Show Today View or Article
			if urlString.contains(WidgetDeepLink.today.url.absoluteString) {
				guard let comps = URLComponents(string: urlString ) else { return  }
				let id = comps.queryItems?.first(where: { $0.name == "id" })?.value
				if let id {
					if AccountManager.shared.isSuspended {
						AccountManager.shared.resumeAll()
					}
					// Wireloom: Today is hidden by default, so the article opens in its own feed.
					guard SmartFeedsController.shared.isShown(SmartFeedsController.shared.todayFeed) else {
						self.coordinator.showWidgetArticleInItsFeed(articleID: id, accountID: nil)
						return
					}
					self.coordinator.selectTodayFeed {
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
							self.coordinator.selectArticleInCurrentFeed(id, accountID: nil)
						}
					}
				} else {
					self.coordinator.selectTodayFeed()
				}
				return
			}

			// Show Starred View or Article
			if urlString.contains(WidgetDeepLink.starred.url.absoluteString) {
				guard let comps = URLComponents(string: urlString ) else { return  }
				let id = comps.queryItems?.first(where: { $0.name == "id" })?.value
				if let id {
					if AccountManager.shared.isSuspended {
						AccountManager.shared.resumeAll()
					}
					self .coordinator.selectStarredFeed {
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
							self.coordinator.selectArticleInCurrentFeed(id, accountID: nil)
						}
					}
				} else {
					self.coordinator.selectStarredFeed()
				}
				return
			}
		}
	}
}

private extension SceneDelegate {

	/// Wireloom: the tab layout. The storyboard’s split view becomes the Feeds tab.
	func connectTabLayout(feedsSplitViewController: RootSplitViewController, connectionOptions: UIScene.ConnectionOptions) {
		let router = SceneRouter(feedsSplitViewController: feedsSplitViewController)
		self.router = router
		coordinator = router.feedsCoordinator

		// As in the classic layout: an external action dictates navigation, so the selection isn’t restored as well.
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

	func handleShortcutItem(_ shortcutItem: UIApplicationShortcutItem) {
		if let router {
			router.handle(shortcutItem)
			return
		}
		switch shortcutItem.type {
		case "com.ranchero.NetNewsWire.FirstUnread":
			coordinator.selectFirstUnreadInAllUnread()
		case "com.ranchero.NetNewsWire.ShowSearch":
			coordinator.showSearch()
		case "com.ranchero.NetNewsWire.ShowAdd":
			coordinator.showAddFeed()
		default:
			break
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
