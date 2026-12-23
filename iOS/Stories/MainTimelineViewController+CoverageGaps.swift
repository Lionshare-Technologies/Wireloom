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
//  - Either list, filtered and empty, says which filter is responsible
//    (StoryFilterEmptyScreen.swift), after the locked and fewer-than-two-feeds
//    screens and before "No Stories" and "No Coverage Gaps".
//  - A row that shows a badge, and every Coverage Gaps row, has Show
//    Coverage Gap in its menu and as its VoiceOver custom action.
//

import UIKit
import SwiftUI
import Articles
import StoryKit

/// A screen shown in place of a list's rows: Coverage Gaps locked or empty, Stories without enough
/// sources or without stories, and either list with a filter on that nothing passes.
enum ListPlaceholder: Hashable {
	case none
	case coverageGapsLocked(CoverageGapFeedMix)
	case noCoverageGaps
	case storiesNeedSources(feedCount: Int)
	case noStories
	/// Followed Topics is on and the reader follows no topic.
	case noFollowedTopics
	/// Saved is on and the reader has saved no story.
	case noSavedStories
	/// The options in `filter` are on and no story passes them.
	case noFilterMatches(filter: StoryListFilter, isCoverageGaps: Bool)
}

extension MainTimelineViewController {

	// MARK: - Locked and empty

	@objc func handleCoverageGapsDidChange(_ note: Notification) {
		updateCoverageGapsScreen()
	}

	/// Shows the locked screen in place of the Coverage Gaps list while it is
	/// locked and "No Coverage Gaps" when it is unlocked and empty; in place of
	/// the Stories list, its own two screens; and nothing for any other list.
	///
	/// The screen is installed only while the list is in a window, and only when it changes. A tab that
	/// isn’t selected keeps its view out of the window, and a screen installed there (its layout guides
	/// tied to a layout that is thrown away when the view enters the window) crashed the iPad app on the
	/// next switch to that tab. `viewIsAppearing` calls this again, when the view is in the window.
	func updateCoverageGapsScreen() {
		guard isViewLoaded else {
			return
		}
		updateCoverageGapsTip()
		updateStoryListHeader()
		guard view.window != nil else {
			return
		}
		let placeholder = currentListPlaceholder
		guard placeholder != installedListPlaceholder else {
			return
		}
		installedListPlaceholder = placeholder
		switch placeholder {
		case .none:
			contentUnavailableConfiguration = nil
		case .coverageGapsLocked(let mix):
			contentUnavailableConfiguration = lockedConfiguration(mix: mix)
		case .noCoverageGaps:
			contentUnavailableConfiguration = emptyConfiguration()
		case .storiesNeedSources(let feedCount):
			contentUnavailableConfiguration = storiesNeedSourcesConfiguration(feedCount: feedCount)
		case .noStories:
			contentUnavailableConfiguration = storiesEmptyConfiguration()
		case .noFollowedTopics:
			contentUnavailableConfiguration = filterEmptyConfiguration(.noFollowedTopics)
		case .noSavedStories:
			contentUnavailableConfiguration = filterEmptyConfiguration(.noSavedStories)
		case .noFilterMatches(let filter, let isCoverageGaps):
			contentUnavailableConfiguration = filterEmptyConfiguration(.noMatches(filter: filter, isCoverageGaps: isCoverageGaps))
		}
	}

	/// The screen the list should be showing in place of its rows now.
	var currentListPlaceholder: ListPlaceholder {
		let rowCount = coordinator?.articles.count ?? 0
		if isCoverageGapsList {
			let gapModel = CoverageGapModel.shared
			if !gapModel.isUnlocked {
				return .coverageGapsLocked(gapModel.feedMix)
			}
			guard rowCount == 0 else {
				return .none
			}
			return filterEmptyPlaceholder(isCoverageGaps: true) ?? .noCoverageGaps
		}
		guard isStoriesList, let state = StoriesListState.current(rowCount: rowCount) else {
			return .none
		}
		switch state {
		case .needsSources(let feedCount):
			return .storiesNeedSources(feedCount: feedCount)
		case .noStories:
			return filterEmptyPlaceholder(isCoverageGaps: false) ?? .noStories
		}
	}

	/// The screen for an empty list whose filter has an option on; nil while no option is on.
	private func filterEmptyPlaceholder(isCoverageGaps: Bool) -> ListPlaceholder? {
		guard let coordinator, !coordinator.isSearching else {
			return nil
		}
		let filter = coordinator.storyListFilter
		guard !filter.isEmpty else {
			return nil
		}
		if filter.contains(.followedTopics) && TopicStore.shared.followedTopicIDs.isEmpty {
			return .noFollowedTopics
		}
		if filter.contains(.saved) && SavedStories.shared.savedStoryIDs.isEmpty {
			return .noSavedStories
		}
		return .noFilterMatches(filter: filter, isCoverageGaps: isCoverageGaps)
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

	func storiesNeedSourcesConfiguration(feedCount: Int) -> UIHostingConfiguration<StoriesNeedSourcesScreen, EmptyView> {
		let browseSources: () -> Void = { [weak self] in
			self?.coordinator?.showBrowseSources()
		}
		return UIHostingConfiguration {
			StoriesNeedSourcesScreen(feedCount: feedCount, browseSources: browseSources)
		}
	}

	func filterEmptyConfiguration(_ kind: StoryFilterEmptyScreen.Kind) -> UIHostingConfiguration<StoryFilterEmptyScreen, EmptyView> {
		let chooseTopics: () -> Void = { [weak self] in
			self?.coordinator?.showTopics()
		}
		let clearFilters: () -> Void = { [weak self] in
			self?.clearStoryListFilter()
		}
		return UIHostingConfiguration {
			StoryFilterEmptyScreen(kind: kind, chooseTopics: chooseTopics, clearFilters: clearFilters)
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
