//
//  TimelineViewController+StoryListVisits.swift
//  Wireloom
//
//  Tells the reading model (Technotes/ReadingModel.md) what the reader sees
//  of the Stories and Coverage Gaps lists on the Mac:
//
//  - A visit starts (`listDidAppear`) when the list is shown: its sidebar
//    row is selected, the list comes back from search results, or the app
//    becomes active again with the list showing.
//  - The list shows its top (`listDidShowTop`) while it is in the key
//    window of the active app, scrolled to the top.
//  - It leaves its top (`listDidLeaveTop`) when the reader scrolls away,
//    selects something else in the sidebar, or the window stops being key.
//
//  Also here: redrawing the rows when their marks change, opening a saved
//  story marks its update seen, and a row's contextual menu has Save Story
//  (or Remove from Saved) and Notify Me of Updates where other lists have
//  the star.
//

import AppKit
import Articles
import StoryKit

extension TimelineViewController {

	// MARK: - Visits

	/// Brings the reading model up to date with what the list shows. Called when the list changes,
	/// appears, scrolls, and when the window or the app gains or loses focus.
	func updateStoryListVisit() {
		if storyListVisitEndsOnActivation && NSApp.isActive {
			// Before anything is reported, so the new visit starts from where the last look ended.
			storyListVisitEndsOnActivation = false
			endStoryListVisit()
		}
		let kind = isStoryListOnScreen ? storyListKind : nil
		if kind != visitedStoryListKind {
			if let visitedStoryListKind, isStoryListAtTop {
				StoryListVisits.shared.listDidLeaveTop(visitedStoryListKind)
			}
			visitedStoryListKind = kind
			isStoryListAtTop = false
			if let kind {
				StoryListVisits.shared.listDidAppear(kind)
			}
		}
		guard let kind else {
			return
		}
		let isAtTop = isStoryListShowingTop
		guard isAtTop != isStoryListAtTop else {
			return
		}
		isStoryListAtTop = isAtTop
		if isAtTop {
			StoryListVisits.shared.listDidShowTop(kind)
		} else {
			StoryListVisits.shared.listDidLeaveTop(kind)
		}
	}

	/// The list left the window: its visit is over.
	func endStoryListVisit() {
		if let visitedStoryListKind, isStoryListAtTop {
			StoryListVisits.shared.listDidLeaveTop(visitedStoryListKind)
		}
		visitedStoryListKind = nil
		isStoryListAtTop = false
	}

	/// The window became or stopped being key.
	@objc func handleWindowKeyDidChangeForStoryList(_ notification: Notification) {
		guard isViewLoaded, (notification.object as? NSWindow) === view.window else {
			return
		}
		updateStoryListVisit()
	}

	/// Coming back to the app with the list showing is a new visit: the rows marked new are the
	/// stories that arrived since the reader last had the list in front of them.
	@objc func handleApplicationDidResignActiveForStoryList(_ notification: Notification) {
		storyListVisitEndsOnActivation = true
		updateStoryListVisit()
	}

	// MARK: - Rows

	/// New stories, saves or a saved story's update changed: the rows' marks may have.
	@objc func handleStoryRowMarksDidChange(_ notification: Notification) {
		guard isViewLoaded, isStoryList else {
			return
		}
		refreshVisibleRowsInPlace()
	}

	/// The reader opened a story row: a saved story's new sources are seen.
	func selectedStoryRowWasOpened() {
		let selectedRowArticles = selectedArticles
		guard selectedRowArticles.count == 1, let article = selectedRowArticles.first, let story = storyForRow(article) else {
			return
		}
		SavedStories.shared.markUpdateSeen(story)
	}

	// MARK: - Contextual Menu

	/// Save Story or Remove from Saved, then Notify Me of Updates (checked while on, dimmed until
	/// the story is saved), for one story row. Nothing for several rows.
	func storySaveMenuItems(for articles: [Article]) -> [NSMenuItem] {
		guard articles.count == 1, let article = articles.first, let story = storyForRow(article) else {
			return []
		}
		let savedStories = SavedStories.shared
		let isSaved = savedStories.isSaved(story)

		let saveTitle = isSaved ? MacStoryListStrings.removeFromSavedTitle : StorySavingStrings.saveStoryTitle
		let saveItem = NSMenuItem(title: saveTitle, action: #selector(toggleStorySavedFromContextualMenu(_:)), keyEquivalent: "")
		saveItem.representedObject = [article]
		saveItem.target = self

		// An item with no action is dimmed.
		let notifyItem = NSMenuItem(title: StorySavingStrings.notifyMeOfUpdatesTitle, action: isSaved ? #selector(toggleStoryNotifiesOfUpdatesFromContextualMenu(_:)) : nil, keyEquivalent: "")
		notifyItem.representedObject = [article]
		notifyItem.target = self
		notifyItem.state = isSaved && savedStories.notifiesOfUpdates(story) ? .on : .off
		return [saveItem, notifyItem]
	}

	@objc func toggleStorySavedFromContextualMenu(_ sender: Any?) {
		guard let story = storyFromContextualMenu(sender) else {
			return
		}
		let savedStories = SavedStories.shared
		savedStories.setSaved(!savedStories.isSaved(story), for: story)
	}

	@objc func toggleStoryNotifiesOfUpdatesFromContextualMenu(_ sender: Any?) {
		guard let story = storyFromContextualMenu(sender) else {
			return
		}
		let savedStories = SavedStories.shared
		savedStories.setNotifiesOfUpdates(!savedStories.notifiesOfUpdates(story), for: story)
	}
}

private extension TimelineViewController {

	func storyFromContextualMenu(_ sender: Any?) -> Story? {
		guard let article = ((sender as? NSMenuItem)?.representedObject as? [Article])?.first else {
			return nil
		}
		return storyForRow(article)
	}

	/// True while the story list is this window's list: loaded, in a window, and not swapped out for search results.
	var isStoryListOnScreen: Bool {
		isViewLoaded && view.window != nil && !showsSearchResults && !view.isHiddenOrHasHiddenAncestor
	}

	/// True while the reader is looking at the top of the list: the app is active, the window is key
	/// and on screen, and the list is scrolled to its top.
	var isStoryListShowingTop: Bool {
		guard NSApp.isActive, let window = view.window, window.isKeyWindow, window.isVisible, !window.isMiniaturized, window.occlusionState.contains(.visible) else {
			return false
		}
		guard let scrollView = tableView.enclosingScrollView else {
			return false
		}
		// At the top the clip view's origin is minus the top inset (the toolbar, the tip, the Filtered-by bar).
		let topY = -scrollView.contentInsets.top
		return scrollView.contentView.bounds.minY <= topY + 1.0
	}
}
