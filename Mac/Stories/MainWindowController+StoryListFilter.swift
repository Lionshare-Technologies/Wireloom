//
//  MainWindowController+StoryListFilter.swift
//  Wireloom
//
//  The Stories and Coverage Gaps list filter's commands on the Mac
//  (Technotes/Wireloom12Design.md 6):
//
//  - While one of those lists is showing, the toolbar's read filter item
//    (and the filter button above the list) opens a menu: Today, Hide
//    Opened, Followed Topics, Saved, then Choose Topics…. Its symbol is
//    filled while any option is on. In every other list it hides and shows
//    read articles as before.
//  - The same commands are in the View menu, under Filter Stories
//    (StoryMainMenuItems.swift).
//
//  Today, Followed Topics and Saved are StorySettings; Hide Opened is the
//  list's hide-read state, which Hide Read Articles (⇧⌘H) also toggles.
//

import AppKit
import StoryKit

extension MainWindowController {

	/// The options that are on for the story list showing. Empty while another list shows.
	var storyListFilter: StoryListFilter {
		storyListTimelineViewController?.storyListFilter ?? []
	}

	/// Turns options on or off for the story list showing.
	func setStoryListFilter(_ options: StoryListFilter, isOn: Bool) {
		guard let timelineViewController = storyListTimelineViewController, let kind = timelineViewController.storyListKind else {
			return
		}
		if options.contains(.unread), (timelineViewController.isReadFiltered ?? false) != isOn {
			toggleReadArticlesFilterInTimeline()
		}

		let storedOptions = options.intersection(StorySettings.storedListFilterOptions)
		if !storedOptions.isEmpty {
			var filter = kind.listFilter
			if isOn {
				filter.formUnion(storedOptions)
			} else {
				filter.subtract(storedOptions)
			}
			// The setting's notification refetches the list.
			switch kind {
			case .stories:
				StorySettings.storiesListFilter = filter
			case .coverageGaps:
				StorySettings.coverageGapsListFilter = filter
			}
		}
		storyListFilterDidChange()
	}

	// MARK: - Actions

	/// A filter option's menu item: its tag is the option.
	@objc func toggleStoryListFilterOption(_ sender: Any?) {
		guard let menuItem = sender as? NSMenuItem else {
			return
		}
		let option = StoryListFilter(rawValue: menuItem.tag)
		setStoryListFilter(option, isOn: !storyListFilter.contains(option))
	}

	@objc func chooseStoryTopics(_ sender: Any?) {
		TopicsPreferences.show(topicID: nil)
	}

	@objc func clearStoryListFilter(_ sender: Any?) {
		setStoryListFilter(.all, isOn: false)
	}

	// MARK: - Menu

	/// Today, Hide Opened, Followed Topics, Saved, a separator, Choose Topics…. The items find this
	/// window through the responder chain, and are checked when they are validated.
	static func makeStoryListFilterMenu() -> NSMenu {
		let menu = NSMenu(title: StoryListFilterStrings.filterTitle)
		let options: [(String, StoryListFilter)] = [
			(StoryListFilterStrings.todayTitle, .today),
			(MacStoryListStrings.hideOpenedTitle, .unread),
			(StoryListFilterStrings.followedTopicsTitle, .followedTopics),
			(MacStoryListStrings.savedFilterTitle, .saved)
		]
		for (title, option) in options {
			let item = NSMenuItem(title: title, action: #selector(MainWindowController.toggleStoryListFilterOption(_:)), keyEquivalent: "")
			item.tag = option.rawValue
			menu.addItem(item)
		}
		menu.addItem(NSMenuItem.separator())
		menu.addItem(NSMenuItem(title: MacStoryListStrings.chooseTopicsMenuTitle, action: #selector(MainWindowController.chooseStoryTopics(_:)), keyEquivalent: ""))
		return menu
	}

	/// Opens the filter menu under the button that was pressed.
	func showStoryListFilterMenu(from button: NSButton) {
		let menu = Self.makeStoryListFilterMenu()
		let filter = storyListFilter
		for item in menu.items where item.action == #selector(toggleStoryListFilterOption(_:)) {
			item.state = filter.contains(StoryListFilter(rawValue: item.tag)) ? .on : .off
		}
		let origin = NSPoint(x: 0.0, y: button.isFlipped ? button.bounds.maxY + 4.0 : button.bounds.minY - 4.0)
		menu.popUp(positioning: nil, at: origin, in: button)
	}

	// MARK: - Validation

	/// A filter option, or Choose Topics…: enabled only while Stories or Coverage Gaps is showing.
	func validateStoryListFilterCommand(_ item: NSValidatedUserInterfaceItem) -> Bool {
		if let menuItem = item as? NSMenuItem, menuItem.action == #selector(toggleStoryListFilterOption(_:)) {
			menuItem.state = storyListFilter.contains(StoryListFilter(rawValue: menuItem.tag)) ? .on : .off
		}
		return storyListTimelineViewController != nil
	}

	/// The toolbar's read filter item while a story list is showing: the filter menu's button.
	/// Returns false, having put the item back as it was, while another list shows.
	func configureFilterToolbarItemForStoryList(_ toolbarItem: NSToolbarItem) -> Bool {
		let button = toolbarItem.view as? NSButton
		guard storyListTimelineViewController != nil else {
			if toolbarItem.menuFormRepresentation?.submenu != nil {
				let title = NSLocalizedString("Read Articles Filter", comment: "Read Articles Filter")
				toolbarItem.label = title
				toolbarItem.menuFormRepresentation = NSMenuItem(title: title, action: #selector(toggleReadArticlesFilter(_:)), keyEquivalent: "")
				button?.setAccessibilityLabel(nil)
			}
			return false
		}
		let title = StoryListFilterStrings.filterTitle
		toolbarItem.toolTip = MacStoryListStrings.filterToolTip
		toolbarItem.label = title
		button?.image = storyListFilter.isEmpty ? Assets.Images.filterInactive : Assets.Images.filterActive
		button?.setAccessibilityLabel(MacStoryListStrings.filterToolTip)
		if toolbarItem.menuFormRepresentation?.submenu == nil {
			// Text Only mode and the overflow menu show the options as a submenu.
			let menuFormItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
			menuFormItem.submenu = Self.makeStoryListFilterMenu()
			toolbarItem.menuFormRepresentation = menuFormItem
		}
		return true
	}
}
