//
//  TopicsPreferences.swift
//  Wireloom
//
//  Opens Settings on the Topics pane, from anywhere in the Mac app: a topic
//  under an article, and whatever else names a topic.
//

import AppKit

@MainActor enum TopicsPreferences {

	/// Shows the Settings window on the Topics pane. With a `topicID`, that
	/// topic is selected; with nil, or a topic that no longer exists, the
	/// selection stays as it was.
	static func show(topicID: String?) {
		appDelegate.showPreferences(nil)
		let preferencesWindowController = NSApplication.shared.windows.lazy.compactMap { $0.windowController as? PreferencesWindowController }.first
		preferencesWindowController?.showTopicsPane(topicID: topicID)
	}
}
