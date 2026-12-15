//
//  KeyboardManager.swift
//  NetNewsWire-iOS
//
//  Created by Maurice Parker on 9/4/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit

enum KeyboardType: String, Sendable {
	case global = "GlobalKeyboardShortcuts"
	case sidebar = "SidebarKeyboardShortcuts"
	case timeline = "TimelineKeyboardShortcuts"
	case detail = "DetailKeyboardShortcuts"
}

@MainActor final class KeyboardManager {

	private(set) var _keyCommands: [UIKeyCommand]
	var keyCommands: [UIKeyCommand] {
		guard !UIResponder.isFirstResponderTextField else { return [UIKeyCommand]() }
		let hiddenActions = KeyboardManager.hiddenGoToActions()
		guard !hiddenActions.isEmpty else {
			return _keyCommands
		}
		return _keyCommands.filter { keyCommand in
			!hiddenActions.contains { $0 == keyCommand.action }
		}
	}

	/// Wireloom: Go To a smart feed is unavailable while that smart feed is hidden in Settings, as on the Mac.
	private static func hiddenGoToActions() -> [Selector] {
		let smartFeeds = SmartFeedsController.shared
		var hiddenActions = [Selector]()
		if !smartFeeds.isShown(smartFeeds.storiesFeed) {
			hiddenActions.append(NSSelectorFromString("goToStories:"))
		}
		if !smartFeeds.isShown(smartFeeds.coverageGapsFeed) {
			hiddenActions.append(NSSelectorFromString("goToCoverageGaps:"))
		}
		if !smartFeeds.isShown(smartFeeds.starredFeed) {
			hiddenActions.append(NSSelectorFromString("goToStarred:"))
		}
		if !smartFeeds.isShown(smartFeeds.todayFeed) {
			hiddenActions.append(NSSelectorFromString("goToToday:"))
		}
		if !smartFeeds.isShown(smartFeeds.unreadFeed) {
			hiddenActions.append(NSSelectorFromString("goToAllUnread:"))
		}
		return hiddenActions
	}

	init(type: KeyboardType) {
		_keyCommands = KeyboardManager.globalAuxilaryKeyCommands()

		switch type {
		case .sidebar:
			_keyCommands.append(contentsOf: KeyboardManager.hardcodeFeedKeyCommands())
		case .timeline:
			_keyCommands.append(contentsOf: KeyboardManager.hardcodeArticleKeyCommands())
		case .detail:
			_keyCommands.append(contentsOf: KeyboardManager.hardcodeArticleKeyCommands())
			_keyCommands.append(contentsOf: KeyboardManager.hardcodeDetailKeyCommands())
		default:
			break
		}

		let globalFile = Bundle.main.path(forResource: KeyboardType.global.rawValue, ofType: "plist")!
		let globalEntries = NSArray(contentsOfFile: globalFile)! as! [[String: Any]]
		let globalCommands = globalEntries.compactMap { KeyboardManager.createKeyCommand(keyEntry: $0) }
		_keyCommands.append(contentsOf: globalCommands)

		let specificFile = Bundle.main.path(forResource: type.rawValue, ofType: "plist")!
		let specificEntries = NSArray(contentsOfFile: specificFile)! as! [[String: Any]]
		_keyCommands.append(contentsOf: specificEntries.compactMap { KeyboardManager.createKeyCommand(keyEntry: $0) })
	}

	static func createKeyCommand(title: String, action: String, input: String, modifiers: UIKeyModifierFlags) -> UIKeyCommand {
		let selector = NSSelectorFromString(action)
		let keyCommand = UIKeyCommand(title: title, image: nil, action: selector, input: input, modifierFlags: modifiers, propertyList: nil, alternates: [], discoverabilityTitle: nil, attributes: [], state: .on)
		keyCommand.wantsPriorityOverSystemBehavior = true
		return keyCommand
	}
}

private extension KeyboardManager {

	static func createKeyCommand(keyEntry: [String: Any]) -> UIKeyCommand? {
		guard let input = createKeyCommandInput(keyEntry: keyEntry) else { return nil }
		let modifiers = createKeyModifierFlags(keyEntry: keyEntry)
		let action = keyEntry["action"] as! String

		if let title = keyEntry["title"] as? String {
			return KeyboardManager.createKeyCommand(title: title, action: action, input: input, modifiers: modifiers)
		} else {
			let keyCommand = UIKeyCommand(input: input, modifierFlags: modifiers, action: NSSelectorFromString(action))
			keyCommand.wantsPriorityOverSystemBehavior = true
			return keyCommand
		}
	}

