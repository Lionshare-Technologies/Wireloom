//
//  StoryReadMarking.swift
//  Wireloom
//
//  Marking a whole list as read in the Stories and Coverage Gaps smart
//  feeds. Those feeds list one article per story, but marking the list as
//  read means the reader is done with the stories, so every other source’s
//  unread article in them is marked as well.
//
//  Opening a row in those lists, or its being shown there long enough to be
//  marked read, marks its story the same way. Marking a single article as
//  read any other way, here or anywhere else, marks only it.
//

import Foundation
import RSCore
import Articles
import Account
import StoryKit

@MainActor enum StoryReadMarking {

	private static let fetchChunkSize = 500

	/// The articles to mark when a whole list is marked as read. In a story
	/// smart feed that is the list plus every other unread article in the
	/// listed stories. Anywhere else it is the list itself.
	static func articlesForMarkingListRead(_ articles: [Article], isStoryFeed: Bool) -> [Article] {
		guard isStoryFeed else {
			return articles
		}
		return articles + otherUnreadArticlesInStories(of: articles)
	}

	/// The unread articles that share a story with any of `articles` and
	/// are not among them. Only active accounts are searched.
	static func otherUnreadArticlesInStories(of articles: [Article]) -> [Article] {
		let coordinator = StoryCoordinator.shared
		let listedKeys = Set(articles.map { ArticleKey(accountID: $0.accountID, articleID: $0.articleID) })

		var articleIDsByAccountID = [String: Set<String>]()
		var checkedStoryIDs = Set<String>()
		for article in articles {
			guard let story = coordinator.story(for: article), checkedStoryIDs.insert(story.id).inserted else {
				continue
			}
			for member in story.members {
				let memberKey = ArticleKey(accountID: member.accountID, articleID: member.articleID)
				if !listedKeys.contains(memberKey) {
					articleIDsByAccountID[member.accountID, default: []].insert(member.articleID)
				}
			}
		}

		var otherArticles = [Article]()
		for account in AccountManager.shared.activeAccounts {
			guard let articleIDs = articleIDsByAccountID[account.accountID] else {
				continue
			}
			for chunk in Array(articleIDs).chunked(into: fetchChunkSize) {
				let fetchedArticles = account.fetchArticles(.articleIDs(Set(chunk)))
				otherArticles.append(contentsOf: fetchedArticles.filter { !$0.status.read })
			}
		}
		return otherArticles
	}
}
