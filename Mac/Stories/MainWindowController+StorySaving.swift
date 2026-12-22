//
//  MainWindowController+StorySaving.swift
//  Wireloom
//
//  Save on the Mac (Technotes/Wireloom12Design.md 3 and 6). While the
//  article showing was opened from Stories or Coverage Gaps and belongs to a
//  story, the toolbar's Star item is Save: a bookmark, filled when the story
//  is saved. A click saves or unsaves the story; holding the button (or a
//  secondary click) opens its menu: Saved, Notify Me of Updates, then Star
//  This Article, which stars only the article showing. Everywhere else the
//  item is Star, as before.
//
//  The Article menu has Save Story and Notify Me of Updates after Mark as
//  Starred (StoryMainMenuItems.swift).
//

import AppKit
import RSCore
import StoryKit

extension MainWindowController {

	/// The story Save acts on: that of the article showing, while it was opened from Stories or Coverage Gaps.
	var storyForSaving: Story? {
		guard let timelineViewController = storyListTimelineViewController, let article = timelineViewController.oneArticleForArticleCommands else {
			return nil
		}
		return StoryCoordinator.shared.story(for: article)
	}

	// MARK: - Actions

	/// The toolbar item: Save while a story from Stories or Coverage Gaps is showing, else Star.
	@objc func toolbarStarOrSave(_ sender: Any?) {
		guard storyForSaving != nil else {
			toggleStarred(sender)
			return
		}
		toggleStorySaved(sender)
	}

	@objc func toggleStorySaved(_ sender: Any?) {
		guard let story = storyForSaving else {
			return
		}
		let savedStories = SavedStories.shared
		savedStories.setSaved(!savedStories.isSaved(story), for: story)
		makeToolbarValidate()
	}

	@objc func toggleStoryNotifiesOfUpdates(_ sender: Any?) {
		guard let story = storyForSaving else {
			return
		}
		let savedStories = SavedStories.shared
		savedStories.setNotifiesOfUpdates(!savedStories.notifiesOfUpdates(story), for: story)
	}

	/// Star This Article in the Save menu: only the article showing.
	@objc func toggleStarOfArticleShowing(_ sender: Any?) {
		toggleStarred(sender)
	}

	// MARK: - Menu

