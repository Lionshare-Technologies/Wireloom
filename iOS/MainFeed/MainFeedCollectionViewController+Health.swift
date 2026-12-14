//
//  MainFeedCollectionViewController+Health.swift
//  Wireloom
//
//  Feed health in the Feeds tab’s list (PrePublishDesign.md section 5.3):
//  the health symbol in the rows, the filter button and its menu, the
//  filtered flat list, and the empty states. All of it is the tab layout’s,
//  and only the Feeds tab’s list: `usesFeedsTabDesign` is false in the
//  classic layout and for the lists the other tabs keep off screen.
//
//  The filtered list uses the same data source as the full list. While a
//  filter is on, the snapshot the coordinator builds is replaced by one
//  flat section holding the matching feeds’ own tree nodes, so everything
//  the coordinator does by row (selecting, the context menu, swipes) works
//  on a filtered row as it does on any other.
//

import UIKit
import SwiftUI
import Account
import StoryKit

/// Sections the Feeds tab adds to the feeds list. The others are an account’s ID, or empty for Smart Feeds.
enum FeedsListSection {

	private static let prefix = "\u{1}wireloom."

	/// One empty section, shown under the No Feeds Yet message.
	static let noFeeds = prefix + "noFeeds"

	static func filtered(_ level: FeedHealthLevel) -> String {
		prefix + "health.\(level.rawValue)"
	}

	/// The level a filtered section shows. Nil for any other section.
	static func filterLevel(for sectionID: String) -> FeedHealthLevel? {
		FeedHealthLevel.allCases.first { filtered($0) == sectionID }
	}

	/// The added section a snapshot consists of. Nil for the full list.
	static func addedSectionID(in snapshot: NSDiffableDataSourceSnapshot<String, SidebarItemNode>) -> String? {
		snapshot.sectionIdentifiers.first { $0.hasPrefix(prefix) }
	}
}

extension MainFeedCollectionViewController {

	/// True for the Feeds tab’s list in the tab layout.
	var usesFeedsTabDesign: Bool {
		SceneRouter.isTabLayout && (coordinator?.role.isFeeds ?? true)
	}

	var isHealthFilterActive: Bool {
		healthFilter != nil
	}

	// MARK: - Setting Up

