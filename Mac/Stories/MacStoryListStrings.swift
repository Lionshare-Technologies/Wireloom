//
//  MacStoryListStrings.swift
//  Wireloom
//
//  The Mac main window's words for the 1.2 reading model
//  (Technotes/Wireloom12Design.md 6): the sidebar dot, the marks on a story
//  row, the filter menu, the Notifications item, and Save. Words the Mac
//  shares with iPhone and iPad are in StoryListFilterStrings.swift.
//  Typographic apostrophes and ellipses as in the rest of the app.
//

import Foundation

enum MacStoryListStrings {

	// MARK: - Sidebar and rows

	/// The Stories and Coverage Gaps sidebar rows, for VoiceOver, while they show their dot.
	static var newStoriesAccessibilityValue: String {
		NSLocalizedString("New stories", comment: "VoiceOver, sidebar: Stories or Coverage Gaps has stories that are new since the reader last looked")
	}

	/// The leading dot of a story row, for VoiceOver.
	static var newStoryAccessibilityLabel: String {
		NSLocalizedString("New", comment: "VoiceOver, Stories and Coverage Gaps lists: the story is new since the reader's last visit")
	}

	/// The tag on a saved story that gained a source since the reader last opened it. Shown in capitals.
	static var updatedTagTitle: String {
		NSLocalizedString("Updated", comment: "Stories and Coverage Gaps lists: tag on a saved story that has a new source")
	}

	// MARK: - Filter

	static var filterToolTip: String {
		NSLocalizedString("Filter Stories", comment: "Toolbar: the filter item's tooltip while Stories or Coverage Gaps is showing")
	}

	static var hideOpenedTitle: String {
		NSLocalizedString("Hide Opened", comment: "Stories and Coverage Gaps list filter: only stories the reader has not opened")
	}

	static var savedFilterTitle: String {
		NSLocalizedString("Saved", comment: "Stories and Coverage Gaps list filter: only saved stories")
	}

	static var chooseTopicsMenuTitle: String {
		NSLocalizedString("Choose Topics…", comment: "Stories and Coverage Gaps list filter menu: opens Settings on Topics")
	}

	/// The View menu's submenu that holds the filter options.
	static var filterStoriesMenuTitle: String {
		NSLocalizedString("Filter Stories", comment: "View menu: the submenu with the Stories and Coverage Gaps list filter")
	}

	/// The Filtered-by bar, for VoiceOver.
	static var filteredByBarAccessibilityLabel: String {
		NSLocalizedString("Filter", comment: "VoiceOver: the bar above a filtered Stories or Coverage Gaps list")
	}

	// MARK: - Notifications

	static var notificationsTitle: String {
		NSLocalizedString("Notifications", comment: "Toolbar item and View menu command: shows the Notifications list")
	}

	static var unseenNotificationsAccessibilityValue: String {
		NSLocalizedString("Unseen notifications", comment: "VoiceOver, Notifications toolbar item: there are notifications the reader has not seen")
	}

	static var notificationSettingsTitle: String {
		NSLocalizedString("Notification Settings…", comment: "Notifications popover: opens Settings on Notifications")
	}

	// MARK: - Save

	/// The Save toolbar item's label.
	static var saveTitle: String {
		NSLocalizedString("Save", comment: "Article toolbar: the Save button, which saves the article’s story")
	}

	static var saveStoryTitle: String {
		NSLocalizedString("Save Story", comment: "Command: saves the story the article belongs to")
	}

	static var removeFromSavedTitle: String {
		NSLocalizedString("Remove from Saved", comment: "Command: the story is no longer saved")
	}

	/// The Save menu's first item, checked while the story is saved.
	static var savedTitle: String {
		NSLocalizedString("Saved", comment: "Saving a story: the story is saved")
	}

	static var notifyMeOfUpdatesTitle: String {
		NSLocalizedString("Notify Me of Updates", comment: "Saving a story: notify the reader when the saved story gains a source")
	}

	static var starThisArticleTitle: String {
		NSLocalizedString("Star This Article", comment: "Save button menu: stars only the article showing")
	}

	static var unstarThisArticleTitle: String {
		NSLocalizedString("Unstar This Article", comment: "Save button menu: removes the star from the article showing")
	}

	static var showSaveMenuAccessibilityActionName: String {
		NSLocalizedString("Show Save Menu", comment: "VoiceOver, Save toolbar item: the action that shows its menu")
	}
}
