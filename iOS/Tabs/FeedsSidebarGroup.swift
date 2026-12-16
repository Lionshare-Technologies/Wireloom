//
//  FeedsSidebarGroup.swift
//  Wireloom
//
//  The feeds sections of the iPad tab sidebar (design 4.2, Technotes/iOSNavigation.md).
//  Each is a top-level, sidebar-only UITabGroup, which the sidebar shows as a
//  header with rows under it; groups are never nested, since the sidebar doesn’t
//  show a group inside a group as a section.
//
//  - Feeds: Starred, and Today and All Unread when shown.
//  - One per active account, titled with the account’s name: All Feeds, then
//    the account’s folders. Feeds themselves are left out to keep the sidebar short.
//
//  The tabs show nothing of their own. A view controller can’t be shared between
//  tabs, and the Feeds tab’s stack is the one that shows these items, so each row
//  has only a placeholder, and the router refuses every selection here and opens
//  the item in the Feeds tab instead (SceneRouter.shouldSelect).
//

import UIKit
import Account

/// What a row of the sidebar’s feeds sections opens in the Feeds tab.
enum FeedsSidebarTarget {
	case smartFeed(SidebarItemIdentifier)
	case account(accountID: String)
	case folder(accountID: String, folderID: Int)
}

@MainActor final class FeedsSidebarGroup: NSObject {

	static let identifier = "feedsGroup"

	/// The sections, in sidebar order: Feeds (left out while it has no rows), then one for each active
	/// account. The router appends them to the tab bar controller’s tabs.
	private(set) var groups = [UITabGroup]()

	/// Called after `groups` has gained, lost or reordered a section, for the router to set the tab bar
	/// controller’s tabs again. Not called for changes inside a section.
	var groupsDidChange: (() -> Void)?

	/// Starred, Today and All Unread.
	private let smartFeedsGroup: UITabGroup

	/// What every row opens, and every account’s section header, by its tab’s identifier. The identifiers
	/// come from the smart feed, account and folder identifiers, so a rebuild keeps the same tabs for
	/// the same items.
	private var targets = [String: FeedsSidebarTarget]()
	private var rowsByIdentifier = [String: UITab]()
	private var accountGroupsByIdentifier = [String: UITabGroup]()
	private var isRebuildScheduled = false
	private var isBadgeUpdateScheduled = false

