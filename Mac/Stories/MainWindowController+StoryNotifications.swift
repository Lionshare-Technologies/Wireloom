//
//  MainWindowController+StoryNotifications.swift
//  Wireloom
//
//  The Notifications toolbar item and command on the Mac
//  (Technotes/Wireloom12Design.md 6): a bell, with a red dot while any
//  notification is unseen, that opens the Notifications popover
//  (NotificationsPopoverController.swift). The item is in the default
//  toolbar directly after the filter item; a toolbar arranged before it
//  existed gets it there once.
//
//  Also here: what the window sets up for the 1.2 commands when it loads.
//

import AppKit
import RSCore

extension NSToolbarItem.Identifier {
	static let notifications = NSToolbarItem.Identifier("notifications") // Wireloom
}

extension MainWindowController {

	/// Called once, when the window loads.
	func setUpStoryCommands() {
		StoryMainMenuItems.installIfNeeded()
		notificationsPopoverController.mainWindowController = self
		// A tapped combined notification, or one whose story is gone, opens the list at its row.
		StoryNotificationCenter.shared.openNotificationsList = { [weak self] recordID in
			self?.showNotificationsPopover(highlighting: recordID)
		}
		NotificationCenter.default.addObserver(self, selector: #selector(storyCommandStateDidChange(_:)), name: .StoryNotificationsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(storyCommandStateDidChange(_:)), name: .SavedStoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(storyCommandStateDidChange(_:)), name: .StoriesListFilterDidChange, object: nil)
	}

	/// The unseen count, a save or a filter changed: the toolbar's bell, Save and filter items follow.
	@objc func storyCommandStateDidChange(_ note: Notification) {
		CoalescingQueue.standard.add(self, #selector(makeToolbarValidate))
	}

	// MARK: - Actions

	@objc func showNotifications(_ sender: Any?) {
		if notificationsPopoverController.isShowing {
			notificationsPopoverController.close()
			return
		}
		showNotificationsPopover(highlighting: nil)
	}

	/// From the toolbar item, or from the top trailing corner of the window when the item is not in the toolbar.
	func showNotificationsPopover(highlighting recordID: String?) {
		guard let window else {
			return
		}
		if !window.isVisible || window.isMiniaturized {
			window.makeKeyAndOrderFront(nil)
		}
		if let button = window.toolbar?.existingItem(withIdentifier: .notifications)?.view, button.window != nil {
			notificationsPopoverController.show(highlighting: recordID, relativeTo: button.bounds, of: button)
			return
		}
		guard let contentView = window.contentView else {
			return
		}
		let layoutRect = contentView.convert(window.contentLayoutRect, from: nil)
		let topEdge = contentView.isFlipped ? layoutRect.minY : layoutRect.maxY - 1.0
		let anchorRect = NSRect(x: layoutRect.maxX - 40.0, y: topEdge, width: 1.0, height: 1.0)
		notificationsPopoverController.show(highlighting: recordID, relativeTo: anchorRect, of: contentView)
	}

	// MARK: - Toolbar

	func buildNotificationsToolbarItem() -> NSToolbarItem {
		let title = MacStoryListStrings.notificationsTitle
		let toolbarItem = RSToolbarItem(itemIdentifier: .notifications)
		toolbarItem.autovalidates = true
		toolbarItem.label = title
		toolbarItem.paletteLabel = title
		toolbarItem.toolTip = title
		let button = NotificationsToolbarButton()
		button.action = #selector(showNotifications(_:))
		toolbarItem.view = button
		toolbarItem.menuFormRepresentation = NSMenuItem(title: title, action: #selector(showNotifications(_:)), keyEquivalent: "")
		return toolbarItem
	}

	/// Always enabled. The toolbar item's dot follows the unseen count.
	func validateShowNotifications(_ item: NSValidatedUserInterfaceItem) -> Bool {
		if let toolbarItem = item as? NSToolbarItem, let button = toolbarItem.view as? NotificationsToolbarButton {
			button.showsUnseenDot = StoryNotificationCenter.shared.unseenCount > 0
		}
		return true
	}

	/// A toolbar arrangement saved before the Notifications item existed does not have it. It is put
	/// directly after the filter item, once; after that the arrangement is the reader's.
	func addNotificationsToolbarItemOnce(to toolbar: NSToolbar) {
		let defaultsKey = "didAddNotificationsToolbarItem"
		guard !UserDefaults.standard.bool(forKey: defaultsKey) else {
			return
		}
		UserDefaults.standard.set(true, forKey: defaultsKey)
		guard toolbar.existingItem(withIdentifier: .notifications) == nil else {
			return
		}
		guard let filterIndex = toolbar.items.firstIndex(where: { $0.itemIdentifier == .toggleReadArticlesFilter }) else {
			return
		}
		toolbar.insertItem(withItemIdentifier: .notifications, at: filterIndex + 1)
	}
}
