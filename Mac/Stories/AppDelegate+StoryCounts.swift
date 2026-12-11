//
//  AppDelegate+StoryCounts.swift
//  Wireloom
//
//  A Debug menu item that reports what the story pipeline holds.
//

import AppKit

extension AppDelegate {

	/// Adds Show Story Counts to the end of the Debug menu.
	func addStoryCountsDebugMenuItem() {
		guard let debugMenu = debugMenuItem?.submenu else {
			return
		}
		let item = NSMenuItem(title: "Show Story Counts", action: #selector(showStoryCounts(_:)), keyEquivalent: "")
		item.target = self
		debugMenu.addItem(item)
	}

	@IBAction func showStoryCounts(_ sender: Any?) {
		let counts = StoryCoordinator.shared.counts()
		let alert = NSAlert()
		alert.messageText = "Story Counts"
		alert.informativeText = """
		Stories: \(counts.storyCount)
		Multi-source stories: \(counts.multiSourceStoryCount)
		Coverage gaps: \(counts.coverageGapCount)
		Articles tracked: \(counts.articleCount)
		Labelled sources: \(counts.labelledSourceCount)
		"""
		alert.runModal()
	}
}
