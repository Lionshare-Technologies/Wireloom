//
//  StorySavingStrings.swift
//  Wireloom
//
//  Every word of saving a story from the article
//  (Technotes/Wireloom12Design.md 3): the Save button, its menu, and the
//  message shown after saving. Typographic apostrophes as in the rest of
//  the app.
//

import Foundation

enum StorySavingStrings {

	// MARK: - Symbols

	static let saveSymbolName = "bookmark"
	static let savedSymbolName = "bookmark.fill"
	static let notifySymbolName = "bell"
	static let confirmedSymbolName = "checkmark"

	// MARK: - Save button

	/// The Save button’s short name, for the large content viewer.
	static var saveTitle: String {
		NSLocalizedString("Save", comment: "Article toolbar: the Save button, which saves the article’s story")
	}

	/// The Save button, for VoiceOver.
	static var saveStoryTitle: String {
		NSLocalizedString("Save Story", comment: "Article toolbar: the Save button’s accessibility label")
	}

	/// The menu item with a checkmark while the story is saved; also the Save button’s accessibility value.
	static var savedTitle: String {
		NSLocalizedString("Saved", comment: "Saving a story: the story is saved")
	}

	static var notSavedTitle: String {
		NSLocalizedString("Not saved", comment: "Saving a story: the Save button’s accessibility value while the story is not saved")
	}

	// MARK: - Menu and message

	static var notifyMeOfUpdatesTitle: String {
		NSLocalizedString("Notify Me of Updates", comment: "Saving a story: notify the reader when the saved story gains a source")
	}

	static var starThisArticleTitle: String {
		NSLocalizedString("Star This Article", comment: "Save button menu: stars only the article showing")
	}

	static var unstarThisArticleTitle: String {
		NSLocalizedString("Unstar This Article", comment: "Save button menu: removes the star from the article showing")
	}

	/// The message shown after saving a story from the article.
	static var storySavedMessage: String {
		NSLocalizedString("Story saved", comment: "Message after saving a story from the article")
	}

	/// The message once Notify Me of Updates was chosen in it.
	static var willNotifyOfUpdatesMessage: String {
		NSLocalizedString("You’ll be notified of updates", comment: "Message after choosing Notify Me of Updates for a saved story")
	}
}