	override init() {
		smartFeedsGroup = UITabGroup(title: NSLocalizedString("Feeds", comment: "Feeds"), image: nil, identifier: Self.identifier, children: [], viewControllerProvider: Self.placeholderProvider)
		smartFeedsGroup.preferredPlacement = .sidebarOnly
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

	/// True for every section and every row in one.
	func contains(_ tab: UITab) -> Bool {
		tab.identifier == Self.identifier || targets[tab.identifier] != nil
	}

	/// What a row opens. An account’s section header opens its account; the Feeds header opens nothing.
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

	/// The sections and their rows, in feeds list order. Existing tabs and groups are reused by identifier;
	/// a section’s `children` is set only when its rows change, and the router is told only when the
	/// sections themselves change.
	func rebuild() {
		var newTargets = [String: FeedsSidebarTarget]()
		var newRows = [String: UITab]()
		var newAccountGroups = [String: UITabGroup]()
		var newGroups = [UITabGroup]()

		// Starred, Today, All Unread: the shown smart feeds other than Stories and Coverage Gaps, which are tabs.
		// Their icons are symbol images, so the sidebar sizes them as it does the other rows’ symbols.
		var smartFeedRows = [UITab]()
		let smartFeeds = SmartFeedsController.shared
		for smartFeed in smartFeeds.shownSmartFeeds where !smartFeeds.isStoryFeed(smartFeed) {
			guard let sidebarItemID = smartFeed.sidebarItemID, case .smartFeed(let smartFeedID) = sidebarItemID else {
				continue
			}
			let identifier = "\(Self.identifier).smartFeed.\(smartFeedID)"
			let tab = rowTab(identifier: identifier, title: smartFeed.nameForDisplay, image: (smartFeed as? SmallIconProvider)?.smallIcon?.image)
			newTargets[identifier] = .smartFeed(sidebarItemID)
			newRows[identifier] = tab
			smartFeedRows.append(tab)
		}
		setChildren(smartFeedRows, of: smartFeedsGroup)
		if !smartFeedRows.isEmpty {
			newGroups.append(smartFeedsGroup)
		}

		// Each active account: All Feeds, then its folders.
		let allFeedsTitle = NSLocalizedString("All Feeds", comment: "iPad sidebar: the first row under an account’s name, which opens the account in the Feeds tab")
		for account in AccountManager.shared.sortedActiveAccounts {
			let accountID = account.accountID
			var accountRows = [UITab]()

			let allFeedsIdentifier = "\(Self.identifier).allFeeds.\(accountID)"
			let allFeedsTab = rowTab(identifier: allFeedsIdentifier, title: allFeedsTitle, image: UIImage(systemName: "tray.full"))
			newTargets[allFeedsIdentifier] = .account(accountID: accountID)
			newRows[allFeedsIdentifier] = allFeedsTab
			accountRows.append(allFeedsTab)

			for folder in account.sortedFolders ?? [] {
				let identifier = "\(Self.identifier).folder.\(accountID).\(folder.folderID)"
				let tab = rowTab(identifier: identifier, title: folder.nameForDisplay, image: UIImage(systemName: "folder"))
				newTargets[identifier] = .folder(accountID: accountID, folderID: folder.folderID)
				newRows[identifier] = tab
				accountRows.append(tab)
			}

			// The header is text only: the account’s icon is a bitmap, which the sidebar draws far too large.
			let groupIdentifier = "\(Self.identifier).account.\(accountID)"
			let accountGroup: UITabGroup
			if let existingGroup = accountGroupsByIdentifier[groupIdentifier] {
				accountGroup = existingGroup
				if accountGroup.title != account.nameForDisplay {
					accountGroup.title = account.nameForDisplay
				}
				setChildren(accountRows, of: accountGroup)
			} else {
				accountGroup = UITabGroup(title: account.nameForDisplay, image: nil, identifier: groupIdentifier, children: accountRows, viewControllerProvider: Self.placeholderProvider)
				accountGroup.preferredPlacement = .sidebarOnly
			}
			// Should UIKit ever let a header be chosen, it opens its account.
			newTargets[groupIdentifier] = .account(accountID: accountID)
			newAccountGroups[groupIdentifier] = accountGroup
			newGroups.append(accountGroup)
		}

		let didGroupsChange = groups.map({ $0.identifier }) != newGroups.map({ $0.identifier })
		targets = newTargets
		rowsByIdentifier = newRows
		accountGroupsByIdentifier = newAccountGroups
		groups = newGroups
		updateBadges()
		if didGroupsChange {
			groupsDidChange?()
		}
	}

	func setChildren(_ children: [UITab], of group: UITabGroup) {
		guard group.children.map({ $0.identifier }) != children.map({ $0.identifier }) else {
			return
		}
		group.children = children
	}

	/// A row’s tab: the one made before for `identifier`, with its title brought up to date, else a new one.
	/// A row’s image never changes.
	func rowTab(identifier: String, title: String, image: UIImage?) -> UITab {
		if let existingTab = rowsByIdentifier[identifier] {
			if existingTab.title != title {
				existingTab.title = title
			}
			return existingTab
		}
		return UITab(title: title, image: image, identifier: identifier, viewControllerProvider: Self.placeholderProvider)
	}

	/// Every row and group is given a view controller, though none is ever shown: choosing a row is
	/// refused and opened in the Feeds tab instead (`SceneRouter.shouldSelect`). On an iPad, setting the tab
	/// bar controller's tabs raised an assertion at launch when rows and groups, some of them empty,
	/// had no view controller at all.
	private static let placeholderProvider: (UITab) -> UIViewController = { _ in
		let viewController = UIViewController()
		viewController.view.backgroundColor = .systemBackground
		return viewController
	}

	/// Unread counts on the rows, as the tabs show theirs: a number, a dot, or nothing. An account’s count is
	/// on its All Feeds row; the headers have none.
	func updateBadges() {
		let unreadCountDisplay = AppDefaults.unreadCountDisplay
		for (identifier, tab) in rowsByIdentifier {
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
