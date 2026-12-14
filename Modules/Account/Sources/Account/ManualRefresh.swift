//
//  ManualRefresh.swift
//  Account
//
//  Wireloom: a refresh the reader asks for (pull to refresh on iOS; Refresh or
//  Command-R on the Mac), as opposed to the automatic ones.
//
//  - Manual refreshes have a one-minute cooldown. Only a manual refresh starts it,
//    and it only holds back manual refreshes.
//  - A manual refresh may fetch the feed open in the timeline even when the
//    openrss.org timing limits would skip it. Other openrss.org feeds keep those
//    limits, and openrss.org's Cache-Control and 429 responses are still followed.
//

import Foundation

@MainActor public enum ManualRefresh {

	public static let cooldown: TimeInterval = 60

	private static var lastManualRefreshDate: Date?
	private static var openFeedURLs = Set<String>()

	/// Starts a manual refresh, unless one started less than `cooldown` ago.
	/// - Parameter openFeedURLs: The URLs of the feeds open in the timeline, which may skip the openrss.org timing limits.
	/// - Returns: False during the cooldown; then nothing should be refreshed.
	public static func begin(openFeedURLs: Set<String>) -> Bool {
		let now = Date()
		if let lastManualRefreshDate, now.timeIntervalSince(lastManualRefreshDate) < cooldown {
			return false
		}
		lastManualRefreshDate = now
		self.openFeedURLs = openFeedURLs
		return true
	}

	/// True once for a feed URL passed to the latest `begin`, within `cooldown` of it.
	/// A refresh that does not include the feed (another account's) leaves it for its own refresher.
	static func takeOpenFeedURL(_ feedURL: String) -> Bool {
		guard let lastManualRefreshDate, Date().timeIntervalSince(lastManualRefreshDate) < cooldown else {
			openFeedURLs.removeAll()
			return false
		}
		return openFeedURLs.remove(feedURL) != nil
	}
}
