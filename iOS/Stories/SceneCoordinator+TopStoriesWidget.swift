//
//  SceneCoordinator+TopStoriesWidget.swift
//  Wireloom
//
//  Handles a tap in the Top Stories widget. A tap on the header opens the
//  Stories smart feed. A tap on a story opens the Stories smart feed and
//  then the story's lead article, as the other widgets do with their smart
//  feeds. When Stories is hidden from the sidebar, the article is opened in
//  its own feed instead. The Today and All Unread widgets do the same when
//  their smart feed is hidden.
//

import UIKit
import Account
import Articles

extension SceneCoordinator {

	/// The other widgets wait this long between selecting a smart feed and selecting an article in it.
	private static let articleSelectionDelay: TimeInterval = 0.6

	func handleTopStoriesWidgetLink(_ url: URL) {
		let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
		let articleID = queryItems?.first(where: { $0.name == "id" })?.value
		let accountID = queryItems?.first(where: { $0.name == "accountID" })?.value

		guard let articleID, !articleID.isEmpty else {
			selectStoriesFeed()
			return
		}

		if AccountManager.shared.isSuspended {
			AccountManager.shared.resumeAll()
		}

		// An open article cover stays up while the list finds the article, which then replaces it.
		holdArticleCoverForLink()

		// In the tab layout the Stories tab always has its list.
		let storiesFeed = SmartFeedsController.shared.storiesFeed
		guard role.pinnedSmartFeed === storiesFeed || SmartFeedsController.shared.isShown(storiesFeed) else {
			showWidgetArticleInItsFeed(articleID: articleID, accountID: accountID)
			return
		}

		selectStoriesFeed {
			DispatchQueue.main.asyncAfter(deadline: .now() + Self.articleSelectionDelay) {
				self.selectArticleInCurrentFeed(articleID, accountID: accountID)
			}
		}
	}
}

extension SceneCoordinator {

	/// Opens a widget’s article in its own feed, for when the widget’s smart feed is hidden from the sidebar.
	/// The Today and All Unread widgets’ links have no account ID: then the active accounts are searched.
	func showWidgetArticleInItsFeed(articleID: String, accountID: String?) {
		let accounts: [Account]
		if let accountID {
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				return
			}
			accounts = [account]
		} else {
			accounts = AccountManager.shared.activeAccounts
		}
		for account in accounts {
			let articles = account.fetchArticles(.articleIDs([articleID]))
			if let article = articles.first(where: { $0.articleID == articleID }) {
				showArticle(withPath: article.pathUserInfo)
				return
			}
		}
	}
}
