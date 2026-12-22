//
//  StoryFeedDelegates.swift
//  Wireloom
//
//  The Stories and Coverage Gaps smart feeds. Each lists one article per
//  story, the story's most recent article, so the ordinary article timeline
//  shows them and its date order is the order of the stories' latest activity. The other sources are in the article's Coverage section.
//

import Foundation
import RSCore
import Articles
import ArticlesDatabase
import Account
import Images
import StoryKit

/// Which stories a story smart feed lists.
@MainActor enum StoryFeedKind {
	/// Every story with two or more sources.
	case stories
	/// Stories one side of the user's sources covered much less than the
	/// others (Technotes/CoverageGapsDesign.md 3), in date order like every
	/// timeline. Empty while Coverage Gaps is locked.
	case coverageGaps

	private static let fetchChunkSize = 500

	/// Every story the feed has, whatever the list filter: what the dot and
	/// the new stories are worked out from. Saved stories older than the
	/// stories' retention (30 days) are kept only for Saved, and are left out.
	var stories: [Story] {
		StoryRetention.storiesEndingOnOrAfter(StoryCoordinator.shared.retentionCutoff, in: storiesIncludingOldSaved)
	}

	/// The stories the Saved filter option chooses from: every saved story for
	/// Stories, however old; the saved stories with a listed gap for Coverage Gaps.
	private var storiesForSavedFilter: [Story] {
		switch self {
		case .stories:
			SavedStories.shared.savedStories
		case .coverageGaps:
			StoryCoordinator.shared.coverageGapStories
		}
	}

	private var storiesIncludingOldSaved: [Story] {
		switch self {
		case .stories:
			StoryCoordinator.shared.multiSourceStories
		case .coverageGaps:
			StoryCoordinator.shared.coverageGapStories
		}
	}

	/// The list filter's Today, Followed Topics and Saved options for this feed
	/// (Technotes/Topics.md). Hide Opened is the feed's hide-read state instead.
	var listFilter: StoryListFilter {
		switch self {
		case .stories:
			StorySettings.storiesListFilter
		case .coverageGaps:
			StorySettings.coverageGapsListFilter
		}
	}

	/// The stories the list shows: `stories` that pass the list filter. With
	/// Saved on, the saved stories that pass it, however old.
	var listedStories: [Story] {
		let filter = listFilter
		guard !filter.isEmpty else {
			return stories
		}
		let topicStore = TopicStore.shared
		let candidates = filter.contains(.saved) ? storiesForSavedFilter : stories
		return filter.filteredStories(candidates, topicIDsByStoryID: topicStore.storyTopicIDsByStoryID, followedTopicIDs: topicStore.followedTopicIDs, savedStoryIDs: SavedStories.shared.savedStoryIDs, now: Date(), calendar: .current)
	}

	/// The article that stands for a story: its most recent article in an
	/// active account, so the date a row shows is the date it is sorted by.
	/// A save names it first, and the story is opened when it is read.
	static func leadMember(of story: Story, activeAccountIDs: Set<String>) -> StoryMember? {
		story.members.last(where: { activeAccountIDs.contains($0.accountID) })
	}

	static var activeAccountIDs: Set<String> {
		Set(AccountManager.shared.activeAccounts.map { $0.accountID })
	}

	/// Each story's lead article (`leadMember(of:activeAccountIDs:)`). Article IDs by account ID.
	func leadArticleIDsByAccountID(of stories: [Story]) -> [String: Set<String>] {
		let activeAccountIDs = Self.activeAccountIDs
		var articleIDsByAccountID = [String: Set<String>]()
		for story in stories {
			guard let leadMember = Self.leadMember(of: story, activeAccountIDs: activeAccountIDs) else {
				continue
			}
			articleIDsByAccountID[leadMember.accountID, default: []].insert(leadMember.articleID)
		}
		return articleIDsByAccountID
	}

	/// Every listed lead article ID, for callers that fetch from all accounts at once.
	var fetchType: FetchType {
		var allArticleIDs = Set<String>()
		for articleIDs in leadArticleIDsByAccountID(of: listedStories).values {
			allArticleIDs.formUnion(articleIDs)
		}
		return .articleIDs(allArticleIDs)
	}

	/// The list's articles: one per listed story.
	func fetchArticles() -> Set<Article> {
		let articleIDsByAccountID = leadArticleIDsByAccountID(of: listedStories)
		var articles = Set<Article>()
		for account in AccountManager.shared.activeAccounts {
			guard let articleIDs = articleIDsByAccountID[account.accountID] else {
				continue
			}
			for chunk in Array(articleIDs).chunked(into: Self.fetchChunkSize) {
				let fetchedArticles = account.fetchArticles(.articleIDs(Set(chunk)))
				articles.formUnion(Self.articlesWithFeeds(fetchedArticles, in: account))
			}
		}
		return articles
	}

	func fetchArticlesAsync() async -> Set<Article> {
		let articleIDsByAccountID = leadArticleIDsByAccountID(of: listedStories)
		var articles = Set<Article>()
		for account in AccountManager.shared.activeAccounts {
			let accountArticles = await Self.fetchArticlesAsync(articleIDsByAccountID[account.accountID], in: account)
			articles.formUnion(accountArticles)
		}
		return articles
	}

