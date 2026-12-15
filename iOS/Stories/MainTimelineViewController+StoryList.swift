//
//  MainTimelineViewController+StoryList.swift
//  Wireloom
//
//  What is different about the timeline when it shows Stories or Coverage
//  Gaps: its rows name no source and show no source’s icon, and a row’s
//  image is its story’s image (see StoryRowImage.swift).
//

import UIKit
import Articles
import Images

extension MainTimelineViewController {

	/// True when the timeline shows Stories or Coverage Gaps.
	var isStoryList: Bool {
		SmartFeedsController.shared.isStoryFeed(coordinator?.timelineFeed)
	}

	/// True when the timeline shows Stories itself, and not the results of a search within it.
	var isStoriesList: Bool {
		guard let coordinator, !coordinator.isSearching else {
			return false
		}
		return SmartFeedsController.shared.isStoriesFeed(coordinator.timelineFeed)
	}

	/// True when the timeline shows Coverage Gaps: its rows show the gap line (design 6).
	var isCoverageGapsList: Bool {
		SmartFeedsController.shared.isCoverageGapsFeed(coordinator?.timelineFeed)
	}

	/// The image for an article’s row: in a story list the story’s image, anywhere else the article’s thumbnail.
	func timelineThumbnailURL(for article: Article, mode: ThumbnailMode) -> String? {
		if isStoryList {
			return StoryRowImageProvider.shared.imageURL(for: article, mode: mode)
		}
		return ArticleThumbnailFinder.shared.thumbnailURL(for: article, mode: mode)
	}

	/// `articleIDs` plus, in a story list, the rows that show the image of one of those articles.
	func articleIDsOfRowsShowingImages(of articleIDs: Set<String>) -> Set<String> {
		guard isStoryList else {
			return articleIDs
		}
		return articleIDs.union(StoryRowImageProvider.shared.rowArticleIDs(showingImagesOf: articleIDs))
	}
}
