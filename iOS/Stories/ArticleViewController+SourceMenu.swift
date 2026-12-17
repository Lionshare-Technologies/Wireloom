//
//  ArticleViewController+SourceMenu.swift
//  Wireloom
//
//  The source menu of a story: while the article in view was opened from
//  Stories or Coverage Gaps and its story has two or more sources, a capsule
//  in the middle of the top bar names the source being read and lists the
//  story’s sources, in the order of the article’s Coverage section. Choosing
//  one shows its article in place, the way a source’s link in the Coverage
//  section does (`SceneCoordinator.showCoverageSource`).
//

import UIKit
import Articles

extension ArticleViewController {

	func configureSourceMenu() {
		sourceMenuButton.choicesProvider = { [weak self] in
			self?.storySourceChoices() ?? []
		}
		sourceMenuButton.chooseHandler = { [weak self] choice in
			self?.showStorySource(choice)
		}
	}

	/// Shows the button for a story with two or more sources, named after the source being read,
	/// and takes it away for any other article.
	func updateSourceMenu() {
		guard isViewLoaded else {
			return
		}
		let choices = storySourceChoices()
		guard choices.count > 1, let currentChoice = choices.first(where: { $0.isCurrent }) else {
			if navigationItem.titleView != nil {
				navigationItem.titleView = nil
			}
			return
		}
		sourceMenuButton.sourceName = currentChoice.sourceName
		updateSourceMenuWidth()
		if navigationItem.titleView !== sourceMenuButton {
			navigationItem.titleView = sourceMenuButton
		}
	}

	/// Keeps the button clear of the bar’s own buttons: the name is cut short instead.
	func updateSourceMenuWidth() {
		guard isViewLoaded else {
			return
		}
		sourceMenuButton.maximumWidth = (view.bounds.width * Self.sourceMenuWidthShare).rounded(.down)
	}
}

private extension ArticleViewController {

	/// The share of the bar’s width the source menu’s button may take.
	static let sourceMenuWidthShare: CGFloat = 0.6

	/// The story’s sources, or none when choosing one would not show its article in place.
	func storySourceChoices() -> [ArticleCoverageSection.SourceChoice] {
		guard let article, let coordinator, coordinator.showsCoverageSourcesInPlace else {
			return []
		}
		return ArticleCoverageSection.sourceChoices(for: article)
	}

	func showStorySource(_ choice: ArticleCoverageSection.SourceChoice) {
		guard let sourceArticle = ArticleCoverageSection.article(for: choice.articleKey) else {
			return
		}
		coordinator?.showCoverageSource(sourceArticle)
	}
}
