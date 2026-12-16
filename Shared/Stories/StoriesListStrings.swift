//
//  StoriesListStrings.swift
//  Wireloom
//
//  Every word the Stories list shows in place of its rows, for both
//  platforms: the screen for a reader who follows fewer than two sources,
//  and the empty list. Also the words of the source menu above a story’s
//  article on iOS. Typographic apostrophes as in the rest of the app.
//

import Foundation

enum StoriesListStrings {

	/// The symbol on both screens: Stories' own, in outline.
	static let symbolName = "square.stack.3d.up"

	// MARK: - Fewer than two sources

	static var needsSourcesTitle: String {
		NSLocalizedString("Stories Needs at Least Two Sources", comment: "Stories list, shown in place of the list when the reader follows fewer than two feeds: title")
	}

	static var needsSourcesBody: String {
		NSLocalizedString("Stories groups articles from different sources that report the same event, so you can see who is covering it and how. To make a story, Wireloom needs the same event reported by at least 2 of your sources.", comment: "Stories list, shown in place of the list when the reader follows fewer than two feeds: paragraph")
	}

	/// The status sentence: how many sources the reader follows, which is none or one.
	static func needsSourcesStatus(feedCount: Int) -> String {
		if feedCount <= 0 {
			return NSLocalizedString("You don’t follow any sources yet.", comment: "Stories list, shown in place of the list when the reader follows fewer than two feeds: the reader follows no feeds")
		}
		return NSLocalizedString("You follow 1 source.", comment: "Stories list, shown in place of the list when the reader follows fewer than two feeds: the reader follows one feed")
	}

	static var browseSourcesTitle: String {
		NSLocalizedString("Browse Sources", comment: "Stories list, shown in place of the list when the reader follows fewer than two feeds: button that opens the list of known sources to subscribe to")
	}

	// MARK: - Empty list

	static var emptyTitle: String {
		NSLocalizedString("No Stories", comment: "Stories list: empty state title")
	}

	// MARK: - Source menu

	/// The title of the menu that lists a story’s sources.
	static var sourceMenuTitle: String {
		NSLocalizedString("Sources", comment: "Article view, source menu of a story: the menu’s title")
	}

	static var sourceMenuAccessibilityLabel: String {
		NSLocalizedString("Source", comment: "Article view, source menu of a story: accessibility label of the button, whose value is the name of the source being read")
	}

	static var sourceMenuAccessibilityHint: String {
		NSLocalizedString("Chooses which source to read", comment: "Article view, source menu of a story: accessibility hint of the button")
	}

	static var emptyMessage: String {
		NSLocalizedString("None of your sources have reported the same event recently. A story appears here when two or more of them do.", comment: "Stories list: empty state message")
	}
}
