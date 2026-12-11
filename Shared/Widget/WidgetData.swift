//
//  WidgetData.swift
//  NetNewsWire
//
//  Created by Stuart Breckenridge on 18/11/20.
//  Copyright © 2020 Ranchero Software. All rights reserved.
//

import Foundation

struct WidgetData: Codable {
	let totalUnreadCount: Int
	let totalTodayCount: Int
	let totalTodayUnreadCount: Int
	let totalStarredCount: Int
	let unreadArticles: [LatestArticle]
	let starredArticles: [LatestArticle]
	let todayArticles: [LatestArticle]
	let lastUpdateTime: Date
	let unreadCountDisplay: UnreadCountDisplay?
	/// Wireloom: the leading stories with two or more sources, for the Top Stories widget. Nil in data written before the widget existed.
	var topStories: [WidgetStory]?
	/// Wireloom: how many stories with two or more sources there are in all.
	var totalStoryCount: Int?

	/// Data written before this setting existed has no value, which means `.count`.
	var effectiveUnreadCountDisplay: UnreadCountDisplay {
		unreadCountDisplay ?? .count
	}
}

struct LatestArticle: Codable, Identifiable, Hashable {
	var id: String
	let feedTitle: String
	let articleTitle: String?
	let articleSummary: String?
	let feedIconPath: String? // Path to image data in shared container.
	let pubDate: String
}

// MARK: - Wireloom: Top Stories widget

/// A story as the Top Stories widget shows it. The app works out the
/// wording and the coverage bar's segments; the widget only draws them.
struct WidgetStory: Codable, Identifiable, Hashable {
	/// The story's ID.
	var id: String
	/// The story's lead article, which a tap opens.
	let accountID: String
	let articleID: String
	let headline: String
	/// "8 sources".
	let sourceCountText: String
	/// "Coverage Gap on the Right" or "Coverage Gap on the Left". Nil when the story is not a coverage gap.
	let gapFlagText: String?
	/// What VoiceOver says for the bar and the flag together.
	let coverageDescription: String
	/// The coverage bar's segments, left to right.
	let segments: [WidgetCoverageSegment]
}

/// One segment of the coverage bar in a widget.
struct WidgetCoverageSegment: Codable, Hashable {
	/// The number of sources, which sets the segment's share of the bar.
	let count: Int
	/// The segment's colour for light backgrounds, as "#RRGGBB". Nil for sources with no label, which are drawn hollow.
	let lightHex: String?
	/// The segment's colour for dark backgrounds.
	let darkHex: String?
}
