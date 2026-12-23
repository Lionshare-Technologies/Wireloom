//
//  TopicStrings.swift
//  Wireloom
//
//  Every word the Topics screens and the Topics block on an article show
//  (Technotes/Wireloom11Design.md, section 5). Typographic quotes and
//  apostrophes as in the rest of the app.
//

import Foundation
import StoryKit

enum TopicStrings {

	// MARK: - Topics screen

	static var title: String {
		NSLocalizedString("Topics", comment: "Topics: the title of the screen that lists topics, and the heading of the topics under an article")
	}

	static var myTopicsHeader: String {
		NSLocalizedString("My Topics", comment: "Topics: header of the section with the reader’s own topics")
	}

	static var wireloomTopicsHeader: String {
		NSLocalizedString("Wireloom Topics", comment: "Topics: header of the section with the topics that come with the app")
	}

	static var newTopic: String {
		NSLocalizedString("New Topic", comment: "Topics: the row that makes a new topic, and the title of the editor for a new topic")
	}

	static var done: String {
		NSLocalizedString("Done", comment: "Done")
	}

	static var noStoriesNow: String {
		NSLocalizedString("No stories now", comment: "Topics: shown for a topic that no current story has")
	}

	/// "3 stories".
	static func storyCount(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 story", comment: "Topics: the number of current stories with a topic, when there is one")
		}
		let format = NSLocalizedString("%lld stories", comment: "Topics: the number of current stories with a topic, such as “3 stories”")
		return String.localizedStringWithFormat(format, count)
	}

	/// "5 keywords".
	static func keywordCount(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 keyword", comment: "Topics: the number of keywords of a topic, when there is one")
		}
		let format = NSLocalizedString("%lld keywords", comment: "Topics: the number of keywords of a topic, such as “5 keywords”")
		return String.localizedStringWithFormat(format, count)
	}

	/// "3 stories", or "No stories now" for none.
	static func storiesText(_ count: Int) -> String {
		count > 0 ? storyCount(count) : noStoriesNow
	}

	/// "5 keywords · 3 stories".
	static func customTopicDetail(keywordCount: Int, storyCount: Int) -> String {
		let format = NSLocalizedString("%1$@ · %2$@", comment: "Topics: under one of the reader’s topics, its number of keywords and its number of stories, such as “5 keywords · 3 stories”")
		return String.localizedStringWithFormat(format, self.keywordCount(keywordCount), storiesText(storyCount))
	}

	/// VoiceOver: "Follow Economy".
	static func followAccessibilityLabel(_ name: String) -> String {
		let format = NSLocalizedString("Follow %@", comment: "Topics: accessibility label of the button that follows a topic; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	/// VoiceOver: "Unfollow Economy".
	static func unfollowAccessibilityLabel(_ name: String) -> String {
		let format = NSLocalizedString("Unfollow %@", comment: "Topics: accessibility label of the button that stops following a topic; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	// MARK: - Deleting

	/// "Delete “Harbor Barrier”?"
	static func deleteConfirmationTitle(_ name: String) -> String {
		let format = NSLocalizedString("Delete “%@”?", comment: "Topics: title of the confirmation before deleting one of the reader’s topics; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	static var deleteTopic: String {
		NSLocalizedString("Delete Topic", comment: "Topics: the button that deletes one of the reader’s topics, and the confirmation’s button")
	}

	static var delete: String {
		NSLocalizedString("Delete", comment: "Topics: the swipe action that deletes one of the reader’s topics")
	}

	static var cancel: String {
		NSLocalizedString("Cancel", comment: "Cancel")
	}

	// MARK: - A Wireloom topic

	static var follow: String {
		NSLocalizedString("Follow", comment: "Topics: the switch that follows a topic")
	}

	static var keywordsHeader: String {
		NSLocalizedString("Keywords", comment: "Topics: header of a topic’s keywords")
	}

	/// "28 more": the chip that shows the rest of the keywords.
	static func moreKeywords(_ count: Int) -> String {
		let format = NSLocalizedString("%lld more", comment: "Topics: the chip after a Wireloom topic’s first keywords that shows the rest, such as “28 more”")
		return String.localizedStringWithFormat(format, count)
	}

	static var moreKeywordsAccessibilityHint: String {
		NSLocalizedString("Shows every keyword", comment: "Topics: accessibility hint of the chip that shows the rest of a topic’s keywords")
	}

	static func builtInFooter(minimumMatches: Int) -> String {
		let format = NSLocalizedString("An article gets this topic when it mentions at least %lld of these. Wireloom manages this topic, so its keywords cannot be changed.", comment: "Topics: under a Wireloom topic’s keywords; %lld is how many keywords an article must mention")
		return String.localizedStringWithFormat(format, minimumMatches)
	}

	static var duplicateToMyTopics: String {
		NSLocalizedString("Duplicate to My Topics", comment: "Topics: the button on a Wireloom topic that makes an editable copy")
	}

	/// "Economy Copy".
	static func copyName(_ name: String) -> String {
		let format = NSLocalizedString("%@ Copy", comment: "Topics: the name of a copy of a topic; %@ is the name of the topic copied")
		return String.localizedStringWithFormat(format, name)
	}

	static var storiesNowHeader: String {
		NSLocalizedString("Stories Now", comment: "Topics: header of the current stories that have a topic")
	}

	// MARK: - Notifications for a topic

	/// The row on a topic's page and in the editor, and the title of the bell's menu.
	static var notifications: String {
		NSLocalizedString("Notifications", comment: "Topics: the setting for which stories in a followed topic notify the reader")
	}

	/// "None", "Big Stories", "All Stories".
	static func notificationLevelName(_ level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			NSLocalizedString("None", comment: "Topics: the notification setting of a followed topic that never notifies")
		case .bigStories:
			NSLocalizedString("Big Stories", comment: "Topics: the notification setting of a followed topic that notifies about its big stories")
		case .allStories:
			NSLocalizedString("All Stories", comment: "Topics: the notification setting of a followed topic that notifies about every story")
		}
	}

	/// The bell for a setting: crossed, plain, ringing.
	static func notificationLevelSymbolName(_ level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			"bell.slash"
		case .bigStories:
			"bell"
		case .allStories:
			"bell.and.waves.left.and.right"
		}
	}

	/// Under the Notifications row of a followed topic.
	static func notificationLevelFooter(_ level: TopicNotificationLevel) -> String {
		switch level {
		case .none:
			NSLocalizedString("This topic is only in the Followed Topics filter.", comment: "Topics: under the Notifications setting of a followed topic set to None")
		case .bigStories:
			NSLocalizedString("Notifies you when a story in this topic is covered by at least half of your sources.", comment: "Topics: under the Notifications setting of a followed topic set to Big Stories")
		case .allStories:
			NSLocalizedString("Notifies you about every story in this topic that three of your sources are covering.", comment: "Topics: under the Notifications setting of a followed topic set to All Stories")
		}
	}

	/// VoiceOver: "Notifications for Economy". The setting is the value.
	static func notificationsAccessibilityLabel(_ name: String) -> String {
		let format = NSLocalizedString("Notifications for %@", comment: "Topics: accessibility label of a followed topic’s bell, which chooses its notification setting; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	// MARK: - Editor

	static var editTopic: String {
		NSLocalizedString("Edit Topic", comment: "Topics: the title of the editor for one of the reader’s topics")
	}

	static var save: String {
		NSLocalizedString("Save", comment: "Topics: the editor’s button that saves the topic")
	}

	static var nameHeader: String {
		NSLocalizedString("Name", comment: "Topics: header of the topic’s name in the editor, and the name field’s placeholder")
	}

	static var addKeywordPlaceholder: String {
		NSLocalizedString("Add a keyword or phrase", comment: "Topics: placeholder of the field that adds a keyword in the editor")
	}

	static var keywordsFooter: String {
		NSLocalizedString("Words and phrases, one at a time. Accents are ignored, and so are capitals unless the keyword is short and all capitals, like US.", comment: "Topics: under the keywords in the editor")
	}

	/// VoiceOver: "Remove storm surge".
	static func removeKeywordAccessibilityLabel(_ keyword: String) -> String {
		let format = NSLocalizedString("Remove %@", comment: "Topics: accessibility label of the control that removes a keyword in the editor; %@ is the keyword")
		return String.localizedStringWithFormat(format, keyword)
	}

	static var mustMentionTitle: String {
		NSLocalizedString("An Article Must Mention", comment: "Topics: the editor’s setting for how many keywords an article must mention")
	}

	/// "Any keyword", "At least 2 keywords", "At least 3 keywords".
	static func mustMentionOption(_ minimumMatches: Int) -> String {
		if minimumMatches <= 1 {
			return NSLocalizedString("Any keyword", comment: "Topics: an article gets the topic when it mentions any one keyword")
		}
		let format = NSLocalizedString("At least %lld keywords", comment: "Topics: an article gets the topic when it mentions this many keywords, such as “At least 2 keywords”")
		return String.localizedStringWithFormat(format, minimumMatches)
	}

	/// "Matches 3 current stories."
	static func matchesCurrentStories(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Matches 1 current story.", comment: "Topics: under the editor’s setting, how many current stories the topic being edited would match, when it is one")
		}
		let format = NSLocalizedString("Matches %lld current stories.", comment: "Topics: under the editor’s setting, how many current stories the topic being edited would match, such as “Matches 3 current stories.”")
		return String.localizedStringWithFormat(format, count)
	}

	static var countingMatchesAccessibilityLabel: String {
		NSLocalizedString("Counting matching stories", comment: "Topics: accessibility label of the progress indicator shown while matching stories are counted")
	}

	static var discardChangesTitle: String {
		NSLocalizedString("Discard Changes?", comment: "Topics: title of the confirmation before closing the editor with unsaved changes")
	}

	static var discardChanges: String {
		NSLocalizedString("Discard Changes", comment: "Topics: the confirmation’s button that closes the editor without saving")
	}

	static var keepEditing: String {
		NSLocalizedString("Keep Editing", comment: "Topics: the confirmation’s button that goes back to the editor")
	}

	// MARK: - The Mac's Settings pane

	static var selectTopic: String {
		NSLocalizedString("Select a topic", comment: "Topics, Mac Settings: shown at the right while no topic is selected in the list")
	}

	static var revert: String {
		NSLocalizedString("Revert", comment: "Topics, Mac Settings: the button that puts back the topic as it was last saved")
	}

	static var deleteTopicEllipsis: String {
		NSLocalizedString("Delete Topic…", comment: "Topics, Mac Settings: the button that deletes one of the reader’s topics, after asking")
	}

	/// "Save changes to “Harbor Barrier”?"
	static func unsavedChangesTitle(_ name: String) -> String {
		let format = NSLocalizedString("Save changes to “%@”?", comment: "Topics, Mac Settings: title of the alert shown when leaving a topic with unsaved changes; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}

	static var unsavedChangesMessage: String {
		NSLocalizedString("Your changes will be lost if you don’t save them.", comment: "Topics, Mac Settings: text of the alert shown when leaving a topic with unsaved changes")
	}

	static var addKeyword: String {
		NSLocalizedString("Add Keyword", comment: "Topics, Mac Settings: accessibility label and tooltip of the button that adds the keyword typed in the field")
	}

	static var removeKeyword: String {
		NSLocalizedString("Remove Keyword", comment: "Topics, Mac Settings: accessibility label and tooltip of the button that removes the selected keywords")
	}

	static var searchTopics: String {
		NSLocalizedString("Search topics", comment: "Topics, Mac Settings: accessibility label of the search field above the list of topics")
	}

	// MARK: - On an article

	/// VoiceOver, for a followed topic's chip under an article: "Climate, followed".
	static func followedChipAccessibilityLabel(_ name: String) -> String {
		let format = NSLocalizedString("%@, followed", comment: "Article view, Topics: accessibility label of a followed topic; %@ is the topic’s name")
		return String.localizedStringWithFormat(format, name)
	}
}
