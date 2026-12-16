//
//  FeedsSidebarGroup.swift
//  Wireloom
//
//  The Feeds group in the iPad tab sidebar (design 4.2, Technotes/iOSNavigation.md):
//  Starred, Today and All Unread when shown, then each active account with its
//  folders beneath it. Sidebar only: never a tab in the tab bar.
//
//  Its tabs show nothing of their own. A view controller can’t be shared between
//  tabs, and the Feeds tab’s stack is the one that shows these items, so each row
//  has only a placeholder, and the router refuses every selection in this group
//  and opens the item in the Feeds tab instead (SceneRouter.shouldSelect).
//

import UIKit
import Account

/// What a row of the Feeds group opens in the Feeds tab.
enum FeedsSidebarTarget {
	case smartFeed(SidebarItemIdentifier)
	case account(accountID: String)
	case folder(accountID: String, folderID: Int)
}

@MainActor final class FeedsSidebarGroup: NSObject {

	static let identifier = "feedsGroup"

	let group: UITabGroup

	/// Every row, by its tab’s identifier. The identifiers come from the smart feed, account and folder
	/// identifiers, so a rebuild keeps the same tabs for the same items.
	private var targets = [String: FeedsSidebarTarget]()
	private var tabsByIdentifier = [String: UITab]()
	private var isRebuildScheduled = false
	private var isBadgeUpdateScheduled = false

	override init() {
		group = UITabGroup(title: NSLocalizedString("Feeds", comment: "Feeds"), image: nil, identifier: Self.identifier, children: [], viewControllerProvider: Self.placeholderProvider)
		group.preferredPlacement = .sidebarOnly
		super.init()
		rebuild()

		// The structural changes the feeds list rebuilds on, and the smart feeds’ switches.
		let structuralChanges: [Notification.Name] = [.ChildrenDidChange, .DisplayNameDidChange, .AccountStateDidChange, .UserDidAddAccount, .UserDidDeleteAccount, .sidebarSmartFeedsVisibilityDidChange]
		for name in structuralChanges {
			NotificationCenter.default.addObserver(self, selector: #selector(structureDidChange(_:)), name: name, object: nil)
		}
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountsDidChange(_:)), name: .UnreadCountDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountsDidChange(_:)), name: .unreadCountDisplaySettingDidChange, object: nil)
	}

	/// True for the group and every row in it.
	func contains(_ tab: UITab) -> Bool {
		tab.identifier == Self.identifier || targets[tab.identifier] != nil
	}

	func target(for tab: UITab) -> FeedsSidebarTarget? {
		targets[tab.identifier]
	}
}

private extension FeedsSidebarGroup {

	@objc func structureDidChange(_ note: Notification) {
		guard !isRebuildScheduled else {
			return
		}
		isRebuildScheduled = true
		DispatchQueue.main.async { [weak self] in
			guard let self else {
				return
			}
			self.isRebuildScheduled = false
			self.rebuild()
		}
	}

	@objc func unreadCountsDidChange(_ note: Notification) {
		guard !isBadgeUpdateScheduled else {
			return
		}
		isBadgeUpdateScheduled = true
		DispatchQueue.main.async { [weak self] in
			guard let self else {
				return
			}
			self.isBadgeUpdateScheduled = false
			self.updateBadges()
		}
	}

