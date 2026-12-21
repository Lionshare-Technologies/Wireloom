//
//  StoryMainMenuItems.swift
//  Wireloom
//
//  The main menu's commands for the 1.2 reading model
//  (Technotes/Wireloom12Design.md 6), added in code when the first main
//  window loads, beside the commands they belong with:
//
//  - View, after Hide Read Articles: Filter Stories (a submenu: Today, Hide
//    Opened, Followed Topics, Saved, Choose Topics…), then Notifications.
//  - Article, after Mark as Starred: Save Story and Notify Me of Updates.
//
//  The existing items are found by their actions, so nothing here depends
//  on their titles or their place in the menu.
//

import AppKit

@MainActor enum StoryMainMenuItems {

	static func installIfNeeded() {
		guard let mainMenu = NSApplication.shared.mainMenu else {
			return
		}
		guard location(of: #selector(MainWindowController.showNotifications(_:)), in: mainMenu) == nil else {
			return
		}

		if let (menu, index) = location(of: #selector(MainWindowController.toggleReadArticlesFilter(_:)), in: mainMenu) {
			let filterItem = NSMenuItem(title: MacStoryListStrings.filterStoriesMenuTitle, action: nil, keyEquivalent: "")
			filterItem.submenu = MainWindowController.makeStoryListFilterMenu()
			menu.insertItem(filterItem, at: index + 1)
			let notificationsItem = NSMenuItem(title: MacStoryListStrings.notificationsTitle, action: #selector(MainWindowController.showNotifications(_:)), keyEquivalent: "")
			menu.insertItem(notificationsItem, at: index + 2)
		}

		if let (menu, index) = location(of: #selector(MainWindowController.toggleStarred(_:)), in: mainMenu) {
			let saveItem = NSMenuItem(title: StorySavingStrings.saveStoryTitle, action: #selector(MainWindowController.toggleStorySaved(_:)), keyEquivalent: "")
			menu.insertItem(saveItem, at: index + 1)
			let notifyItem = NSMenuItem(title: StorySavingStrings.notifyMeOfUpdatesTitle, action: #selector(MainWindowController.toggleStoryNotifiesOfUpdates(_:)), keyEquivalent: "")
			menu.insertItem(notifyItem, at: index + 2)
		}
	}

	/// The menu that holds the first item with `action`, and the item's index in it.
	private static func location(of action: Selector, in menu: NSMenu) -> (NSMenu, Int)? {
		for (index, item) in menu.items.enumerated() {
			if item.action == action {
				return (menu, index)
			}
			if let submenu = item.submenu, let found = location(of: action, in: submenu) {
				return found
			}
		}
		return nil
	}
}