	/// Saved, Notify Me of Updates, a separator, Star This Article. Checked and worded when validated.
	static func makeStorySaveMenu() -> NSMenu {
		let menu = NSMenu(title: StorySavingStrings.saveTitle)
		let savedItem = NSMenuItem(title: StorySavingStrings.savedTitle, action: #selector(MainWindowController.toggleStorySaved(_:)), keyEquivalent: "")
		savedItem.tag = StorySaveMenuTag.savedCheck
		menu.addItem(savedItem)
		menu.addItem(NSMenuItem(title: StorySavingStrings.notifyMeOfUpdatesTitle, action: #selector(MainWindowController.toggleStoryNotifiesOfUpdates(_:)), keyEquivalent: ""))
		menu.addItem(NSMenuItem.separator())
		menu.addItem(NSMenuItem(title: StorySavingStrings.starThisArticleTitle, action: #selector(MainWindowController.toggleStarOfArticleShowing(_:)), keyEquivalent: ""))
		return menu
	}

	// MARK: - Validation

	/// Save Story in the Article menu, which reads Remove from Saved for a saved story; Saved in the
	/// Save menu, which is checked instead.
	func validateToggleStorySaved(_ item: NSValidatedUserInterfaceItem) -> Bool {
		let story = storyForSaving
		let isSaved = story.map { SavedStories.shared.isSaved($0) } ?? false
		if let menuItem = item as? NSMenuItem {
			if menuItem.tag == StorySaveMenuTag.savedCheck {
				menuItem.state = isSaved ? .on : .off
			} else {
				menuItem.title = isSaved ? MacStoryListStrings.removeFromSavedTitle : StorySavingStrings.saveStoryTitle
			}
		}
		return story != nil
	}

	/// Checked while updates are on; enabled while the story is saved.
	func validateToggleStoryNotifiesOfUpdates(_ item: NSValidatedUserInterfaceItem) -> Bool {
		guard let story = storyForSaving, SavedStories.shared.isSaved(story) else {
			(item as? NSMenuItem)?.state = .off
			return false
		}
		(item as? NSMenuItem)?.state = SavedStories.shared.notifiesOfUpdates(story) ? .on : .off
		return true
	}

	/// Star This Article, or Unstar This Article when the article showing is starred.
	func validateToggleStarOfArticleShowing(_ item: NSValidatedUserInterfaceItem) -> Bool {
		let status = storyListTimelineViewController?.markStarredCommandStatus() ?? .canDoNothing
		let isUnstarring: Bool
		let isEnabled: Bool
		switch status {
		case .canMark:
			isUnstarring = false
			isEnabled = true
		case .canUnmark:
			isUnstarring = true
			isEnabled = true
		case .canDoNothing:
			isUnstarring = false
			isEnabled = false
		}
		(item as? NSMenuItem)?.title = isUnstarring ? StorySavingStrings.unstarThisArticleTitle : StorySavingStrings.starThisArticleTitle
		return isEnabled
	}

	/// The toolbar item as Save, for `story`.
	func configureSaveToolbarItem(_ item: NSValidatedUserInterfaceItem, story: Story) {
		guard let toolbarItem = item as? NSToolbarItem else {
			return
		}
		let isSaved = SavedStories.shared.isSaved(story)
		toolbarItem.toolTip = isSaved ? MacStoryListStrings.removeFromSavedTitle : StorySavingStrings.saveStoryTitle
		toolbarItem.label = StorySavingStrings.saveTitle
		if toolbarItem.menuFormRepresentation?.submenu == nil {
			// Text Only mode and the overflow menu show the Save menu.
			let menuFormItem = NSMenuItem(title: StorySavingStrings.saveTitle, action: nil, keyEquivalent: "")
			menuFormItem.submenu = Self.makeStorySaveMenu()
			toolbarItem.menuFormRepresentation = menuFormItem
		}
		guard let button = toolbarItem.view as? StarOrSaveToolbarButton else {
			return
		}
		let symbolName = isSaved ? StorySavingStrings.savedSymbolName : StorySavingStrings.saveSymbolName
		button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
		button.holdMenuProvider = {
			MainWindowController.makeStorySaveMenu()
		}
		button.setAccessibilityLabel(StorySavingStrings.saveStoryTitle)
		button.setAccessibilityValue(isSaved ? StorySavingStrings.savedTitle : StorySavingStrings.notSavedTitle)
	}

	/// The toolbar item is Star again. The caller's star validation sets its image, label and tooltip.
	func configureStarToolbarItem(_ item: NSValidatedUserInterfaceItem) {
		guard let toolbarItem = item as? NSToolbarItem else {
			return
		}
		if toolbarItem.menuFormRepresentation?.submenu != nil {
			let title = NSLocalizedString("Star", comment: "Star")
			toolbarItem.menuFormRepresentation = NSMenuItem(title: title, action: #selector(toolbarStarOrSave(_:)), keyEquivalent: "")
		}
		guard let button = toolbarItem.view as? StarOrSaveToolbarButton else {
			return
		}
		button.holdMenuProvider = nil
		button.setAccessibilityLabel(nil)
		button.setAccessibilityValue(nil)
	}

	/// The Star toolbar item, with the button that can hold the Save menu.
	func buildStarOrSaveToolbarItem() -> NSToolbarItem {
		let title = NSLocalizedString("Star", comment: "Star")
		let toolbarItem = RSToolbarItem(itemIdentifier: .markStar)
		toolbarItem.autovalidates = true

		let button = StarOrSaveToolbarButton()
		button.bezelStyle = .texturedRounded
		button.image = Assets.Images.starOpen
		button.imageScaling = .scaleProportionallyDown
		button.action = #selector(toolbarStarOrSave(_:))

		toolbarItem.view = button
		toolbarItem.toolTip = title
		toolbarItem.label = title
		toolbarItem.menuFormRepresentation = NSMenuItem(title: title, action: #selector(toolbarStarOrSave(_:)), keyEquivalent: "")
		return toolbarItem
	}
}

enum StorySaveMenuTag {
	/// The Save menu's Saved item, which is checked; the Article menu's Save Story changes its title instead.
	static let savedCheck = 1
}

// MARK: - StarOrSaveToolbarButton

/// The Star toolbar item's button. While it has a menu to offer (it is Save), holding it down or a
/// secondary click opens the menu; a click is a click.
final class StarOrSaveToolbarButton: NSButton {

	/// Makes the menu. Nil while the button is Star.
	var holdMenuProvider: (() -> NSMenu?)?

	private static let holdDelay: TimeInterval = 0.4

	override func mouseDown(with event: NSEvent) {
		guard isEnabled, holdMenuProvider != nil, let window else {
			super.mouseDown(with: event)
			return
		}
		highlight(true)
		var isInside = true
		var holdDeadline: Date? = Date(timeIntervalSinceNow: Self.holdDelay)
		while true {
			guard let nextEvent = window.nextEvent(matching: [.leftMouseUp, .leftMouseDragged], until: holdDeadline ?? Date.distantFuture, inMode: .eventTracking, dequeue: true) else {
				// Held long enough.
				highlight(false)
				showHoldMenu()
				return
			}
			isInside = bounds.contains(convert(nextEvent.locationInWindow, from: nil))
			if nextEvent.type == .leftMouseUp {
				highlight(false)
				if isInside {
					sendAction(action, to: target)
				}
				return
			}
			highlight(isInside)
			if !isInside {
				// Dragged away: no menu, and no click unless the mouse comes back.
				holdDeadline = nil
			}
		}
	}

	override func menu(for event: NSEvent) -> NSMenu? {
		holdMenuProvider?() ?? super.menu(for: event)
	}

	override func accessibilityPerformShowMenu() -> Bool {
		guard holdMenuProvider != nil else {
			return super.accessibilityPerformShowMenu()
		}
		showHoldMenu()
		return true
	}

	private func showHoldMenu() {
		guard let menu = holdMenuProvider?() else {
			return
		}
		let origin = NSPoint(x: 0.0, y: isFlipped ? bounds.maxY + 4.0 : bounds.minY - 4.0)
		menu.popUp(positioning: nil, at: origin, in: self)
	}
}
