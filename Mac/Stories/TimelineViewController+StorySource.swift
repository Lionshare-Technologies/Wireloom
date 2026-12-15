//
//  TimelineViewController+StorySource.swift
//  Wireloom
//
//  What is different about the article list when it shows Stories or
//  Coverage Gaps.
//
//  Its rows name no source and show no source’s icon. A row’s image is its
//  story’s image (see StoryRowImage.swift).
//
//  Choosing another source in the article’s Coverage section shows that
//  source’s article in the article pane. The list and its selected row
//  stay as they are. `storySourceArticle` is that article, until the
//  selection changes or the selected row is clicked again. While it is
//  set, the commands for the article being read act on it, and everything
//  about the list (selection, navigation, next unread, the saved window
//  state) goes on using the selected row.
//

import AppKit
import Articles
import Images

extension TimelineViewController {

	/// True when the list shows only Stories or only Coverage Gaps.
	var isStoryList: Bool {
		representedObjects?.count == 1 && SmartFeedsController.shared.isStoryFeed(representedObjects?.first)
	}

	/// True when the list shows only Coverage Gaps: its rows show the gap line (design 6).
	var isCoverageGapsList: Bool {
		representedObjects?.count == 1 && SmartFeedsController.shared.isCoverageGapsFeed(representedObjects?.first)
	}

	/// True when the list shows Stories: it gives way to a screen when the reader follows
	/// fewer than two feeds, or when it has no rows (see TimelineViewController+CoverageGaps.swift).
	var isStoriesList: Bool {
		representedObjects?.count == 1 && SmartFeedsController.shared.isStoriesFeed(representedObjects?.first)
	}

	// MARK: - Row Images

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

	// MARK: - Another Source in the Article Pane

	/// The articles that marking read or unread, starring and opening in the browser act on.
	var articlesForArticleCommands: [Article] {
		ArticleCommandTarget.articles(selected: selectedArticles, storySource: storySourceArticle)
	}

	var oneArticleForArticleCommands: Article? {
		let articles = articlesForArticleCommands
		return articles.count == 1 ? articles.first : nil
	}

	/// Shows another source’s article in the article pane, leaving the list and its selected row as they are.
	/// Returns false, having done nothing, when this isn’t a story list with one row selected.
	func showStorySource(_ sourceArticle: Article) -> Bool {
		let selectedRowArticles = selectedArticles
		let rowArticle = selectedRowArticles.count == 1 ? selectedRowArticles.first : nil

		switch StorySourceChoice.choice(isStoryList: isStoryList, rowArticle: rowArticle, sourceArticle: sourceArticle) {
		case .goToArticle:
			return false
		case .showRowArticle:
			showSelectedRowArticle()
		case .showInArticlePane:
			storySourceArticle = sourceArticle
			// Opening an article marks it read. The row’s own article was marked when the row was selected.
			if !sourceArticle.status.read {
				markArticles(Set([sourceArticle]), statusKey: .read, flag: true)
			}
			delegate?.timelineSelectionDidChange(self, selectedArticles: [sourceArticle])
			delegate?.timelineInvalidatedRestorationState(self)
		}
		return true
	}

	/// A click on the selected row while the article pane shows another source goes back to the row’s article.
	/// A click that changes the selection has already done that.
	@objc func timelineRowWasClicked(_ sender: Any?) {
		let clickedRow = tableView.clickedRow
		guard storySourceArticle != nil, clickedRow >= 0, tableView.selectedRowIndexes == IndexSet(integer: clickedRow) else {
			return
		}
		showSelectedRowArticle()
	}
}

private extension TimelineViewController {

	func showSelectedRowArticle() {
		guard storySourceArticle != nil else {
			return
		}
		storySourceArticle = nil
		delegate?.timelineSelectionDidChange(self, selectedArticles: selectedArticles)
		delegate?.timelineInvalidatedRestorationState(self)
	}
}
