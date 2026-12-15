//
//  MainTimelineViewController+CoverageGaps.swift
//  Wireloom
//
//  What the timeline does for Coverage Gaps (Technotes/CoverageGapsDesign.md
//  4.2, 6, 7.2 and 10.6):
//
//  - While Coverage Gaps is locked its list is empty, and the locked screen
//    replaces it, through the view controller's content-unavailable
//    configuration; unlocked and empty, the list says so the same way.
//  - Stories uses the same configuration, decided here too so the two never
//    compete for it: a screen while the reader follows fewer than two
//    feeds, and "No Stories" when the list is empty (StoriesListScreen.swift).
//  - A row that shows a badge, and every Coverage Gaps row, has Show
//    Coverage Gap in its menu and as its VoiceOver custom action.
//

import UIKit
import SwiftUI
import Articles
import StoryKit

extension MainTimelineViewController {

	// MARK: - Locked and empty

	@objc func handleCoverageGapsDidChange(_ note: Notification) {
		updateCoverageGapsScreen()
	}

	/// Shows the locked screen in place of the Coverage Gaps list while it is
	/// locked and "No Coverage Gaps" when it is unlocked and empty; in place of
	/// the Stories list, its own two screens; and nothing for any other list.
	func updateCoverageGapsScreen() {
		guard isViewLoaded else {
			return
		}
		updateCoverageGapsTip()
		guard isCoverageGapsList else {
			updateStoriesScreen()
			return
		}
		let gapModel = CoverageGapModel.shared
		if !gapModel.isUnlocked {
			contentUnavailableConfiguration = lockedConfiguration(mix: gapModel.feedMix)
		} else if coordinator?.articles.isEmpty ?? true {
			contentUnavailableConfiguration = emptyConfiguration()
		} else {
			contentUnavailableConfiguration = nil
		}
	}

	/// The one-time tip above the rows (design 10.6): while Coverage Gaps is unlocked and lists
	/// at least one row, until it is closed.
	func updateCoverageGapsTip() {
		guard let collectionView else {
			return
		}
		let rowCount = coordinator?.articles.count ?? 0
		let isShown = CoverageGapsTip.isShown(isCoverageGapsList: isCoverageGapsList, rowCount: rowCount)
		coverageGapsTipPresenter.update(isShown: isShown, in: collectionView, parent: self) { [weak self] in
			CoverageGapsTip.isDismissed = true
			self?.updateCoverageGapsTip()
		}
	}

	// MARK: - Show Coverage Gap

	/// The row menu's Show Coverage Gap, present only when the row shows a badge or the gap line (design 7.2).
	func showCoverageGapAction(_ article: Article) -> UIAction? {
		guard rowShowsCoverageGap(article) else {
			return nil
		}
		let image = UIImage(systemName: CoverageGapStrings.badgeSymbolName)
		return UIAction(title: CoverageGapStrings.showCoverageGapTitle, image: image) { [weak self] _ in
			self?.coordinator?.showCoverageGap(for: article)
		}
	}

	/// The same as the row's VoiceOver custom action (design 6 and 12).
	func coverageGapAccessibilityActions(for article: Article) -> [UIAccessibilityCustomAction]? {
		guard rowShowsCoverageGap(article) else {
			return nil
		}
		let action = UIAccessibilityCustomAction(name: CoverageGapStrings.showCoverageGapTitle) { [weak self] _ in
			self?.coordinator?.showCoverageGap(for: article)
			return true
		}
		return [action]
	}
}

private extension MainTimelineViewController {

	/// In Coverage Gaps every row with a gap, open or closed; elsewhere a row with an open gap,
	/// which is when it shows the badge. Nothing while Coverage Gaps is locked.
	func rowShowsCoverageGap(_ article: Article) -> Bool {
		let gapModel = CoverageGapModel.shared
		if isCoverageGapsList {
			return gapModel.gapSummary(for: article) != nil
		}
		return gapModel.hasOpenGap(for: article)
	}

	func lockedConfiguration(mix: CoverageGapFeedMix) -> UIHostingConfiguration<FeedMixLockedScreen, EmptyView> {
		let labelFeeds: () -> Void = { [weak self] in
			self?.coordinator?.showFeedLeanLabels()
		}
		let addFeed: () -> Void = { [weak self] in
			self?.coordinator?.showAddFeed()
		}
		return UIHostingConfiguration {
			FeedMixLockedScreen(mix: mix, labelFeeds: labelFeeds, addFeed: addFeed)
		}
	}

	/// For any list but Coverage Gaps: the Stories list's screen, or nothing.
	func updateStoriesScreen() {
		let rowCount = coordinator?.articles.count ?? 0
		guard isStoriesList, let state = StoriesListState.current(rowCount: rowCount) else {
			if contentUnavailableConfiguration != nil {
				contentUnavailableConfiguration = nil
			}
			return
		}
		switch state {
		case .needsSources(let feedCount):
			contentUnavailableConfiguration = storiesNeedSourcesConfiguration(feedCount: feedCount)
		case .noStories:
			contentUnavailableConfiguration = storiesEmptyConfiguration()
		}
	}

	func storiesNeedSourcesConfiguration(feedCount: Int) -> UIHostingConfiguration<StoriesNeedSourcesScreen, EmptyView> {
		let browseSources: () -> Void = { [weak self] in
			self?.coordinator?.showBrowseSources()
		}
		return UIHostingConfiguration {
			StoriesNeedSourcesScreen(feedCount: feedCount, browseSources: browseSources)
		}
	}

	func storiesEmptyConfiguration() -> UIContentUnavailableConfiguration {
		var configuration = UIContentUnavailableConfiguration.empty()
		configuration.image = UIImage(systemName: StoriesListStrings.symbolName)
		configuration.text = StoriesListStrings.emptyTitle
		configuration.secondaryText = StoriesListStrings.emptyMessage
		return configuration
	}

	func emptyConfiguration() -> UIContentUnavailableConfiguration {
		var configuration = UIContentUnavailableConfiguration.empty()
		configuration.image = UIImage(systemName: CoverageGapStrings.badgeSymbolName)
		configuration.text = CoverageGapStrings.emptyTitle
		configuration.secondaryText = CoverageGapStrings.emptyMessage
		return configuration
	}
}
