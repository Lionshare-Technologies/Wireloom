//
//  StorySourceChoice.swift
//  Wireloom
//
//  What happens when the reader chooses another source in an article’s
//  Coverage section, and which article the article commands then act on.
//
//  In the Stories and Coverage Gaps lists the chosen source’s article is
//  shown in the article pane, and the list and its selected row stay as
//  they are. So the article pane can show a different article from the one
//  the selected row lists. Everywhere else the app goes to the article, as
//  it always has.
//

import Foundation
import Articles
import StoryKit

/// What choosing a source in the Coverage section does.
enum StorySourceChoice: Equatable {

	/// Go to the article in the list, switching to its feed if the list doesn’t have it.
	case goToArticle
	/// Show the source’s article in the article pane. The list and its selected row don’t change.
	case showInArticlePane
	/// The source is the selected row’s own article, so the article pane goes back to showing the row’s article.
	case showRowArticle

	/// - Parameters:
	///   - isStoryList: Whether the list is Stories or Coverage Gaps.
	///   - rowKey: The article the selected row lists. Nil unless exactly one row is selected.
	///   - sourceKey: The article of the source that was chosen.
	static func choice(isStoryList: Bool, rowKey: ArticleKey?, sourceKey: ArticleKey) -> StorySourceChoice {
		guard isStoryList, let rowKey else {
			return .goToArticle
		}
		return rowKey == sourceKey ? .showRowArticle : .showInArticlePane
	}

	@MainActor static func choice(isStoryList: Bool, rowArticle: Article?, sourceArticle: Article) -> StorySourceChoice {
		let rowKey = rowArticle.map { ArticleKey(accountID: $0.accountID, articleID: $0.articleID) }
		let sourceKey = ArticleKey(accountID: sourceArticle.accountID, articleID: sourceArticle.articleID)
		return choice(isStoryList: isStoryList, rowKey: rowKey, sourceKey: sourceKey)
	}
}

/// The articles that the commands for the article being read act on:
/// Reader View, sharing, opening in the browser, copying the link, marking
/// read or unread, and starring.
enum ArticleCommandTarget {

	/// - Parameters:
	///   - selected: The articles of the selected rows.
	///   - storySource: The other source’s article the article pane shows in place of the selected row’s, if any.
	/// - Returns: `storySource` alone when there is one and one row is selected. Otherwise `selected`.
	static func articles<T>(selected: [T], storySource: T?) -> [T] {
		guard let storySource, selected.count == 1 else {
			return selected
		}
		return [storySource]
	}

	/// The single article the commands act on. Nil with no selection, or with several rows selected.
	static func article<T>(selected: T?, storySource: T?) -> T? {
		guard let selected else {
			return nil
		}
		return storySource ?? selected
	}
}
