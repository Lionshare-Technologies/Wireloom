//
//  SubscriptionsSidebarItem.swift
//  Wireloom
//
//  The Subscriptions entry, last in the Smart Feeds group of the Mac
//  sidebar. It is a place to look after feeds, not a list of articles:
//  selecting it shows the Subscriptions view in place of the timeline and
//  the article view. It lists no articles and has no unread count, so it
//  never shows a count, is never a badge, is passed by Next Unread and is
//  left alone by Mark All as Read.
//

#if os(macOS)
import AppKit
#else
import Foundation
#endif
import RSCore
import Account
import Articles
import Images

@MainActor final class SubscriptionsSidebarItem: PseudoFeed {

	/// The `SidebarItemIdentifier.smartFeed` string, stored by state restoration.
	nonisolated static let identifier = "SubscriptionsSidebarItem"

	let account: Account? = nil
	let defaultReadFilterType = ReadFilterType.none
	let sidebarItemID: SidebarItemIdentifier? = SidebarItemIdentifier.smartFeed(SubscriptionsSidebarItem.identifier)
	let nameForDisplay = NSLocalizedString("Subscriptions", comment: "Subscriptions sidebar entry title")
	let unreadCount = 0

	var smallIcon: IconImage? {
		StoryFeedIcons.subscriptions
	}

	#if os(macOS)
	var pasteboardWriter: NSPasteboardWriting {
		SmartFeedPasteboardWriter(smartFeed: self)
	}
	#endif
}

@MainActor extension SubscriptionsSidebarItem: ArticleFetcher {

	func fetchArticles() -> Set<Article> {
		Set<Article>()
	}

	func fetchArticlesAsync() async -> Set<Article> {
		Set<Article>()
	}

	func fetchUnreadArticles() -> Set<Article> {
		Set<Article>()
	}

	func fetchUnreadArticlesAsync() async -> Set<Article> {
		Set<Article>()
	}
}