	/// The rows, in feeds list order. Existing tabs are reused by identifier; `children` is set only
	/// when the rows change.
	func rebuild() {
		var newTargets = [String: FeedsSidebarTarget]()
		var newTabs = [String: UITab]()
		var children = [UITab]()

		// Starred, Today, All Unread: the shown smart feeds other than Stories and Coverage Gaps, which are tabs.
		let smartFeeds = SmartFeedsController.shared
		for smartFeed in smartFeeds.shownSmartFeeds where !smartFeeds.isStoryFeed(smartFeed) {
			guard let sidebarItemID = smartFeed.sidebarItemID, case .smartFeed(let smartFeedID) = sidebarItemID else {
				continue
			}
			let identifier = "\(Self.identifier).smartFeed.\(smartFeedID)"
			let tab = rowTab(identifier: identifier, title: smartFeed.nameForDisplay, image: (smartFeed as? SmallIconProvider)?.smallIcon?.image)
			newTargets[identifier] = .smartFeed(sidebarItemID)
			newTabs[identifier] = tab
			children.append(tab)
		}

		// Each active account, its folders beneath it. Feeds are left out to keep the sidebar short.
		for account in AccountManager.shared.sortedActiveAccounts {
			var folderTabs = [UITab]()
			for folder in account.sortedFolders ?? [] {
				let identifier = "\(Self.identifier).folder.\(account.accountID).\(folder.folderID)"
				let tab = rowTab(identifier: identifier, title: folder.nameForDisplay, image: folder.smallIcon?.image)
				newTargets[identifier] = .folder(accountID: account.accountID, folderID: folder.folderID)
				newTabs[identifier] = tab
				folderTabs.append(tab)
			}

			let identifier = "\(Self.identifier).account.\(account.accountID)"
			let accountGroup: UITabGroup
			if let existingGroup = tabsByIdentifier[identifier] as? UITabGroup {
				accountGroup = existingGroup
				accountGroup.title = account.nameForDisplay
				accountGroup.image = account.smallIcon?.image
				if accountGroup.children.map({ $0.identifier }) != folderTabs.map({ $0.identifier }) {
					accountGroup.children = folderTabs
				}
			} else {
				accountGroup = UITabGroup(title: account.nameForDisplay, image: account.smallIcon?.image, identifier: identifier, children: folderTabs, viewControllerProvider: Self.placeholderProvider)
			}
			newTargets[identifier] = .account(accountID: account.accountID)
			newTabs[identifier] = accountGroup
			children.append(accountGroup)
		}

		targets = newTargets
		tabsByIdentifier = newTabs
		if group.children.map({ $0.identifier }) != children.map({ $0.identifier }) {
			group.children = children
		}
		updateBadges()
	}

	func rowTab(identifier: String, title: String, image: UIImage?) -> UITab {
		if let existingTab = tabsByIdentifier[identifier], !(existingTab is UITabGroup) {
			existingTab.title = title
			existingTab.image = image
			return existingTab
		}
		return UITab(title: title, image: image, identifier: identifier, viewControllerProvider: Self.placeholderProvider)
	}

	/// Every row and group is given a view controller, though none is ever shown: choosing a row is
	/// refused and opened in the Feeds tab instead (`SceneRouter.shouldSelect`). On an iPad, setting the tab
	/// bar controller's tabs raised an assertion at launch when rows and groups, some of them empty
	/// (an account with no folders), had no view controller at all.
	private static let placeholderProvider: (UITab) -> UIViewController = { _ in
		let viewController = UIViewController()
		viewController.view.backgroundColor = .systemBackground
		return viewController
	}

	/// Unread counts as the tabs show theirs: a number, a dot, or nothing.
	func updateBadges() {
		let unreadCountDisplay = AppDefaults.unreadCountDisplay
		for (identifier, tab) in tabsByIdentifier {
			guard let target = targets[identifier] else {
				continue
			}
			tab.badgeValue = unreadCountDisplay.text(for: unreadCount(for: target))
		}
	}

	func unreadCount(for target: FeedsSidebarTarget) -> Int {
		switch target {
		case .smartFeed(let sidebarItemID):
			return SmartFeedsController.shared.find(by: sidebarItemID)?.unreadCount ?? 0
		case .account(let accountID):
			return AccountManager.shared.existingAccount(accountID: accountID)?.unreadCount ?? 0
		case .folder(let accountID, let folderID):
			return AccountManager.shared.existingAccount(accountID: accountID)?.existingFolder(withID: folderID)?.unreadCount ?? 0
		}
	}
}