	/// Always 0: Stories and Coverage Gaps show no unread count anywhere (tabs,
	/// sidebar, app badge). They show a dot while they have new stories
	/// instead: `StoryListVisits.hasNewStories(in:)`, Technotes/ReadingModel.md.
	func fetchUnreadCount(account: Account) async -> Int {
		0
	}

	private static func fetchArticlesAsync(_ articleIDs: Set<String>?, in account: Account) async -> Set<Article> {
		guard let articleIDs, !articleIDs.isEmpty else {
			return Set<Article>()
		}
		var articles = Set<Article>()
		for chunk in Array(articleIDs).chunked(into: fetchChunkSize) {
			let fetchedArticles = await account.fetchArticlesAsync(.articleIDs(Set(chunk)))
			articles.formUnion(articlesWithFeeds(fetchedArticles, in: account))
		}
		return articles
	}

	/// Articles whose feed is still subscribed.
	private static func articlesWithFeeds(_ articles: Set<Article>, in account: Account) -> Set<Article> {
		articles.filter { account.existingFeed(withFeedID: $0.feedID) != nil }
	}
}

@MainActor enum StoryFeedIcons {

	static let stories = icon(symbolName: "square.stack.3d.up.fill")
	static let coverageGaps = icon(symbolName: "circle.lefthalf.filled")
	static let subscriptions = icon(symbolName: "gauge.with.needle")

	private static func icon(symbolName: String) -> IconImage? {
		guard let image = RSImage(symbol: symbolName) else {
			return nil
		}
		#if os(macOS)
		let color = Assets.Colors.primaryAccent
		#else
		let color = Assets.Colors.secondaryAccent
		#endif
		return IconImage(image, isSymbol: true, isBackgroundSuppressed: true, preferredColor: color)
	}
}

@MainActor struct StoriesFeedDelegate: SmartFeedDelegate {

	var sidebarItemID: SidebarItemIdentifier? {
		SidebarItemIdentifier.smartFeed(String(describing: StoriesFeedDelegate.self))
	}

	let nameForDisplay = NSLocalizedString("Stories", comment: "Stories smart feed title")

	var fetchType: FetchType {
		StoryFeedKind.stories.fetchType
	}

	var smallIcon: IconImage? {
		StoryFeedIcons.stories
	}

	func fetchUnreadCount(account: Account) async -> Int {
		await StoryFeedKind.stories.fetchUnreadCount(account: account)
	}

	func fetchArticles() -> Set<Article> {
		StoryFeedKind.stories.fetchArticles()
	}

	func fetchArticlesAsync() async -> Set<Article> {
		await StoryFeedKind.stories.fetchArticlesAsync()
	}

	func fetchUnreadArticles() -> Set<Article> {
		fetchArticles().unreadArticles()
	}

	func fetchUnreadArticlesAsync() async -> Set<Article> {
		let articles = await fetchArticlesAsync()
		return articles.unreadArticles()
	}
}

@MainActor struct CoverageGapsFeedDelegate: SmartFeedDelegate {

	var sidebarItemID: SidebarItemIdentifier? {
		SidebarItemIdentifier.smartFeed(String(describing: CoverageGapsFeedDelegate.self))
	}

	let nameForDisplay = NSLocalizedString("Coverage Gaps", comment: "Coverage Gaps smart feed title")

	var fetchType: FetchType {
		StoryFeedKind.coverageGaps.fetchType
	}

	var smallIcon: IconImage? {
		StoryFeedIcons.coverageGaps
	}

	func fetchUnreadCount(account: Account) async -> Int {
		await StoryFeedKind.coverageGaps.fetchUnreadCount(account: account)
	}

	func fetchArticles() -> Set<Article> {
		StoryFeedKind.coverageGaps.fetchArticles()
	}

	func fetchArticlesAsync() async -> Set<Article> {
		await StoryFeedKind.coverageGaps.fetchArticlesAsync()
	}

	func fetchUnreadArticles() -> Set<Article> {
		fetchArticles().unreadArticles()
	}

	func fetchUnreadArticlesAsync() async -> Set<Article> {
		let articles = await fetchArticlesAsync()
		return articles.unreadArticles()
	}
}

extension SmartFeedsController {

	/// True for the Stories and Coverage Gaps smart feeds, whose articles
	/// change when stories do.
	func isStoryFeed(_ object: Any?) -> Bool {
		guard let smartFeed = object as? SmartFeed else {
			return false
		}
		return smartFeed === storiesFeed || smartFeed === coverageGapsFeed
	}

	/// True for the Stories smart feed: its list gives way to a screen when the
	/// reader follows fewer than two feeds, or when it has no rows.
	func isStoriesFeed(_ object: Any?) -> Bool {
		guard let smartFeed = object as? SmartFeed else {
			return false
		}
		return smartFeed === storiesFeed
	}

	/// True for the Coverage Gaps smart feed: its rows show the gap line, and
	/// an article opened from it shows a closed gap too in its Coverage section.
	func isCoverageGapsFeed(_ object: Any?) -> Bool {
		guard let smartFeed = object as? SmartFeed else {
			return false
		}
		return smartFeed === coverageGapsFeed
	}
}
