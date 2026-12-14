//
//  DefaultSmartFeedSelection.swift
//  Wireloom
//
//  Which smart feed is selected when nothing else is: at first launch, and
//  when the restored selection is a smart feed that is now hidden.
//

import Foundation

enum DefaultSmartFeedSelection {

	/// Stories when it is shown, else the first shown smart feed that lists
	/// articles, else none. Identifiers are the smart feeds’
	/// `SidebarItemIdentifier.smartFeed` strings; `shown` is in sidebar order.
	static func identifier(shown: [String], stories: String, notArticleLists: Set<String>) -> String? {
		if shown.contains(stories) {
			return stories
		}
		return shown.first { !notArticleLists.contains($0) }
	}
}
