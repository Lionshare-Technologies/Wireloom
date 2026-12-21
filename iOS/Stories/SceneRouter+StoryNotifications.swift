//
//  SceneRouter+StoryNotifications.swift
//  Wireloom
//
//  Opens what a tapped story notification is about: its story in Stories
//  (Coverage Gaps for a gap), the way a story in the Top Stories widget
//  opens, or the Notifications list for a combined notification and the
//  digest. With the tab hidden the story's article opens in its own feed.
//

import UIKit
import StoryKit

extension SceneRouter {

	func open(_ target: StoryNotificationTarget) {
		switch target {
		case .list(let recordID):
			StoryNotificationCenter.shared.openNotificationsList?(recordID)
		case .story(let story, let inCoverageGaps):
			guard let article = StoryNotificationCenter.shared.listedArticle(for: story) else {
				return
			}
			let articlePath = article.pathUserInfo
			// A hidden Stories or Coverage Gaps tab gives way to Feeds (`show(_:then:)`).
			show(inCoverageGaps ? .coverageGaps : .stories) { coordinator in
				if coordinator.role.pinnedSmartFeed != nil {
					coordinator.showPinnedList(articleUserInfo: [UserInfoKey.articlePath: articlePath])
				} else {
					coordinator.showArticle(withPath: articlePath)
				}
			}
		}
	}
}
