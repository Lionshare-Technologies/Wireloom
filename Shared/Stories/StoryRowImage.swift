//
//  StoryRowImage.swift
//  Wireloom
//
//  The image on a row of the Stories and Coverage Gaps lists.
//
//  It is the timeline thumbnail of the article the row lists, chosen by
//  `ArticleThumbnailFinder` exactly as in every other list: from the feed
//  item’s own image fields, attachments and content. When that article has
//  none, the story’s other articles are asked the same way, most recent
//  first, and the first image found is used. When no article in the story
//  has one, the row has no image. A feed’s icon is never used.
//
//  Nothing here downloads anything. The image itself is loaded by
//  `ThumbnailDownloader`, as every timeline thumbnail is.
//

import Foundation
import RSCore
import RSWeb
import Articles
import Account
import Images
import StoryKit

/// The rules for choosing a story row’s image, kept apart from the articles
/// database and the thumbnail finder so they can be tested.
enum StoryRowImageChoice {

	/// The story’s other articles, in the order their images are tried when
	/// the row’s own article has none: most recent first. Articles in
	/// accounts that are not active are left out, as they are from the lists.
	static func fallbackKeys(in story: Story, rowKey: ArticleKey, activeAccountIDs: Set<String>) -> [ArticleKey] {
		var keys = [ArticleKey]()
		for member in story.members.reversed() {
			let memberKey = member.id
			if memberKey != rowKey && activeAccountIDs.contains(member.accountID) {
				keys.append(memberKey)
			}
		}
		return keys
	}

	/// The first of `keys` that has an image, with that image’s URL.
	/// Articles after it are not asked.
	static func firstImage(among keys: [ArticleKey], imageURL: (ArticleKey) -> String?) -> (key: ArticleKey, url: String)? {
		for key in keys {
			if let url = imageURL(key) {
				return (key, url)
			}
		}
		return nil
	}
}

@MainActor final class StoryRowImageProvider {

	static let shared = StoryRowImageProvider()

	/// What was found among a story’s other articles for one row.
	private struct Fallback {
		/// The articles that were tried, in order. A story whose articles changed is tried again.
		let triedKeys: [ArticleKey]
		/// The article the image came from. Nil when none of them has an image.
		let sourceKey: ArticleKey?
		let url: String?
	}

	private var fallbacks = [ThumbnailMode: [ArticleKey: Fallback]]()
	/// The article ID of each article that lent its image to a row, with the article IDs of those rows.
	private var rowArticleIDsBySourceArticleID = [String: Set<String>]()

	private static let maximumFallbackCount = 20_000

