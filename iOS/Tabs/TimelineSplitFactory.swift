//
//  TimelineSplitFactory.swift
//  Wireloom
//
//  The two-column split view of the Stories, Coverage Gaps and Search tabs:
//  the timeline in the primary column, the article in the secondary. Built
//  in code, since a split view’s column style can’t change after creation.
//

import UIKit
import RSCore

@MainActor enum TimelineSplitFactory {

	/// Width of the list beside the article (design section 4.2).
	static let listWidth: CGFloat = 375

	/// The split view, and a feeds list that is never shown. The coordinator chooses its timeline by
	/// a row of that list, so the list has to exist, with its data source, for the timeline to work.
	static func makeSplitViewController() -> (splitViewController: RootSplitViewController, hiddenFeedsList: MainFeedCollectionViewController) {
		let storyboard = UIStoryboard.main
		let timelineViewController = storyboard.instantiateController(ofType: MainTimelineViewController.self)
		let articleViewController = storyboard.instantiateController(ofType: ArticleViewController.self)
		let hiddenFeedsList = storyboard.instantiateController(ofType: MainFeedCollectionViewController.self)

		let splitViewController = RootSplitViewController(style: .doubleColumn)
		// Each is wrapped in a navigation controller here, before its view loads: the timeline’s
		// viewDidLoad installs its title view only when it has a navigation controller.
		splitViewController.setViewController(timelineViewController, for: .primary)
		splitViewController.setViewController(articleViewController, for: .secondary)
		splitViewController.presentsWithGesture = true
		splitViewController.showsSecondaryOnlyButton = true
		splitViewController.preferredDisplayMode = .oneBesideSecondary
		splitViewController.preferredSplitBehavior = .tile

		return (splitViewController, hiddenFeedsList)
	}
}