	static func createKeyCommandInput(keyEntry: [String: Any]) -> String? {
		guard let key = keyEntry["key"] as? String else {
			return nil
		}

		switch key {
		case "[space]":
			return "\u{0020}"
		case "[uparrow]":
			return UIKeyCommand.inputUpArrow
		case "[downarrow]":
			return UIKeyCommand.inputDownArrow
		case "[leftarrow]":
			return UIKeyCommand.inputLeftArrow
		case "[rightarrow]":
			return UIKeyCommand.inputRightArrow
		case "[return]":
			return "\r"
		case "[enter]":
			return nil
		case "[delete]":
			return "\u{8}"
		case "[deletefunction]":
			return nil
		case "[tab]":
			return "\t"
		default:
			return key
		}
	}

	static func createKeyModifierFlags(keyEntry: [String: Any]) -> UIKeyModifierFlags {
		var flags = UIKeyModifierFlags()

		if keyEntry["shiftModifier"] as? Bool ?? false {
			flags.insert(.shift)
		}

		if keyEntry["optionModifier"] as? Bool ?? false {
			flags.insert(.alternate)
		}

		if keyEntry["commandModifier"] as? Bool ?? false {
			flags.insert(.command)
		}

		if keyEntry["controlModifier"] as? Bool ?? false {
			flags.insert(.control)
		}

		return flags
	}

	static func globalAuxilaryKeyCommands() -> [UIKeyCommand] {
		var keys = [UIKeyCommand]()

		let addNewFeedTitle = NSLocalizedString("New Feed", comment: "Command")
		keys.append(KeyboardManager.createKeyCommand(title: addNewFeedTitle, action: "addNewFeed:", input: "n", modifiers: [.command]))

		let addNewFolderTitle = NSLocalizedString("New Folder", comment: "Command")
		keys.append(KeyboardManager.createKeyCommand(title: addNewFolderTitle, action: "addNewFolder:", input: "n", modifiers: [.command, .shift]))

		let refreshTitle = NSLocalizedString("Refresh", comment: "Refresh")
		keys.append(KeyboardManager.createKeyCommand(title: refreshTitle, action: "refresh:", input: "r", modifiers: [.command]))

		let nextUnreadTitle = NSLocalizedString("Next Unread", comment: "Next Unread")
		keys.append(KeyboardManager.createKeyCommand(title: nextUnreadTitle, action: "nextUnread:", input: "/", modifiers: [.command]))

		// Wireloom: as the Mac’s Go menu, ⌘1 Stories, ⌘2 Coverage Gaps, ⌘3 Starred, ⌘4 Today, ⌘5 All Unread.
		// In the tab layout these (and ⌘6 Feeds) belong to MainTabBarController, so they work in every tab.
		// `keyCommands` leaves out the ones whose smart feed is hidden.
		if SceneRouter.isClassicLayout {
			let smartFeeds = SmartFeedsController.shared
			keys.append(KeyboardManager.createKeyCommand(title: smartFeeds.storiesFeed.nameForDisplay, action: "goToStories:", input: "1", modifiers: [.command]))
			keys.append(KeyboardManager.createKeyCommand(title: smartFeeds.coverageGapsFeed.nameForDisplay, action: "goToCoverageGaps:", input: "2", modifiers: [.command]))

			let goToStarredTitle = NSLocalizedString("Go To Starred", comment: "Go To Starred")
			keys.append(KeyboardManager.createKeyCommand(title: goToStarredTitle, action: "goToStarred:", input: "3", modifiers: [.command]))

			let goToTodayTitle = NSLocalizedString("Go To Today", comment: "Go To Today")
			keys.append(KeyboardManager.createKeyCommand(title: goToTodayTitle, action: "goToToday:", input: "4", modifiers: [.command]))

			let goToAllUnreadTitle = NSLocalizedString("Go To All Unread", comment: "Go To All Unread")
			keys.append(KeyboardManager.createKeyCommand(title: goToAllUnreadTitle, action: "goToAllUnread:", input: "5", modifiers: [.command]))
		}

		let gotoSettings = NSLocalizedString("Go To Settings", comment: "Go To Settings")
			keys.append(KeyboardManager.createKeyCommand(title: gotoSettings, action: "goToSettings:", input: ",", modifiers: [.command]))

		let articleSearchTitle = NSLocalizedString("Article Search", comment: "Article Search")
		keys.append(KeyboardManager.createKeyCommand(title: articleSearchTitle, action: "articleSearch:", input: "f", modifiers: [.command, .alternate]))

		let markAllAsReadTitle = NSLocalizedString("Mark All as Read", comment: "Command")
		keys.append(KeyboardManager.createKeyCommand(title: markAllAsReadTitle, action: "markAllAsRead:", input: "k", modifiers: [.command]))

		let cleanUp = NSLocalizedString("Clean Up", comment: "Clean Up button")
		keys.append(KeyboardManager.createKeyCommand(title: cleanUp, action: "cleanUp:", input: "'", modifiers: [.command]))

		let toggleReadFeedsFilter = NSLocalizedString("Toggle Read Feeds Filter", comment: "Toggle Read Feeds Filter")
		keys.append(KeyboardManager.createKeyCommand(title: toggleReadFeedsFilter, action: "toggleReadFeedsFilter:", input: "f", modifiers: [.command, .shift]))

		let toggleReadArticlesFilter = NSLocalizedString("Toggle Read Articles Filter", comment: "Toggle Read Articles Filter")
		keys.append(KeyboardManager.createKeyCommand(title: toggleReadArticlesFilter, action: "toggleReadArticlesFilter:", input: "h", modifiers: [.command, .shift]))

		let toggleReaderView = NSLocalizedString("Toggle Reader View", comment: "Toggle Reader View")
		keys.append(KeyboardManager.createKeyCommand(title: toggleReaderView, action: "toggleReaderView:", input: "r", modifiers: [.command, .shift]))

		// Wireloom: the AI Summary commands. They do nothing while summaries are Disabled.
		keys.append(KeyboardManager.createKeyCommand(title: StorySummaryStrings.summarizeArticleTitle, action: "summarizeArticle:", input: "y", modifiers: [.command]))
		keys.append(KeyboardManager.createKeyCommand(title: StorySummaryStrings.summarizeStoryTitle, action: "summarizeStory:", input: "y", modifiers: [.command, .shift]))

		return keys
	}