	private init() {
		NotificationCenter.default.addObserver(self, selector: #selector(handleArticleThumbnailDownloadDidFail(_:)), name: .articleThumbnailDownloadDidFail, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleNetworkStatusDidChange(_:)), name: .networkStatusDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleThumbnailFinderDidForgetChoices(_:)), name: .lowMemory, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleThumbnailFinderDidForgetChoices(_:)), name: .timelineThumbnailsDisplayDidChange, object: nil)
		#if os(iOS)
		NotificationCenter.default.addObserver(self, selector: #selector(handleThumbnailFinderDidForgetChoices(_:)), name: .appDidGoToBackground, object: nil)
		#endif
	}

	// MARK: - API

	/// The URL of the image for the row that lists `article` in a story
	/// list. Nil when no article in its story has a usable image.
	func imageURL(for article: Article, mode: ThumbnailMode) -> String? {
		if let ownImageURL = ArticleThumbnailFinder.shared.thumbnailURL(for: article, mode: mode) {
			return ownImageURL
		}
		return fallbackImageURL(for: article, mode: mode)
	}

	/// The article IDs of the rows whose image came from one of the articles
	/// in `articleIDs`. Those rows’ images are chosen again when next asked for.
	///
	/// `ArticleThumbnailFinder` names the articles that used an image that
	/// failed to download. A story row can show another article’s image, so
	/// a list needs this to know which of its rows to update.
	func rowArticleIDs(showingImagesOf articleIDs: Set<String>) -> Set<String> {
		forgetFallbacks(fromArticleIDs: articleIDs)
		var rowArticleIDs = Set<String>()
		for articleID in articleIDs {
			if let rowArticleIDsForSource = rowArticleIDsBySourceArticleID[articleID] {
				rowArticleIDs.formUnion(rowArticleIDsForSource)
			}
		}
		return rowArticleIDs
	}

	// MARK: - Notifications

	@objc func handleArticleThumbnailDownloadDidFail(_ notification: Notification) {
		guard let articleIDs = notification.userInfo?[ArticleThumbnailFinder.articleIDsKey] as? Set<String> else {
			return
		}
		forgetFallbacks(fromArticleIDs: articleIDs)
	}

	/// `ArticleThumbnailFinder` forgets which images failed, so every choice may change.
	@objc func handleNetworkStatusDidChange(_ notification: Notification) {
		forgetAllFallbacks()
	}

	/// `ArticleThumbnailFinder` reports a failed image only for the articles whose choice it remembers.
	/// When it may have forgotten them, the images here are chosen again, which makes it remember.
	@objc func handleThumbnailFinderDidForgetChoices(_ notification: Notification) {
		forgetAllFallbacks()
	}
}

// MARK: - Private

private extension StoryRowImageProvider {

	func fallbackImageURL(for article: Article, mode: ThumbnailMode) -> String? {
		guard let story = StoryCoordinator.shared.story(for: article) else {
			return nil
		}
		let rowKey = ArticleKey(accountID: article.accountID, articleID: article.articleID)
		let activeAccountIDs = Set(AccountManager.shared.activeAccounts.map { $0.accountID })
		let keys = StoryRowImageChoice.fallbackKeys(in: story, rowKey: rowKey, activeAccountIDs: activeAccountIDs)
		guard !keys.isEmpty else {
			return nil
		}

		if let fallback = fallbacks[mode]?[rowKey], fallback.triedKeys == keys {
			return fallback.url
		}

		let articlesByKey = fetchArticles(keys)
		let image = StoryRowImageChoice.firstImage(among: keys) { key in
			guard let storyArticle = articlesByKey[key] else {
				return nil
			}
			return ArticleThumbnailFinder.shared.thumbnailURL(for: storyArticle, mode: mode)
		}

		if fallbacks[mode, default: [:]].count >= Self.maximumFallbackCount {
			fallbacks[mode] = nil
		}
		fallbacks[mode, default: [:]][rowKey] = Fallback(triedKeys: keys, sourceKey: image?.key, url: image?.url)
		if let sourceKey = image?.key {
			if rowArticleIDsBySourceArticleID.count >= Self.maximumFallbackCount {
				rowArticleIDsBySourceArticleID.removeAll()
			}
			rowArticleIDsBySourceArticleID[sourceKey.articleID, default: []].insert(rowKey.articleID)
		}
		return image?.url
	}

	/// The articles for `keys` whose feed is still subscribed.
	func fetchArticles(_ keys: [ArticleKey]) -> [ArticleKey: Article] {
		var articleIDsByAccountID = [String: Set<String>]()
		for key in keys {
			articleIDsByAccountID[key.accountID, default: []].insert(key.articleID)
		}

		var articlesByKey = [ArticleKey: Article]()
		for (accountID, articleIDs) in articleIDsByAccountID {
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				continue
			}
			let fetchedArticles = account.fetchArticles(.articleIDs(articleIDs))
			for fetchedArticle in fetchedArticles where account.existingFeed(withFeedID: fetchedArticle.feedID) != nil {
				articlesByKey[ArticleKey(accountID: accountID, articleID: fetchedArticle.articleID)] = fetchedArticle
			}
		}
		return articlesByKey
	}

	func forgetFallbacks(fromArticleIDs articleIDs: Set<String>) {
		for mode in ThumbnailMode.allCases {
			guard let fallbacksForMode = fallbacks[mode] else {
				continue
			}
			fallbacks[mode] = fallbacksForMode.filter { entry in
				guard let sourceKey = entry.value.sourceKey else {
					return true
				}
				return !articleIDs.contains(sourceKey.articleID)
			}
		}
	}

	func forgetAllFallbacks() {
		fallbacks.removeAll()
		rowArticleIDsBySourceArticleID.removeAll()
	}
}
