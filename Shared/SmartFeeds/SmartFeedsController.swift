//
//  SmartFeedsController.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 12/16/17.
//  Copyright © 2017 Ranchero Software. All rights reserved.
//

import Foundation
import RSCore
import Account

@MainActor final class SmartFeedsController: DisplayNameProvider, ContainerIdentifiable {
	nonisolated let containerID: ContainerIdentifier? = ContainerIdentifier.smartFeedController

	public static let shared = SmartFeedsController()
	let nameForDisplay = NSLocalizedString("Smart Feeds", comment: "Smart Feeds group title")

	var smartFeeds = [SidebarItem]()
	let todayFeed = SmartFeed(delegate: TodayFeedDelegate())
	let unreadFeed = UnreadFeed()
	let starredFeed = SmartFeed(delegate: StarredFeedDelegate())
	let storiesFeed = SmartFeed(delegate: StoriesFeedDelegate()) // Wireloom
	let coverageGapsFeed = SmartFeed(delegate: CoverageGapsFeedDelegate()) // Wireloom

	/// Wireloom: the Subscriptions entry, shown last in the Mac sidebar. It lists no articles,
	/// so it is not in `smartFeeds`.
	let subscriptionsItem = SubscriptionsSidebarItem()

	/// The smart feeds shown in the sidebar, in sidebar order. All smart feeds exist regardless.
	/// Wireloom: Stories and Coverage Gaps come first, and on Mac Subscriptions is last and always shown.
	var shownSmartFeeds: [SidebarItem] {
		var feeds = [SidebarItem]()
		if StorySettings.showStoriesFeed {
			feeds.append(storiesFeed)
		}
		if StorySettings.showCoverageGapsFeed {
			feeds.append(coverageGapsFeed)
		}
		if AppDefaults.showStarredFeed {
			feeds.append(starredFeed)
		}
		if AppDefaults.showTodayFeed {
			feeds.append(todayFeed)
		}
		if AppDefaults.showUnreadFeed {
			feeds.append(unreadFeed)
		}
		#if os(macOS)
		feeds.append(subscriptionsItem)
		#endif
		return feeds
	}

	/// Wireloom: the smart feed to select when nothing else is selected — at first launch, or when
	/// the restored selection is a smart feed that is now hidden. See `DefaultSmartFeedSelection`.
	var defaultSelection: SidebarItem? {
		let shownFeeds = shownSmartFeeds
		let shownIdentifiers = shownFeeds.compactMap { Self.smartFeedIdentifier($0) }
		guard let storiesIdentifier = Self.smartFeedIdentifier(storiesFeed),
			  let identifier = DefaultSmartFeedSelection.identifier(shown: shownIdentifiers, stories: storiesIdentifier, notArticleLists: [SubscriptionsSidebarItem.identifier]) else {
			return nil
		}
		return shownFeeds.first { Self.smartFeedIdentifier($0) == identifier }
	}

	/// Wireloom: true for the Subscriptions entry.
	func isSubscriptions(_ object: Any?) -> Bool {
		(object as? SubscriptionsSidebarItem) === subscriptionsItem
	}

	func isShown(_ smartFeed: SidebarItem) -> Bool {
		shownSmartFeeds.contains { $0.sidebarItemID == smartFeed.sidebarItemID }
	}

	private init() {
		self.smartFeeds = [storiesFeed, coverageGapsFeed, starredFeed, todayFeed, unreadFeed]
		NotificationCenter.default.addObserver(self, selector: #selector(storiesDidChange(_:)), name: .StoriesDidChange, object: nil)
	}

	/// Wireloom: the story smart feeds' unread counts follow the stories.
	@objc func storiesDidChange(_ note: Notification) {
		storiesFeed.fetchUnreadCounts()
		coverageGapsFeed.fetchUnreadCounts()
	}

	func find(by identifier: SidebarItemIdentifier) -> PseudoFeed? {
		switch identifier {
		case .smartFeed(let stringIdentifer):
			switch stringIdentifer {
			case String(describing: TodayFeedDelegate.self):
				return todayFeed
			case String(describing: UnreadFeed.self):
				return unreadFeed
			case String(describing: StarredFeedDelegate.self):
				return starredFeed
			case String(describing: StoriesFeedDelegate.self):
				return storiesFeed
			case String(describing: CoverageGapsFeedDelegate.self):
				return coverageGapsFeed
			case SubscriptionsSidebarItem.identifier:
				return subscriptionsItem
			default:
				return nil
			}
		default:
			return nil
		}
	}
}

private extension SmartFeedsController {

	static func smartFeedIdentifier(_ sidebarItem: SidebarItem) -> String? {
		guard case .smartFeed(let identifier)? = sidebarItem.sidebarItemID else {
			return nil
		}
		return identifier
	}
}

// MARK: - Badge Count

extension SmartFeedsController {

	/// Wireloom: the number for the app icon’s badge, which is the unread count
	/// of the smart feed the Badge Count setting names. The smart feeds keep
	/// their counts whether or not the sidebar shows them. All Unread is the
	/// caller’s own total.
	func badgeUnreadCount(for badgeCount: BadgeCount, allUnreadCount: Int) -> Int {
		badgeCount.unreadCount(stories: storiesFeed.unreadCount, coverageGaps: coverageGapsFeed.unreadCount, today: todayFeed.unreadCount, allUnread: allUnreadCount)
	}

	/// True when the object is the smart feed whose unread count is the badge’s number.
	/// Never true for All Unread: the app delegates track that count themselves.
	func isBadgeFeed(_ object: Any?, for badgeCount: BadgeCount) -> Bool {
		guard let smartFeed = object as? SmartFeed else {
			return false
		}
		switch badgeCount {
		case .stories:
			return smartFeed === storiesFeed
		case .coverageGaps:
			return smartFeed === coverageGapsFeed
		case .today:
			return smartFeed === todayFeed
		case .allUnread:
			return false
		}
	}
}
