//
//  MainTimelineViewController+StoryListHeader.swift
//  Wireloom
//
//  The Stories and Coverage Gaps lists' filter and what sits above their
//  first story (Technotes/Wireloom11Design.md 3 and 4):
//
//  - The Filter button opens a menu there: Today, Hide Opened, Followed
//    Topics and Saved, any combination, then Choose Topics. Every other
//    list keeps the button that toggles its read filter.
//  - The Your Feeds by Lean card (Coverage Gaps) and the Filtered-by line
//    (either list, while an option is on) are the header of the list's one
//    section, so they scroll with the rows and are no part of the data
//    source's articles. The section has a header only while there is
//    something to show in it; the layout's section provider asks
//    `showsStoryListHeader`.
//

import UIKit
import SwiftUI
import StoryKit

/// What the header above a story list's rows shows. Empty: no header.
struct StoryListHeaderState: Hashable {

	/// The reader's feeds by lean, for the card. Nil leaves the card out.
	var feedMix: CoverageGapFeedMix?
	/// The filter options that are on, for the Filtered-by line. Empty leaves the line out.
	var filter: StoryListFilter = []

	var isEmpty: Bool {
		feedMix == nil && filter.isEmpty
	}
}

extension MainTimelineViewController {

	// MARK: - Filter button

	/// True for the Stories and Coverage Gaps tabs' lists, whose Filter button opens the menu.
	var usesStoryListFilterMenu: Bool {
		coordinator?.supportsStoryListFilter ?? false
	}

	/// The Filter button's view in Stories and Coverage Gaps: the symbol, and the menu on a tap.
	func makeStoryListFilterMenuButton() -> UIButton {
		var configuration = UIButton.Configuration.plain()
		configuration.image = Assets.Images.filter
		configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(scale: .large)
		configuration.baseForegroundColor = UIColor.label
		let button = UIButton(configuration: configuration)
		button.showsMenuAsPrimaryAction = true
		button.preferredMenuElementOrder = .fixed
		button.menu = makeStoryListFilterMenu()
		button.accessibilityLabel = StoryListFilterStrings.filterTitle
		button.showsLargeContentViewer = true
		button.largeContentTitle = StoryListFilterStrings.filterTitle
		button.isPointerInteractionEnabled = true
		return button
	}

	/// Built each time the menu opens, so the checkmarks are current.
	func makeStoryListFilterMenu() -> UIMenu {
		let element = UIDeferredMenuElement.uncached { [weak self] completion in
			completion(self?.storyListFilterMenuElements() ?? [])
		}
		return UIMenu(children: [element])
	}

	/// The Filter button as it is now: a menu and the options that are on in Stories and
	/// Coverage Gaps, the read filter's toggle everywhere else. On is the filled symbol in the
	/// accent colour, so the colour is not the only sign.
	func updateFilterButton() {
		let isOn: Bool
		if usesStoryListFilterMenu {
			let filter = coordinator?.storyListFilter ?? []
			isOn = !filter.isEmpty
			let button = storyListFilterMenuButton
			if filterButton.customView !== button {
				filterButton.target = nil
				filterButton.action = nil
				filterButton.customView = button
			}
			var configuration = button.configuration ?? UIButton.Configuration.plain()
			configuration.image = isOn ? Assets.Images.filterActive : Assets.Images.filter
			configuration.baseForegroundColor = isOn ? Assets.Colors.primaryAccent : UIColor.label
			button.configuration = configuration
			button.accessibilityValue = isOn ? StoryListFilterStrings.optionList(filter) : nil
		} else {
			isOn = coordinator?.isReadArticlesFiltered ?? false
			if isOn {
				filterButton.accLabelText = NSLocalizedString("Selected - Filter Read Articles", comment: "Selected - Filter Read Articles")
			} else {
				filterButton.accLabelText = NSLocalizedString("Filter Read Articles", comment: "Filter Read Articles")
			}
		}
		filterButton.image = isOn ? Assets.Images.filterActive : Assets.Images.filter
		filterButton.tintColor = isOn ? Assets.Colors.primaryAccent : nil
	}

	/// Turns every option off: Clear on the Filtered-by line and Clear Filters on the empty screens.
	func clearStoryListFilter() {
		coordinator?.setStoryListFilter(.all, isOn: false)
	}

	// MARK: - Header

	/// True while the list's section has a header. Asked by the layout's section provider.
	var showsStoryListHeader: Bool {
		!installedStoryListHeader.isEmpty
	}

	/// The header the list should have now. Only a Stories or Coverage Gaps tab's own list
	/// with rows has one: the card while Coverage Gaps is unlocked, the line while an option is on.
	var currentStoryListHeader: StoryListHeaderState {
		guard let coordinator, coordinator.supportsStoryListFilter, !coordinator.isSearching, !coordinator.articles.isEmpty else {
			return StoryListHeaderState()
		}
		guard isCoverageGapsList || isStoriesList else {
			return StoryListHeaderState()
		}
		var state = StoryListHeaderState()
		if isCoverageGapsList {
			let gapModel = CoverageGapModel.shared
			guard gapModel.isUnlocked else {
				return StoryListHeaderState()
			}
			state.feedMix = gapModel.feedMix
		}
		state.filter = coordinator.storyListFilter
		return state
	}

