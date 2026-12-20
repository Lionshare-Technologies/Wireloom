//
//  SceneCoordinator+Topics.swift
//  Wireloom
//
//  The Topics screen as a sheet with Done: from Choose Topics in the filter
//  menu, and from a topic under an article, where it opens on that topic
//  over the article cover (Technotes/Wireloom11Design.md, section 5).
//

import UIKit
import SwiftUI
import StoryKit

extension SceneCoordinator {

	/// Shows the Topics screen as a sheet. With `topicID`, it opens on that topic.
	func showTopics(topicID: String? = nil) {
		// The coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showTopics(topicID: topicID)
			return
		}

		let sheet = TopicsSheetReference()
		let topicsView = NavigationStack {
			TopicsScreen(initialTopicID: topicID, showsDoneButton: true)
		}
		.settingsAccentTint()
		.topicStoryOpener { [weak self] story in
			// A Stories Now row: the sheet closes, then the story opens in Stories.
			guard let controller = sheet.controller, controller.presentingViewController != nil else {
				self?.showStoryFromTopics(story)
				return
			}
			controller.dismiss(animated: true) {
				self?.showStoryFromTopics(story)
			}
		}

		// A tall sheet on iPad, as Settings is.
		let hostingController = TallSheet.hostingController(rootView: topicsView, presenter: frontmostPresenter, phoneContentSize: nil)
		sheet.controller = hostingController
		present(hostingController)
	}
}

private extension SceneCoordinator {

	/// Opens a story's lead article in the Stories tab, the way a story in the Top Stories widget opens:
	/// the Stories list is selected and then the article in it. With Stories hidden, the article opens in its own feed.
	func showStoryFromTopics(_ story: Story) {
		let member = story.leadMember
		let url = WidgetDeepLink.storyArticle(id: member.articleID, accountID: member.accountID).url
		guard let router else {
			handleTopStoriesWidgetLink(url)
			return
		}
		router.show(.stories) { coordinator in
			coordinator.handleTopStoriesWidgetLink(url)
		}
	}
}

/// The Topics sheet's controller, for the screen's own actions to close it.
@MainActor private final class TopicsSheetReference {
	weak var controller: UIViewController?
}
