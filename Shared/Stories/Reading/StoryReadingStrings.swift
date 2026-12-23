//
//  StoryReadingStrings.swift
//  Wireloom
//
//  The words of the reading model's screens (Technotes/Wireloom12Design.md
//  1 and 3): new stories, the line and the capsule in the Stories and
//  Coverage Gaps lists, saving a story, and the bell.
//  Typographic apostrophes as in the rest of the app.
//

import Foundation

enum StoryReadingStrings {

	// MARK: - Symbols

	static let savedSymbolName = "bookmark.fill"
	static let notSavedSymbolName = "bookmark"
	static let removeFromSavedSymbolName = "bookmark.slash"
	static let notificationsSymbolName = "bell"
	static let notificationsUnseenSymbolName = "bell.badge"
	static let newStoriesSymbolName = "arrow.up"

	// MARK: - New stories

	/// The line above the first story the reader had already seen. Shown in capitals.
	static var newSinceLastVisit: String {
		NSLocalizedString("New since your last visit", comment: "Stories and Coverage Gaps lists: the line between the stories that are new and the ones the reader saw on the last visit")
	}

	/// "1 new story"; "3 new stories".
	static func newStories(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 new story", comment: "Stories and Coverage Gaps lists: the button shown when one story arrived while the list is scrolled down; it scrolls to the top")
		}
		let format = NSLocalizedString("%lld new stories", comment: "Stories and Coverage Gaps lists: the button shown when stories arrived while the list is scrolled down, such as “3 new stories”; it scrolls to the top")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - Saving

	/// The swipe action on a story that is not saved.
	static var saveTitle: String {
		NSLocalizedString("Save", comment: "Stories and Coverage Gaps lists: swipe action that saves the story")
	}

	/// The swipe action on a saved story.
	static var unsaveTitle: String {
		NSLocalizedString("Unsave", comment: "Stories and Coverage Gaps lists: swipe action that removes the story from the saved stories")
	}

	static var saveStoryTitle: String {
		NSLocalizedString("Save Story", comment: "Command: saves the story")
	}

	static var removeFromSavedTitle: String {
		NSLocalizedString("Remove from Saved", comment: "Command: removes the story from the saved stories")
	}

	static var notifyMeOfUpdatesTitle: String {
		NSLocalizedString("Notify Me of Updates", comment: "Command, ticked while on: notifies the reader when a saved story gains a source")
	}

	/// The tag in the row of a saved story that gained a source. Shown in capitals.
	static var updatedTag: String {
		NSLocalizedString("Updated", comment: "Stories and Coverage Gaps lists: tag on a saved story that has gained a source since the reader last opened it")
	}

	// MARK: - Notifications

	/// The bell.
	static var notificationsTitle: String {
		NSLocalizedString("Notifications", comment: "The bell button, which opens the list of notifications")
	}

	/// The bell's value for VoiceOver: "3 unseen".
	static func unseenNotifications(_ count: Int) -> String {
		let format = NSLocalizedString("%lld unseen", comment: "VoiceOver, the Notifications button: how many notifications the reader has not seen, such as “3 unseen”")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - VoiceOver

	static var savedAnnouncement: String {
		NSLocalizedString("Saved", comment: "VoiceOver: the story was saved; also said of a saved story’s row")
	}

	static var removedFromSavedAnnouncement: String {
		NSLocalizedString("Removed from Saved", comment: "VoiceOver: the story was removed from the saved stories")
	}

	/// Said of a row whose story is new since the reader's last visit.
	static var newRowStatus: String {
		NSLocalizedString("New", comment: "VoiceOver, a story’s row: the story is new since the reader’s last visit")
	}

	/// Said of a row whose story is saved.
	static var savedRowStatus: String {
		savedAnnouncement
	}

	/// Said of a row whose saved story gained a source.
	static var updatedRowStatus: String {
		updatedTag
	}

	/// Said of a row whose story the reader has opened.
	static var openedRowStatus: String {
		NSLocalizedString("Opened", comment: "VoiceOver, a story’s row: the reader has opened the story")
	}
}