	func configureFeedHealth() {
		guard usesFeedsTabDesign else {
			return
		}
		NotificationCenter.default.addObserver(self, selector: #selector(feedHealthDidChange(_:)), name: .feedHealthDidChange, object: nil)
		updateHealthFilterButton()
	}

	func makeHealthFilterButton() -> UIBarButtonItem {
		let button = UIBarButtonItem(title: nil, image: UIImage(systemName: "line.3.horizontal.decrease"), primaryAction: nil, menu: nil)
		button.accessibilityLabel = SubscriptionsStrings.filterFeeds
		return button
	}

	/// The Feeds tab’s list shows health while it is on screen.
	func startShowingFeedHealth() {
		guard usesFeedsTabDesign, !isFeedHealthClient else {
			return
		}
		isFeedHealthClient = true
		FeedHealthStore.shared.addClient()
	}

	func stopShowingFeedHealth() {
		guard isFeedHealthClient else {
			return
		}
		isFeedHealthClient = false
		FeedHealthStore.shared.removeClient()
	}

	// MARK: - Rows

	/// The symbol a feed’s row shows: nothing in the classic layout, and nothing for a Healthy feed.
	func healthLevelToShow(for feed: Feed) -> FeedHealthLevel? {
		guard usesFeedsTabDesign else {
			return nil
		}
		return FeedHealthStore.shared.health(for: feed)
	}

	func healthLevelToShow(for folder: Folder) -> FeedHealthLevel? {
		guard usesFeedsTabDesign else {
			return nil
		}
		return FeedHealthStore.shared.worstHealth(in: folder)
	}

	/// A row of the filtered list.
	func configureHealthRow(_ cell: UICollectionViewListCell, sidebarItemNode: SidebarItemNode) {
		guard let feed = sidebarItemNode.node.representedObject as? Feed else {
			cell.contentConfiguration = nil
			cell.accessories = []
			return
		}
		let iconImage = IconImageCache.shared.imageFor(sidebarItemNode.sidebarItemID)
		let row = FeedHealthStore.shared.row(for: feed)
		let model = FeedHealthRowModel(feed: feed, row: row, iconImage: iconImage, showsIcon: AppDefaults.sidebarShowsIcons)
		cell.contentConfiguration = UIHostingConfiguration {
			FeedHealthRowView(model: model)
		}
		// The info button opens Get Info, where the Health section says why.
		let showInfo: () -> Void = { [weak self] in
			self?.coordinator.showFeedInspector(for: feed)
		}
		cell.accessories = [.detail(actionHandler: showInfo)]
	}

	/// The header of a section the Feeds tab adds: the line that says what a filtered list shows.
	func configureAddedSectionHeader(_ header: UICollectionViewListCell, sectionID: String) {
		guard let level = FeedsListSection.filterLevel(for: sectionID) else {
			// The section under No Feeds Yet has nothing to say.
			header.contentConfiguration = UIHostingConfiguration {
				Color.clear.frame(height: 1)
			}
			return
		}
		let showAll: () -> Void = { [weak self] in
			self?.setHealthFilter(nil)
		}
		header.contentConfiguration = UIHostingConfiguration {
			FeedHealthFilterHeaderView(text: SubscriptionsStrings.filteredListExplanation(level), showAll: showAll)
		}
	}

	// MARK: - Snapshots

	/// What the list shows in place of the coordinator’s snapshot: the same in the classic layout and with
	/// no filter, one empty section when there are no feeds, or the feeds a filter matches.
	func feedsTabSnapshot(replacing snapshot: NSDiffableDataSourceSnapshot<String, SidebarItemNode>) -> NSDiffableDataSourceSnapshot<String, SidebarItemNode> {
		guard usesFeedsTabDesign else {
			return snapshot
		}

		let hasNoFeeds = !AccountManager.shared.activeAccounts.contains { $0.hasAtLeastOneFeed() }
		updateNoFeedsMessage(isShown: hasNoFeeds)
		if hasNoFeeds {
			if healthFilter != nil {
				healthFilter = nil
				updateHealthFilterButton()
			}
			updateFilteredListEmptyMessage(nil)
			var emptySnapshot = NSDiffableDataSourceSnapshot<String, SidebarItemNode>()
			emptySnapshot.appendSections([FeedsListSection.noFeeds])
			return emptySnapshot
		}

		guard let level = healthFilter else {
			updateFilteredListEmptyMessage(nil)
			return snapshot
		}

		let items = filteredItems(at: level)
		updateFilteredListEmptyMessage(items.isEmpty ? SubscriptionsStrings.filteredListEmpty(level) : nil)
		var filteredSnapshot = NSDiffableDataSourceSnapshot<String, SidebarItemNode>()
		let sectionID = FeedsListSection.filtered(level)
		filteredSnapshot.appendSections([sectionID])
		filteredSnapshot.appendItems(items, toSection: sectionID)
		return filteredSnapshot
	}

	// MARK: - Filter

	/// Nil shows every feed. Not saved: the list starts unfiltered at each launch.
	func setHealthFilter(_ level: FeedHealthLevel?, completion: (() -> Void)? = nil) {
		guard usesFeedsTabDesign, level != healthFilter else {
			completion?()
			return
		}
		healthFilter = level
		updateHealthFilterButton()
		coordinator.rebuildBackingStores(completion: { [weak self] in
			self?.healthFilterDidApply()
			completion?()
		})
	}

	/// The health filter button’s image, tint and menu, for the current filter and counts.
	func updateHealthFilterButton() {
		guard let healthFilterButton else {
			return
		}
		let isFiltered = healthFilter != nil
		healthFilterButton.image = UIImage(systemName: isFiltered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
		healthFilterButton.tintColor = isFiltered ? Assets.Colors.primaryAccent : nil
		healthFilterButton.accessibilityValue = healthFilter.map { SubscriptionsStrings.healthName($0) } ?? SubscriptionsStrings.allFeeds
		healthFilterButton.menu = makeHealthFilterMenu()
	}

	// MARK: - Notifications

	@objc func feedHealthDidChange(_ note: Notification) {
		guard usesFeedsTabDesign else {
			return
		}
		updateHealthFilterButton()
		if healthFilter != nil {
			// The feeds that match may have changed. The coordinator’s snapshot is replaced, so any will do.
			applySnapshot(currentSidebarSnapshot, animatingDifferences: true) { [weak self] in
				self?.coordinator.feedsListLayoutDidChange()
			}
		}
		reconfigureVisibleItems()
	}
}

// MARK: - Private

private extension MainFeedCollectionViewController {

	/// The matching feeds’ nodes in the coordinator’s tree, in name order. A feed in two folders is listed once.
	func filteredItems(at level: FeedHealthLevel) -> [SidebarItemNode] {
		var items = [SidebarItemNode]()
		var sidebarItemIDs = Set<SidebarItemIdentifier>()
		for row in FeedHealthStore.shared.rows(at: level) {
			guard let sidebarItemID = row.feed.sidebarItemID, !sidebarItemIDs.contains(sidebarItemID) else {
				continue
			}
			guard let node = coordinator.nodeFor(sidebarItemID: sidebarItemID) else {
				continue // Deleted since health was measured, or hidden by the read feeds filter.
			}
			sidebarItemIDs.insert(sidebarItemID)
			items.append(SidebarItemNode(node))
		}
		return items
	}

	func makeHealthFilterMenu() -> UIMenu {
		let allFeedsAction = UIAction(title: SubscriptionsStrings.allFeeds, state: healthFilter == nil ? .on : .off) { [weak self] _ in
			self?.setHealthFilter(nil)
		}
		let levels: [FeedHealthLevel] = [.needsAttention, .limited]
		let levelActions = levels.map { makeHealthFilterAction(for: $0) }
		return UIMenu(children: [allFeedsAction] + levelActions)
	}

	/// "Needs Attention (2)". Dimmed when no feed matches, and until health has been measured.
	func makeHealthFilterAction(for level: FeedHealthLevel) -> UIAction {
		let store = FeedHealthStore.shared
		let count = store.count(at: level)
		let title = store.hasLoaded ? SubscriptionsStrings.filterMenuTitle(level, count: count) : SubscriptionsStrings.healthName(level)
		let isCurrent = healthFilter == level
		let attributes: UIMenuElement.Attributes = (count == 0 && !isCurrent) ? .disabled : []
		return UIAction(title: title, attributes: attributes, state: isCurrent ? .on : .off) { [weak self] _ in
			self?.setHealthFilter(level)
		}
	}

	/// The list changed between its full and filtered forms: it starts at the top, and the current feed’s row,
	/// when the new list has it, is selected again.
	func healthFilterDidApply() {
		collectionView.setContentOffset(CGPoint(x: 0, y: -collectionView.adjustedContentInset.top), animated: false)
		coordinator.feedsListLayoutDidChange()
	}

	/// Only the rows on screen: the others look their health up when they are configured.
	func reconfigureVisibleItems() {
		let items = collectionView.indexPathsForVisibleItems.compactMap { sidebarItemNode(for: $0) }
		guard !items.isEmpty else {
			return
		}
		reconfigureItems(items)
	}

	// MARK: Empty States

	/// Design 5.3: with no feeds at all, the list gives way to a message and Browse Sources.
	func updateNoFeedsMessage(isShown: Bool) {
		guard isShown != isShowingNoFeedsMessage else {
			return
		}
		isShowingNoFeedsMessage = isShown
		healthFilterButton?.isEnabled = !isShown
		guard isShown else {
			contentUnavailableConfiguration = nil
			return
		}
		var configuration = UIContentUnavailableConfiguration.empty()
		configuration.image = UIImage(systemName: "list.bullet")
		configuration.text = SubscriptionsStrings.feedsListEmptyTitle
		configuration.secondaryText = SubscriptionsStrings.feedsListEmptyMessage
		var buttonConfiguration = UIButton.Configuration.bordered()
		buttonConfiguration.title = SubscriptionsStrings.browseSources
		configuration.button = buttonConfiguration
		configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in
			self?.coordinator.showBrowseSources()
		}
		contentUnavailableConfiguration = configuration
	}

	/// "No feeds need attention.", centred behind the list, when a filter matches nothing. Nil removes it.
	func updateFilteredListEmptyMessage(_ message: String?) {
		guard let message else {
			if collectionView.backgroundView != nil {
				collectionView.backgroundView = nil
			}
			return
		}
		if let label = collectionView.backgroundView as? UILabel {
			label.text = message
			return
		}
		let label = UILabel()
		label.text = message
		label.font = .preferredFont(forTextStyle: .body)
		label.adjustsFontForContentSizeCategory = true
		label.textColor = .secondaryLabel
		label.textAlignment = .center
		label.numberOfLines = 0
		collectionView.backgroundView = label
	}
}
