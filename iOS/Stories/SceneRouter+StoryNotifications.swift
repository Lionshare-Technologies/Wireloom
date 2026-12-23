//
//  SceneRouter+StoryNotifications.swift
//  Wireloom
//
//  Opens what a tapped story notification is about: its story in Stories
//  (Coverage Gaps for a gap), the way a story in the Top Stories widget
//  opens, or the Notifications list for a combined notification and the
//  digest. With the tab hidden the story's article opens in its own feed.
//  Opening a story this way reads its notification.
//

import UIKit

extension SceneRouter {

	func open(_ target: StoryNotificationTarget) {
		switch target {
		case .list(let recordID):
			StoryNotificationCenter.shared.openNotificationsList?(recordID)
		case .story(let storyID, let kind, let recordID):
			Task {
				guard let destination = await StoryNotificationCenter.shared.destination(forStoryID: storyID, kind: kind) else {
					StoryNotificationCenter.shared.openNotificationsList?(recordID)
					return
				}
				// Opening its story reads the notification, and takes it out of Notification Center.
				StoryNotificationCenter.shared.setRead(true, recordID: recordID)
				let article = destination.article
				// A hidden Stories or Coverage Gaps tab gives way to Feeds (`show(_:then:)`).
				self.show(destination.inCoverageGaps ? .coverageGaps : .stories) { coordinator in
					if coordinator.role.pinnedSmartFeed != nil {
						coordinator.showPinnedList(articleUserInfo: [UserInfoKey.articlePath: article.pathUserInfo])
					} else {
						coordinator.showArticle(withPath: article.pathUserInfo)
					}
				}
			}
		}
	}
}
