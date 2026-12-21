//
//  MainTimelineCellData.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 2/6/16.
//  Copyright © 2016 Ranchero Software, LLC. All rights reserved.
//

import UIKit
import Articles
import Images

@MainActor struct MainTimelineCellData {

	private static let noText = NSLocalizedString("(No Text)", comment: "No Text")
	static let fullTitleMaximumNumberOfLines = 12
	static let fullTitleSummaryOnlyMaximumNumberOfLines = 4

	let accountID: String
	let articleID: String
	let title: String
	let attributedTitle: NSAttributedString
	let summary: String
	let dateString: String
	let feedName: String
	let byline: String
	let showFeedName: ShowFeedName
	let iconImage: IconImage? // feed icon, user avatar, or favicon
	let showIcon: Bool // Make space even when icon is nil
	let read: Bool
	let starred: Bool
	let numberOfLines: Int // Shared by the title and summary, or the title alone with showsFullTitles
	let iconSize: IconSize
	let thumbnail: UIImage?
	let showThumbnail: Bool // Make space even when thumbnail is nil
	let thumbnailsDisplay: TimelineThumbnailsDisplay
	let fadesReadArticles: Bool
	let feedNameAndDateAboveTitle: Bool
	let showsFullTitles: Bool
	let thumbnailIsLeading: Bool // Wireloom: the small thumbnail is at the left, with all of the text beside it. See TimelineRowLayout.swift.
	let thumbnailSlotShowsIcon: Bool // Wireloom: the article has no picture, and the feed’s icon is drawn in the thumbnail’s slot instead
	var coverage: CoverageSummary? // Wireloom: set when the article’s story has two or more sources
	var coverageStyle = TimelineCoverageStyle.standard // Wireloom: the Coverage Gaps list’s line, or the bar and badge
	var storyRow: StoryRowState? // Wireloom: set for every row of the Stories and Coverage Gaps lists. See MainTimelineStoryRowLayout.swift.

	/// Wireloom: the room the row’s last text leaves clear at its trailing end, for a saved story’s bookmark.
	var trailingTextReserve: CGFloat {
		(storyRow?.isSaved ?? false) ? StoryRowMetrics.savedGlyphReserve : 0.0
	}

	/// With `showsFullTitles`, the title gets up to `fullTitleMaximumNumberOfLines` lines and there’s no summary.
	/// An article with no title gets up to `fullTitleSummaryOnlyMaximumNumberOfLines` lines of summary instead.
	init(article: Article, showFeedName: ShowFeedName, feedName: String?, byline: String?, iconImage: IconImage?, showIcon: Bool, numberOfLines: Int, iconSize: IconSize, thumbnail: UIImage?, showThumbnail: Bool, thumbnailsDisplay: TimelineThumbnailsDisplay, fadesReadArticles: Bool, feedNameAndDateAboveTitle: Bool, showsFullTitles: Bool, thumbnailIsLeading: Bool = false, thumbnailSlotShowsIcon: Bool = false) {

		self.accountID = article.accountID
		self.articleID = article.articleID
		self.title = ArticleStringFormatter.shared.truncatedTitle(article)
		self.attributedTitle = ArticleStringFormatter.shared.attributedTruncatedTitle(article)

		let truncatedSummary = ArticleStringFormatter.shared.truncatedSummary(article)
		if self.title.isEmpty && truncatedSummary.isEmpty {
			self.summary = Self.noText
		} else {
			self.summary = truncatedSummary
		}

		self.dateString = ArticleStringFormatter.shared.dateString(article.logicalDatePublished)

		if let feedName = feedName {
			self.feedName = ArticleStringFormatter.shared.truncatedFeedName(feedName)
		} else {
			self.feedName = ""
		}

		// Falls back to the feed name so the line is never empty.
		if let byline, !byline.isEmpty {
			self.byline = byline
		} else {
			self.byline = self.feedName
		}

		self.showFeedName = showFeedName

		self.showIcon = showIcon
		self.iconImage = iconImage

		self.read = article.status.read
		self.starred = article.status.starred
		self.numberOfLines = showsFullTitles ? Self.fullTitleMaximumNumberOfLines : numberOfLines
		self.iconSize = iconSize
		self.thumbnail = thumbnail
		self.showThumbnail = showThumbnail
		self.thumbnailsDisplay = thumbnailsDisplay
		self.fadesReadArticles = fadesReadArticles
		self.feedNameAndDateAboveTitle = feedNameAndDateAboveTitle
		self.showsFullTitles = showsFullTitles
		self.thumbnailIsLeading = thumbnailIsLeading
		self.thumbnailSlotShowsIcon = thumbnailSlotShowsIcon
	}

	init() { // Empty
		self.accountID = ""
		self.articleID = ""
		self.title = ""
		self.attributedTitle = NSAttributedString()
		self.summary = ""
		self.dateString = ""
		self.feedName = ""
		self.byline = ""
		self.showFeedName = .none
		self.showIcon = false
		self.iconImage = nil
		self.read = true
		self.starred = false
		self.numberOfLines = 0
		self.iconSize = .medium
		self.thumbnail = nil
		self.showThumbnail = false
		self.thumbnailsDisplay = .none
		self.fadesReadArticles = false
		self.feedNameAndDateAboveTitle = false
		self.showsFullTitles = false
		self.thumbnailIsLeading = false
		self.thumbnailSlotShowsIcon = false
	}

}