	/// Puts the header in, takes it out, or shows what changed in it.
	func updateStoryListHeader() {
		guard isViewLoaded, let collectionView else {
			return
		}
		let state = currentStoryListHeader
		guard state != installedStoryListHeader else {
			return
		}
		let wasShown = showsStoryListHeader
		installedStoryListHeader = state
		guard wasShown == showsStoryListHeader else {
			// The section gains or loses its header: the section provider runs again.
			collectionView.collectionViewLayout.invalidateLayout()
			return
		}
		guard showsStoryListHeader, collectionView.numberOfSections > 0 else {
			return
		}
		let indexPath = IndexPath(item: 0, section: 0)
		if let headerView = collectionView.supplementaryView(forElementKind: UICollectionView.elementKindSectionHeader, at: indexPath) as? UICollectionViewCell {
			configureStoryListHeader(headerView)
		}
		// Its height changes when the line comes or goes.
		let context = UICollectionViewLayoutInvalidationContext()
		context.invalidateSupplementaryElements(ofKind: UICollectionView.elementKindSectionHeader, at: [indexPath])
		collectionView.collectionViewLayout.invalidateLayout(with: context)
	}

	/// The header's view shows the installed state. Also the supplementary registration's handler.
	func configureStoryListHeader(_ headerView: UICollectionViewCell) {
		let state = installedStoryListHeader
		let showFeedsByLean: () -> Void = { [weak self] in
			self?.coordinator?.showFeedsBySide()
		}
		let clearFilter: () -> Void = { [weak self] in
			self?.clearStoryListFilter()
		}
		headerView.contentConfiguration = UIHostingConfiguration {
			StoryListHeaderView(feedMix: state.feedMix, filter: state.filter, showFeedsByLean: showFeedsByLean, clearFilter: clearFilter)
		}
		.margins(.all, 0.0)
		headerView.backgroundConfiguration = UIBackgroundConfiguration.clear()
	}

	// MARK: - Notifications

	/// Today, Followed Topics or Saved was turned on or off. The coordinator refetches the list; the
	/// button and the line show the change at once.
	@objc func handleStoryListFilterDidChange(_ notification: Notification) {
		guard isViewLoaded, usesStoryListFilterMenu else {
			return
		}
		updateFilterButton()
		updateStoryListHeader()
		// The line above the first story the reader had seen is left out when that story comes first.
		queueReloadAvailableCells()
	}

	/// The followed topics changed: "No Followed Topics" may no longer be true, or be true now.
	@objc func handleFollowedTopicsDidChange(_ notification: Notification) {
		guard isViewLoaded, usesStoryListFilterMenu else {
			return
		}
		updateFilterButton()
		updateCoverageGapsScreen()
	}
}

private extension MainTimelineViewController {

	/// Today, Hide Opened, Followed Topics, Saved, then Choose Topics under a divider.
	func storyListFilterMenuElements() -> [UIMenuElement] {
		let filter = coordinator?.storyListFilter ?? []
		let options: [UIMenuElement] = [
			storyListFilterAction(.today, title: StoryListFilterStrings.todayTitle, symbolName: StoryListFilterStrings.todaySymbolName, filter: filter),
			storyListFilterAction(.unread, title: StoryListFilterStrings.hideOpenedTitle, symbolName: StoryListFilterStrings.hideOpenedSymbolName, filter: filter),
			storyListFilterAction(.followedTopics, title: StoryListFilterStrings.followedTopicsTitle, symbolName: StoryListFilterStrings.followedTopicsSymbolName, filter: filter),
			storyListFilterAction(.saved, title: StoryListFilterStrings.savedTitle, symbolName: StoryListFilterStrings.savedSymbolName, filter: filter)
		]
		let chooseTopicsImage = UIImage(systemName: StoryListFilterStrings.chooseTopicsSymbolName)
		let chooseTopics = UIAction(title: StoryListFilterStrings.chooseTopicsTitle, image: chooseTopicsImage) { [weak self] _ in
			self?.coordinator?.showTopics()
		}
		return [
			UIMenu(title: "", options: .displayInline, children: options),
			UIMenu(title: "", options: .displayInline, children: [chooseTopics])
		]
	}

	/// One option: ticked while it is on, and the menu stays open when it is chosen.
	func storyListFilterAction(_ option: StoryListFilter, title: String, symbolName: String, filter: StoryListFilter) -> UIAction {
		let image = UIImage(systemName: symbolName)
		let state: UIMenuElement.State = filter.contains(option) ? .on : .off
		return UIAction(title: title, image: image, attributes: [.keepsMenuPresented], state: state) { [weak self] _ in
			guard let self, let coordinator = self.coordinator else {
				return
			}
			let isOn = !coordinator.storyListFilter.contains(option)
			coordinator.setStoryListFilter(option, isOn: isOn)
			self.updateFilterButton()
			// The menu is still open: it is drawn again with the checkmarks as they now are.
			self.storyListFilterMenuButton.contextMenuInteraction?.updateVisibleMenu { [weak self] menu in
				guard let self else {
					return menu
				}
				return menu.replacingChildren(self.storyListFilterMenuElements())
			}
		}
	}
}