	static func hardcodeFeedKeyCommands() -> [UIKeyCommand] {
		var keys = [UIKeyCommand]()

		let nextUpTitle = NSLocalizedString("Select Next Up", comment: "Select Next Up")
		keys.append(KeyboardManager.createKeyCommand(title: nextUpTitle, action: "selectNextUp:", input: UIKeyCommand.inputUpArrow, modifiers: []))

		let nextDownTitle = NSLocalizedString("Select Next Down", comment: "Select Next Down")
		keys.append(KeyboardManager.createKeyCommand(title: nextDownTitle, action: "selectNextDown:", input: UIKeyCommand.inputDownArrow, modifiers: []))

		let getFeedInfo = NSLocalizedString("Get Feed Info", comment: "Get Feed Info")
		keys.append(KeyboardManager.createKeyCommand(title: getFeedInfo, action: "showFeedInspector:", input: "i", modifiers: .command))

		return keys
	}

	static func hardcodeArticleKeyCommands() -> [UIKeyCommand] {
		var keys = [UIKeyCommand]()

		let openInBrowserTitle = NSLocalizedString("Open In Browser", comment: "Open In Browser")
		keys.append(KeyboardManager.createKeyCommand(title: openInBrowserTitle, action: "openInBrowser:", input: UIKeyCommand.inputRightArrow, modifiers: [.command]))

		let toggleReadTitle = NSLocalizedString("Toggle Read Status", comment: "Toggle Read Status")
		keys.append(KeyboardManager.createKeyCommand(title: toggleReadTitle, action: "toggleRead:", input: "u", modifiers: [.command, .shift]))

		let markAboveAsReadTitle = NSLocalizedString("Mark Above as Read", comment: "Command")
		keys.append(KeyboardManager.createKeyCommand(title: markAboveAsReadTitle, action: "markAboveAsRead:", input: "k", modifiers: [.command, .control]))

		let markBelowAsReadTitle = NSLocalizedString("Mark Below as Read", comment: "Command")
		keys.append(KeyboardManager.createKeyCommand(title: markBelowAsReadTitle, action: "markBelowAsRead:", input: "k", modifiers: [.command, .shift]))

		let toggleStarredTitle = NSLocalizedString("Toggle Starred Status", comment: "Toggle Starred Status")
		keys.append(KeyboardManager.createKeyCommand(title: toggleStarredTitle, action: "toggleStarred:", input: "l", modifiers: [.command, .shift]))

		let getFeedInfo = NSLocalizedString("Get Feed Info", comment: "Get Feed Info")
		keys.append(KeyboardManager.createKeyCommand(title: getFeedInfo, action: "showFeedInspector:", input: "i", modifiers: .command))

		let toggleSidebar = NSLocalizedString("Toggle Sidebar", comment: "Toggle Sidebar")
		keys.append(KeyboardManager.createKeyCommand(title: toggleSidebar, action: "toggleSidebar:", input: "s", modifiers: [.command, .control]))

		return keys
	}

	static func hardcodeDetailKeyCommands() -> [UIKeyCommand] {
		var keys = [UIKeyCommand]()

		let scrollDownTitle = NSLocalizedString("Scroll Down", comment: "Scroll Down")
		keys.append(KeyboardManager.createKeyCommand(title: scrollDownTitle, action: "scrollLineDown:", input: UIKeyCommand.inputDownArrow, modifiers: []))

		let scrollUpTitle = NSLocalizedString("Scroll Up", comment: "Scroll Up")
		keys.append(KeyboardManager.createKeyCommand(title: scrollUpTitle, action: "scrollLineUp:", input: UIKeyCommand.inputUpArrow, modifiers: []))

		return keys
	}

}
