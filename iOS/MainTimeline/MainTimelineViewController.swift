//
//  MainTimelineViewController.swift
//  NetNewsWire-iOS
//
//  Created by Stuart Breckenridge on 25/01/2026.
//  Copyright © 2026 Ranchero Software. All rights reserved.
//

import UIKit
import os
import WebKit
import RSCore
import RSWeb
import HTMLMetadata
import Account
import Articles
import Images
import StorySummarizer
import StoryKit

final class MainTimelineViewController: UIViewController, UndoableCommandRunner {

	// MARK: Private Variables
	private var numberOfTextLines = 0
	private var iconSize = IconSize.medium
	private var thumbnailsDisplay = TimelineThumbnailsDisplay.none
	private var fadesReadArticles = false
	private var feedNameAndDateAboveTitle = false
	private var showsFullTitles = false
	private var articleIDsToReload = Set<String>()
	private var markReadBehavior = AppDefaults.markReadBehavior {
		didSet {
			if markReadBehavior != oldValue {
				updateRowsShown()
			}
		}
	}
	/// Wireloom: when each unread row shown now started being shown (Mark as Read “When opened or shown in the Timeline”).
	private var shownRowTracker = ShownRowTracker<ArticleIdentityKey>()
	/// When the one pending check of the shown rows is due. Nil when none is scheduled.
	private var shownRowsCheckTime: TimeInterval?
	/// Wireloom: true while the shown rows wait for a push or pop to end before they are checked again.
	private var isRowsShownCheckWaitingForTransition = false
	/// Shown in the footer after the last row. Nil hides the footer’s button.
	private var nextSidebarItemWithUnreadArticles: SidebarItem?
	/// Down Arrow from the last article moves keyboard focus to the footer’s button, shown with a focus ring.
	private var isNextUnreadButtonFocused = false {
		didSet {
			if isNextUnreadButtonFocused != oldValue {
				updateVisibleNextUnreadFooters()
			}
		}
	}
	/// Wireloom: the width the rows' column was last laid out for (ListColumnLayout).
	private var columnLayoutWidth: CGFloat = 0
	/// The article whose row was just swiped to change its status.
	private var swipedArticleID: String?
	private lazy var feedTapGestureRecognizer = UITapGestureRecognizer(target: self, action: #selector(showFeedInspector(_:)))
	/// Wireloom: toggles the read filter, except in Stories and Coverage Gaps, where it opens the filter menu
	/// (MainTimelineViewController+StoryListHeader.swift).
	lazy var filterButton = UIBarButtonItem(image: Assets.Images.filter, style: .plain, target: self, action: #selector(toggleFilter(_:)))
	/// Wireloom: the Filter button's view in Stories and Coverage Gaps, where it opens the menu. A button of
	/// our own, because only a button can redraw its menu while the menu is open.
	lazy var storyListFilterMenuButton: UIButton = makeStoryListFilterMenuButton()
	/// Wireloom: Settings, leading on the first screen of the Stories, Coverage Gaps and Search tabs, as on the feeds list.
	private lazy var settingsButton: UIBarButtonItem = {
		let button = UIBarButtonItem(image: UIImage(systemName: "gearshape"), style: .plain, target: self, action: #selector(showSettings(_:)))
		button.accessibilityLabel = NSLocalizedString("Settings", comment: "Settings")
		return button
	}()
	private var dataSource: UICollectionViewDiffableDataSource<Int, Article>?

	private var timelineFeed: SidebarItem? {
		assert(coordinator != nil)
		return coordinator?.timelineFeed
	}

	/// Wireloom: true when rows use their feed’s icon, as the logo at the top left or standing in for a missing picture.
	private var rowsUseIcons: Bool {
		assert(coordinator != nil)
		return coordinator?.timelineRowsUseIcons ?? false
	}

	/// Nil when the timeline doesn’t show thumbnails.
	private var thumbnailMode: ThumbnailMode? {
		thumbnailsDisplay.thumbnailMode
	}

	private var currentArticle: Article? {
		assert(coordinator != nil)
		return coordinator?.currentArticle
	}

	private var timelineIconImage: IconImage? {
		assert(coordinator != nil)
		return coordinator?.timelineIconImage
	}

	private var timelineDefaultReadFilterType: ReadFilterType {
		return timelineFeed?.defaultReadFilterType ?? .none
	}

	private var isTimelineUnreadAvailable: Bool {
		assert(coordinator != nil)
		return coordinator?.isTimelineUnreadAvailable ?? false
	}

	private var articles: ArticleArray? {
		assert(coordinator != nil)
		return coordinator?.articles
	}

	private lazy var navigationBarTitleLabel: UILabel = {
		let label = UILabel()
		label.font = UIFont.preferredFont(forTextStyle: .subheadline).bold()
		label.isUserInteractionEnabled = true
		label.numberOfLines = 1
		label.textAlignment = .center
		label.adjustsFontForContentSizeCategory = false
		let tap = UITapGestureRecognizer(target: self, action: #selector(showFeedInspector(_:)))
		label.addGestureRecognizer(tap)
		let pointerInteraction = UIPointerInteraction(delegate: nil)
		label.addInteraction(pointerInteraction)
		label.text = Self.navigationBarPlaceholderText
		label.sizeToFit()
		return label
	}()

	private lazy var navigationBarSubtitleTitleLabel: UILabel = {
		let label = UILabel()
		label.font = .systemFont(ofSize: 12)
		label.textColor = .systemGray
		label.textAlignment = .center
		label.isUserInteractionEnabled = true
		label.adjustsFontForContentSizeCategory = false
		let tap = UITapGestureRecognizer(target: self, action: #selector(showFeedInspector(_:)))
		label.addGestureRecognizer(tap)
		label.text = Self.navigationBarPlaceholderText
		label.sizeToFit()
		return label
	}()

	// MARK: Variables
	weak var coordinator: SceneCoordinator?
	/// Wireloom: the one-time tip above the Coverage Gaps list (see MainTimelineViewController+CoverageGaps.swift).
	let coverageGapsTipPresenter = CoverageGapsTipPresenter()
	var undoableCommands = [UndoableCommand]()
	override var keyCommands: [UIKeyCommand]? {
		// If the first responder is the WKWebView (ArticleWebView) we don’t want to supply any keyboard
		// commands that the system is looking for by going up the responder chain. They will interfere with
		// the WKWebViews built in hardware keyboard shortcuts, specifically the up and down arrow keys.
		guard let current = UIResponder.currentFirstResponder, !(current is ArticleWebView) else { return nil }

		guard isNextUnreadButtonFocused else {
			return keyboardManager.keyCommands
		}
		// While the Next button has focus, its keys replace the commands that use the same keys.
		let buttonKeyCommands = nextUnreadButtonKeyCommands
		let buttonInputs = Set(buttonKeyCommands.compactMap { $0.input })
		let otherKeyCommands = keyboardManager.keyCommands.filter { keyCommand in
			guard let input = keyCommand.input else {
				return true
			}
			return !(keyCommand.modifierFlags.isEmpty && buttonInputs.contains(input))
		}
		return buttonKeyCommands + otherKeyCommands
	}
	override var canBecomeFirstResponder: Bool {
		true
	}

	// MARK: Private Constants
	private let searchController = UISearchController(searchResultsController: nil)
	private let keyboardManager = KeyboardManager(type: .timeline)
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "MainTimelineViewController")
	/// Cells queued within this interval, such as for several thumbnail downloads that failed, are reloaded together.
	private static let cellReloadDelay: TimeInterval = 0.1
	/// A zero-width titleView or subtitleView crashes UINavigationBar layout, so labels whose text measures zero width (empty, or only a combining mark) get a space instead.
	/// <https://github.com/Ranchero-Software/NetNewsWire/issues/5574>
	private static let navigationBarPlaceholderText = " "

	// MARK: Constants
	private let updateQueue = CoalescingQueue(name: "Timeline Update Queue", interval: 0.5, maxInterval: 1.0)

	// MARK: - IBOutlets
	@IBOutlet var markAllAsReadButton: UIBarButtonItem?
	@IBOutlet var collectionView: UICollectionView?

	/// The screen now shown in place of the rows; nil until one has been worked out (`updateCoverageGapsScreen`).
	var installedListPlaceholder: ListPlaceholder?
	/// Wireloom: what the header above the rows shows now; empty while the list has no header
	/// (MainTimelineViewController+StoryListHeader.swift).
	var installedStoryListHeader = StoryListHeaderState()
	// Wireloom 1.2: the reading model in Stories and Coverage Gaps (MainTimelineViewController+Reading.swift).
	/// The story list whose visit is under way on this screen. Nil while it shows none, or is not being visited.
	var storyListVisitKind: StoryFeedKind?
	/// The story list last reported as on screen and scrolled to its top.
	var storyListAtTopKind: StoryFeedKind?
	/// What the rows last showed of the visit: which stories are new, and where the line goes.
	var storyRowVisitMarks: StoryRowVisitMarks?
	/// “N new stories”, under the navigation bar. Made when first needed.
	var newStoriesCapsule: NewStoriesCapsuleButton?
	/// The bell, trailing in the navigation bar of Stories and Coverage Gaps.
	lazy var notificationsButton = UIBarButtonItem(image: UIImage(systemName: StoryReadingStrings.notificationsSymbolName), style: .plain, target: self, action: #selector(showStoryNotifications(_:)))

    override func viewDidLoad() {
        super.viewDidLoad()

		assert(collectionView != nil)
		dataSource = makeDataSource(collectionView!)

		addNotificationObservers()

		assert(dataSource != nil)
		configureCollectionView(dataSource!)

		configureSearchController()
		definesPresentationContext = true

		numberOfTextLines = AppDefaults.timelineNumberOfLines
		iconSize = AppDefaults.timelineIconSize
		thumbnailsDisplay = AppDefaults.timelineThumbnailsDisplay
		fadesReadArticles = AppDefaults.timelineFadeReadArticles
		feedNameAndDateAboveTitle = AppDefaults.timelineFeedNameAndDateAboveTitle
		showsFullTitles = AppDefaults.timelineShowFullTitles

		assert(collectionView?.refreshControl != nil)
		collectionView?.refreshControl = UIRefreshControl()
		collectionView?.refreshControl?.addTarget(self, action: #selector(refreshAccounts(_:)), for: .valueChanged)

		configureToolbar()
		resetUI(resetScroll: true)

		applyChanges(animated: false)

		// Disable swipe back on iPad Mice
		if let gesture = self.navigationController?.interactivePopGestureRecognizer as? UIPanGestureRecognizer {
			gesture.allowedScrollTypesMask = []
		}

		navigationItem.title = nil // Don’t let "Timeline" accidentally show
		if usesLargeTitle {
			// Wireloom: the system’s large title, drawn from navigationItem.title, in place of the title label.
			configureLargeTitle()
		} else {
			navigationItem.largeTitleDisplayMode = .never
			navigationItem.titleView = navigationBarTitleLabel
		}
		if #available(iOS 26, *), !usesLargeTitle {
			// Wireloom: under a large title there is no subtitle (design frames 4a to 4e); the tab’s badge has the unread count.
			navigationItem.subtitleView = navigationBarSubtitleTitleLabel
		}
        // Do any additional setup after loading the view.
    }

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		if let collectionView {
			// Wireloom: the rows' column depends on the list's width (rotation, window resizing, the tab sidebar).
			let layoutWidth = ListColumnLayout.layoutWidth(of: collectionView)
			if layoutWidth != columnLayoutWidth {
				columnLayoutWidth = layoutWidth
				collectionView.collectionViewLayout.invalidateLayout()
			}
			coverageGapsTipPresenter.layout(in: collectionView)
		}
	}

	override func viewWillAppear(_ animated: Bool) {
		Self.logger.debug("MainTimelineViewController: viewWillAppear")

		super.viewWillAppear(animated)
		// Wireloom: the toolbar’s controls are in the navigation bar.
		updateNavigationBarTrailingItems()
		updateFilterButton()

		// Re-assert small title in case the shared iPhone nav bar was left in large mode.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5141>
		if usesLargeTitle {
			configureLargeTitle()
		} else {
			navigationItem.largeTitleDisplayMode = .never
		}

		updateNavigationBarTitle(coordinator?.timelineFeed?.nameForDisplay ?? "")
		coordinator?.updateNavigationBarSubtitles(nil)

		// Articles can change while this view is off screen, so always show what the model holds.
		applyChanges(animated: false)
	}

	override func viewIsAppearing(_ animated: Bool) {
		super.viewIsAppearing(animated)
		// The view is in its window now, so the screen shown in place of the rows can be installed.
		updateCoverageGapsScreen()
	}

	override func viewDidAppear(_ animated: Bool) {
		Self.logger.debug("MainTimelineViewController: viewDidAppear")

		super.viewDidAppear(animated)
		// Wireloom: also when the article cover has gone, so the rows under it count as shown again.
		// The row’s selection is cleared by the cover’s close (SceneCoordinator.articleWasClosed).
		updateRowsShown()
		storyListDidAppear()
	}

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		if isMovingFromParent {
			// Wireloom: what the timeline shows as it starts to leave (SceneCoordinator.timelineWasClosed).
			coordinator?.timelineWillClose()
		}
	}

	override func viewDidDisappear(_ animated: Bool) {
		super.viewDidDisappear(animated)
		stopTrackingRowsShown()
		storyListDidDisappear()
		if isMovingFromParent {
			// Wireloom: popped off the Feeds tab’s stack.
			coordinator?.timelineWasClosed()
		}
	}

	func restoreSelectionIfNecessary(adjustScroll: Bool) {
		Self.logger.debug("MainTimelineViewController: restoreSelectionIfNecessary")
		guard let collectionView else {
			return
		}
		if let article = currentArticle, let dataSource, let indexPath = dataSource.indexPath(for: article) {
			if adjustScroll {
				Self.logger.debug("MainTimelineViewController: restoreSelectionIfNecessary selecting item and adjusting scroll")
				collectionView.selectItemAndScrollIfNotVisible(at: indexPath, animations: [])
			} else {
				let indexPaths = collectionView.indexPathsForSelectedItems ?? []
				if !indexPaths.contains(indexPath) {
					Self.logger.debug("MainTimelineViewController: restoreSelectionIfNecessary does not contain selected index path")
					collectionView.selectItem(at: indexPath, animated: false, scrollPosition: [])
				}
			}
		}
	}

	/// Wireloom: the Stories, Coverage Gaps and Search lists are their tab’s root, and have a large title
	/// that collapses into the bar on scrolling (design 4.1). The Feeds tab’s timeline is pushed, and keeps its small title.
	private var usesLargeTitle: Bool {
		guard let coordinator else {
			return false
		}
		return !coordinator.role.isFeeds
	}

	private func configureLargeTitle() {
		navigationItem.largeTitleDisplayMode = .always
		navigationController?.navigationBar.prefersLargeTitles = true
	}

	func updateNavigationBarTitle(_ text: String) {
		if usesLargeTitle && isSearchTab && text.isEmpty {
			navigationItem.title = NSLocalizedString("Search", comment: "Search")
			return
		}
		navigationItem.title = text
		if let label = navigationItem.titleView as? UILabel {
			label.isUserInteractionEnabled = ((coordinator?.timelineFeed as? PseudoFeed) == nil)
			setNavigationBarLabelText(label, text)
		}
	}

	func updateNavigationBarSubtitle(_ text: String) {
		if #available(iOS 26, *), let label = navigationItem.subtitleView as? UILabel {
			label.isUserInteractionEnabled = ((coordinator?.timelineFeed as? PseudoFeed) == nil)
			setNavigationBarLabelText(label, text)
		}
	}

	private func setNavigationBarLabelText(_ label: UILabel, _ text: String) {
		label.text = text
		label.sizeToFit()
		if !(label.bounds.width > 0) {
			label.text = Self.navigationBarPlaceholderText
			label.sizeToFit()
		}
	}

	func reinitializeArticles(resetScroll: Bool) {
		Self.logger.debug("MainTimelineViewController: reinitializeArticles")
		guard isViewLoaded else {
			return
		}
		if resetScroll {
			isNextUnreadButtonFocused = false
		}
		resetUI(resetScroll: resetScroll)
		restoreSelectionIfNecessary(adjustScroll: false)
		updateNextUnreadFooter()
		// The list’s contents are replaced, so every shown row starts over.
		shownRowTracker.removeAll()
		updateRowsShown()
		storyListContentsWereReplaced()
	}

	func reloadArticles(animated: Bool) {
		Self.logger.debug("MainTimelineViewController: reloadArticles")
		guard isViewLoaded else {
			return
		}
		applyChanges(animated: animated)
	}

	func updateArticleSelection(animations: Animations) {
		Self.logger.debug("MainTimelineViewController: updateArticleSelection")
		guard isViewLoaded, let collectionView, let dataSource else {
			return
		}
		isNextUnreadButtonFocused = false

		if let article = currentArticle,
		   let indexPath = dataSource.indexPath(for: article), let indexPaths = collectionView.indexPathsForSelectedItems {
			if indexPaths.contains(indexPath) {
				return
			}
			collectionView.selectItemAndScrollIfNotVisible(at: indexPath, animations: animations)
		} else {
			collectionView.selectItem(at: nil, animated: animations.contains(.select), scrollPosition: .centeredVertically)
		}

		queueUpdateUI()
	}

	func queueUpdateUI() {
		updateQueue.add(self, #selector(updateUI))
	}

	@objc func updateUI() {
		Self.logger.debug("MainTimelineViewController: updateUI")

		updateToolbar()
		updateNextUnreadFooter()
	}

	func hideSearch(completion: (() -> Void)? = nil) {
		guard let searchController = navigationItem.searchController, searchController.isActive else {
			completion?()
			return
		}
		searchController.isActive = false
		guard let transitionCoordinator = searchController.transitionCoordinator else {
			completion?()
			return
		}
		transitionCoordinator.animate(alongsideTransition: nil) { _ in
			completion?()
		}
	}

	func showSearchAll() {
		navigationItem.searchController?.isActive = true
		navigationItem.searchController?.searchBar.selectedScopeButtonIndex = 1
		navigationItem.searchController?.searchBar.becomeFirstResponder()
	}

	/// Wireloom: Search for This Story in the Coverage Gap panel: all articles, for `searchText`.
	func showSearchAll(for searchText: String) {
		showSearchAll()
		navigationItem.searchController?.searchBar.text = searchText
		coordinator?.searchArticles(searchText, .global)
	}

	func focus() {
		Self.logger.debug("MainTimelineViewController: focus")
		becomeFirstResponder()
	}

	// MARK: - Reloading

	func queueReloadAvailableCells() {
		updateQueue.add(self, #selector(reloadVisibleCells))
	}

	/// Icons arrive in bursts, so the reload is still coalesced.
	private func queueReloadIfVisibleArticleMightShowIcon(in notification: Notification) {
		guard isViewLoaded, rowsUseIcons, visibleArticles().contains(where: { $0.mightShowIcon(in: notification) }) else {
			return
		}
		queueReloadAvailableCells()
	}

	@objc private func reloadVisibleCells() {
		Self.logger.debug("MainTimelineViewController: reloadVisibleCells")
		guard isViewLoaded, let collectionView, let dataSource else {
			return
		}
		let indexPaths = collectionView.indexPathsForVisibleItems

		let visibleArticles = indexPaths.compactMap { dataSource.itemIdentifier(for: $0) }
		reloadCells(visibleArticles)
	}

	/// Measures every row again, including rows that aren’t visible.
	func reloadAllCells() {
		guard let dataSource else {
			return
		}
		dataSource.applySnapshotUsingReloadData(dataSource.snapshot()) { [weak self] in
			self?.restoreSelectionIfNecessary(adjustScroll: true)
		}
	}

	/// Reloads after `cellReloadDelay`, together with any other cells queued by then.
	private func reloadCells(_ articles: [Article]) {
		guard !articles.isEmpty else {
			return
		}
		let isReloadScheduled = !articleIDsToReload.isEmpty
		articleIDsToReload.formUnion(articles.map(\.articleID))
		guard !isReloadScheduled else {
			return
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + Self.cellReloadDelay) {
			self.reloadQueuedCells()
		}
	}

	/// Uses the current snapshot, so articles that changed or left the timeline since being queued are handled.
	private func reloadQueuedCells() {
		Self.logger.debug("MainTimelineViewController: reloadQueuedCells")
		let articleIDs = articleIDsToReload
		articleIDsToReload.removeAll()
		guard let dataSource else {
			return
		}

		var snapshot = dataSource.snapshot()
		let articlesToReload = snapshot.itemIdentifiers.filter { articleIDs.contains($0.articleID) }
		guard !articlesToReload.isEmpty else {
			return
		}
		snapshot.reconfigureItems(articlesToReload)
		dataSource.apply(snapshot, animatingDifferences: false) { [weak self] in
			self?.restoreSelectionIfNecessary(adjustScroll: false)
		}
	}

	@objc func refreshAccounts(_ sender: Any) {
		collectionView?.refreshControl?.endRefreshing()

		// This is a hack to make sure that an error dialog doesn’t interfere with dismissing the refreshControl.
		// If the error dialog appears too closely to the call to endRefreshing, then the refreshControl never disappears.
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
			appDelegate.manualRefresh(errorHandler: ErrorHandler.present(self))
		}
	}

	// MARK: - Keyboard shortcuts

	@objc func selectNextUp(_ sender: Any?) {
		assert(coordinator != nil)
		if isNextUnreadButtonFocused {
			isNextUnreadButtonFocused = false
			return
		}
		coordinator?.selectPrevArticle()
	}

	@objc func selectNextDown(_ sender: Any?) {
		assert(coordinator != nil)
		guard let coordinator else {
			return
		}
		// Down Arrow from the last article moves on to the Next button, when it’s showing.
		if isLastRowSelected, nextSidebarItemWithUnreadArticles != nil {
			isNextUnreadButtonFocused = true
			scrollNextUnreadButtonToVisible()
			return
		}
		coordinator.selectNextArticle()
	}

	/// True when the selected row is the last one in the timeline.
	private var isLastRowSelected: Bool {
		guard let collectionView, let selectedIndexPath = collectionView.indexPathsForSelectedItems?.first else {
			return false
		}
		return selectedIndexPath.item == collectionView.numberOfItems(inSection: selectedIndexPath.section) - 1
	}

	@objc func activateNextUnreadButton(_ sender: Any?) {
		selectNextSidebarItemWithUnreadArticles()
	}

	@objc func unfocusNextUnreadButton(_ sender: Any?) {
		isNextUnreadButtonFocused = false
	}

	@objc func navigateToSidebar(_ sender: Any?) {
		assert(coordinator != nil)
		coordinator?.navigateToFeeds()
	}

	@objc func navigateToDetail(_ sender: Any?) {
		assert(coordinator != nil)
		coordinator?.navigateToDetail()
	}

	@objc func showFeedInspector(_ sender: Any?) {
		assert(coordinator != nil)
		coordinator?.showFeedInspector()
	}

	// MARK: - IBActions

	@objc func openInBrowser(_ sender: Any?) {
		assert(coordinator != nil)
		coordinator?.showBrowserForCurrentArticle()
	}

	@objc func openInAppBrowser(_ sender: Any?) {
		assert(coordinator != nil)
		coordinator?.showInAppBrowser()
	}

	@IBAction func toggleFilter(_ sender: Any) {
		assert(coordinator != nil)
		coordinator?.toggleReadArticlesFilter()
	}

	/// Wireloom: the leading bar button of a tab’s first screen.
	@objc func showSettings(_ sender: Any?) {
		coordinator?.showSettings()
	}

	@IBAction func markAllAsRead(_ sender: Any?) {
		guard let coordinator else {
			assertionFailure("Expected coordinator")
			return
		}
		// Wireloom: does nothing in Stories and Coverage Gaps.
		guard coordinator.canMarkAllAsReadInTimeline else {
			return
		}
		let title = NSLocalizedString("Mark All as Read", comment: "Command")

		let articlesToMark = coordinator.articles

		if let source = sender as? UIBarButtonItem {
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: source) { [weak self] in
				self?.coordinator?.markAsReadAndShowSidebar(articlesToMark)
			}
		}

		if sender is UIKeyCommand {
			guard let collectionView else {
				return
			}
			guard let indexPath = collectionView.indexPathsForSelectedItems?.first, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
				return
			}

			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView) { [weak self] in
				self?.coordinator?.markAsReadAndShowSidebar(articlesToMark)
			}
		}
	}

	@IBAction func nextUnread(_ sender: Any) {
		assert(coordinator != nil)
		coordinator?.selectNextUnread()
	}

    /*
    // MARK: - Navigation

    // In a storyboard-based application, you will often want to do a little preparation before navigation
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        // Get the new view controller using segue.destination.
        // Pass the selected object to the new view controller.
    }
    */

}

// MARK: - UICollectionViewDelegate

extension MainTimelineViewController: UICollectionViewDelegate {
	func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
		becomeFirstResponder()
		if let dataSource {
			let article = dataSource.itemIdentifier(for: indexPath)
			coordinator?.selectArticle(article, animations: [.scroll, .select, .navigation])
		}
	}

	func scrollViewDidScroll(_ scrollView: UIScrollView) {
		updateRowsShown()
		storyListDidScroll()
	}

	/// Cells are configured before they’re displayed, and thumbnail notifications update only visible cells.
	func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
		guard let thumbnailMode, let cell = cell as? MainTimelineCell, let cellData = cell.cellData, let article = dataSource?.itemIdentifier(for: indexPath) else {
			return
		}
		let thumbnailURL = timelineThumbnailURL(for: article, mode: thumbnailMode)
		// Wireloom: a row whose slot shows a stand-in logo has no thumbnail to wait for.
		if (thumbnailURL != nil) != (cellData.showThumbnail && !cellData.thumbnailSlotShowsIcon) {
			// The row’s height changes too.
			reloadCells([article])
			return
		}
		guard let thumbnailURL, let thumbnail = ThumbnailDownloader.shared.thumbnail(url: thumbnailURL, mode: thumbnailMode, feedName: article.feed?.nameForDisplay, articleTitle: article.title), thumbnail !== cell.thumbnail else {
			return
		}
		cell.thumbnail = thumbnail
	}

	func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath], point: CGPoint) -> UIContextMenuConfiguration? {
		guard let firstIndex = indexPaths.first, let dataSource, let article = dataSource.itemIdentifier(for: firstIndex) else { return nil }

		// The preview is off by default, since it can cover part of the menu.
		var previewProvider: UIContextMenuContentPreviewProvider?
		if AppDefaults.showPreviewInTimelineContextMenu {
			previewProvider = { [weak self] in
				guard let coordinator = self?.coordinator else {
					return nil
				}
				return ArticlePreviewViewController(article: article, coordinator: coordinator)
			}
		}

		return UIContextMenuConfiguration(identifier: firstIndex.row as NSCopying, previewProvider: previewProvider, actionProvider: { [weak self] _ in

			guard let self = self else { return nil }

			var menuElements = [UIMenuElement]()

			var markActions = [UIAction]()
			if let action = self.toggleArticleReadStatusAction(article) {
				markActions.append(action)
			}
			// Wireloom 1.2: in Stories and Coverage Gaps, Save takes Star’s place, and nothing marks rows read
			// without opening them.
			if let saveActions = self.saveStoryMenuActions(article) {
				markActions.append(contentsOf: saveActions)
			} else {
				markActions.append(self.toggleArticleStarStatusAction(article))
			}
			if !self.isStoryList {
				if let action = self.markAboveAsReadAction(article, indexPath: firstIndex) {
					markActions.append(action)
				}
				if let action = self.markBelowAsReadAction(article, indexPath: firstIndex) {
					markActions.append(action)
				}
			}
			menuElements.append(UIMenu(title: "", options: .displayInline, children: markActions))

			var secondaryActions = [UIAction]()
			if let action = self.discloseFeedAction(article) {
				secondaryActions.append(action)
			}
			if let action = self.markAllInFeedAsReadAction(article, indexPath: firstIndex) {
				secondaryActions.append(action)
			}
			if !secondaryActions.isEmpty {
				menuElements.append(UIMenu(title: "", options: .displayInline, children: secondaryActions))
			}

			var copyActions = [UIAction]()
			if let action = self.copyArticleURLAction(article) {
				copyActions.append(action)
			}
			if let action = self.copyExternalURLAction(article) {
				copyActions.append(action)
			}
			if !copyActions.isEmpty {
				menuElements.append(UIMenu(title: "", options: .displayInline, children: copyActions))
			}

			if let action = self.openInBrowserAction(article) {
				menuElements.append(UIMenu(title: "", options: .displayInline, children: [action]))
			}

			// Wireloom: Summarize Article and Summarize Story, in their own group, with Show Coverage Gap.
			var summarizeActions = self.summarizeActions(article)
			if let coverageGapAction = self.showCoverageGapAction(article) {
				summarizeActions.append(coverageGapAction)
			}
			if !summarizeActions.isEmpty {
				menuElements.append(UIMenu(title: "", options: .displayInline, children: summarizeActions))
			}

			if let action = self.shareAction(article, indexPath: firstIndex) {
				menuElements.append(UIMenu(title: "", options: .displayInline, children: [action]))
			}

			return UIMenu(title: "", children: menuElements)

		})
	}

	func collectionView(_ collectionView: UICollectionView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration, animator: any UIContextMenuInteractionCommitAnimating) {
		// The timeline may have changed since the menu opened, so use the previewed article, not the row.
		guard let articlePreviewViewController = animator.previewViewController as? ArticlePreviewViewController else {
			return
		}
		let article = articlePreviewViewController.article
		animator.addCompletion { [weak self] in
			self?.coordinator?.selectArticle(article, animations: [.scroll, .select, .navigation])
		}
	}

	func collectionView(_ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration, highlightPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? {
		guard let row = configuration.identifier as? Int,
			  let cell = collectionView.cellForItem(at: IndexPath(row: row, section: 0)),
			  cell.window != nil else {
			return nil
		}

		let previewView = cell.contentView
		var bounds = previewView.bounds
		let parameters = UIPreviewParameters()
		parameters.backgroundColor = cell.isSelected ? cell.backgroundConfiguration?.backgroundColor : .tertiarySystemBackground
		if let insets = cell.backgroundConfiguration?.backgroundInsets {
			bounds = bounds.inset(by: UIEdgeInsets(top: insets.top,
												   left: -insets.leading - 4,
												   bottom: insets.bottom,
												   right: -insets.trailing - 4))
		}
		parameters.visiblePath = UIBezierPath(roundedRect: bounds,
											  cornerRadius: 20)
		return UITargetedPreview(view: cell, parameters: parameters)
	}

	func collectionView(_ collectionView: UICollectionView, contextMenuConfiguration configuration: UIContextMenuConfiguration, dismissalPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? {
		guard let row = configuration.identifier as? Int,
			  let cell = collectionView.cellForItem(at: IndexPath(row: row, section: 0)),
			  cell.window != nil else {
			return nil
		}

		let previewView = cell.contentView
		var bounds = previewView.bounds
		let parameters = UIPreviewParameters()
		parameters.backgroundColor = cell.isSelected ? cell.backgroundConfiguration?.backgroundColor : .tertiarySystemBackground
		if let insets = cell.backgroundConfiguration?.backgroundInsets {
			bounds = bounds.inset(by: UIEdgeInsets(top: insets.top,
												   left: -insets.leading - 4,
												   bottom: insets.bottom,
												   right: -insets.trailing - 4))
		}
		parameters.visiblePath = UIBezierPath(roundedRect: bounds,
											  cornerRadius: 20)
		return UITargetedPreview(view: cell, parameters: parameters)
	}

}

// MARK: Private API
private extension MainTimelineViewController {

	func addNotificationObservers() {
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDidChange(_:)), name: .UnreadCountDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedIconImageDidChange(_:)), name: .feedIconImageDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleGrayscaleIconsDidChange(_:)), name: .grayscaleIconsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleAuthorAvatarImageDidChange(_:)), name: .authorAvatarImageDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(timelineIconSizeDidChange(_:)), name: .timelineIconSizeDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(timelineNumberOfLinesDidChange(_:)), name: .timelineNumberOfLinesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTimelineThumbnailsDisplayDidChange(_:)), name: .timelineThumbnailsDisplayDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTimelineFadeReadArticlesDidChange(_:)), name: .timelineFadeReadArticlesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleMarkReadBehaviorDidChange(_:)), name: .markReadBehaviorDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleUnreadCountDisplaySettingDidChange(_:)), name: .unreadCountDisplaySettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTimelineFeedNameAndDateAboveTitleDidChange(_:)), name: .timelineFeedNameAndDateAboveTitleDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTimelineShowFullTitlesDidChange(_:)), name: .timelineShowFullTitlesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleThumbnailDidBecomeAvailable(_:)), name: .thumbnailDidBecomeAvailable, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleArticleThumbnailDownloadDidFail(_:)), name: .articleThumbnailDownloadDidFail, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleNetworkStatusDidChange(_:)), name: .networkStatusDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(contentSizeCategoryDidChange), name: UIContentSizeCategory.didChangeNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(displayNameDidChange), name: .DisplayNameDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(willEnterForeground(_:)), name: UIApplication.willEnterForegroundNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleLowMemory(_:)), name: .lowMemory, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleAppDidGoToBackground(_:)), name: .appDidGoToBackground, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoriesDidChange(_:)), name: .StoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleCoverageGapsDidChange(_:)), name: .CoverageGapsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryListFilterDidChange(_:)), name: .StoriesListFilterDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFollowedTopicsDidChange(_:)), name: .TopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryListVisitsDidChange(_:)), name: .StoryListVisitsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSavedStoriesDidChange(_:)), name: .SavedStoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryNotificationsDidChange(_:)), name: .StoryNotificationsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(sceneWillDeactivate(_:)), name: UIScene.willDeactivateNotification, object: nil)
	}

	/// Wireloom: in the tab layout only the Search tab searches. Its search is always of every article.
	private var isSearchTab: Bool {
		coordinator?.role.isSearch ?? false
	}

	private func configureSearchController() {
		// Wireloom: only the Search tab has a search field.
		guard isSearchTab else {
			return
		}

		// Setup the Search Controller
		searchController.delegate = self
		searchController.searchResultsUpdater = self
		searchController.obscuresBackgroundDuringPresentation = false
		searchController.searchBar.delegate = self
		searchController.searchBar.placeholder = NSLocalizedString("Search Articles", comment: "Search Articles")
		searchController.searchBar.scopeButtonTitles = [
			NSLocalizedString("Here", comment: "Here"),
			NSLocalizedString("All Articles", comment: "All Articles")
		]
		searchController.searchBar.barTintColor = .clear
		searchController.searchBar.scopeBarBackgroundImage = UIImage()
		searchController.searchBar.autocapitalizationType = .none
		navigationItem.searchController = searchController

		if isSearchTab {
			searchController.searchBar.selectedScopeButtonIndex = SearchScope.global.rawValue
			navigationItem.hidesSearchBarWhenScrolling = false
		}

		if traitCollection.userInterfaceIdiom == .pad {
			searchController.searchBar.selectedScopeButtonIndex = 1
			if #available(iOS 26, *) {
				navigationItem.searchBarPlacementAllowsExternalIntegration = true
			}
		}
	}

	private func configureCollectionView(_ dataSource: UICollectionViewDiffableDataSource<Int, Article>) {
		var config = UICollectionLayoutListConfiguration(appearance: .plain)
		config.headerMode = .none
		config.footerMode = .supplementary
		// System separators between rows, none above the first row or below the last. Each cell lines its separator up with its text.
		config.itemSeparatorHandler = { [weak self] indexPath, sectionSeparatorConfiguration in
			var separatorConfiguration = sectionSeparatorConfiguration
			separatorConfiguration.topSeparatorVisibility = .hidden
			if let collectionView = self?.collectionView, indexPath.item == collectionView.numberOfItems(inSection: indexPath.section) - 1 {
				separatorConfiguration.bottomSeparatorVisibility = .hidden
			} else if let self, let nextArticle = dataSource.itemIdentifier(for: IndexPath(item: indexPath.item + 1, section: indexPath.section)), self.storyRowShowsNewSinceLine(nextArticle) {
				// Wireloom 1.2: the “New since your last visit” line, at the top of the next row, takes the separator’s place.
				separatorConfiguration.bottomSeparatorVisibility = .hidden
			}
			return separatorConfiguration
		}
		config.trailingSwipeActionsConfigurationProvider = { [weak self] indexPath in
			guard let self else {
				return nil
			}
			guard let article = dataSource.itemIdentifier(for: indexPath) else { return nil }
			var actions = [UIContextualAction]()

			// Set up the star action
			let starTitle = article.status.starred ?
				NSLocalizedString("Unstar", comment: "Unstar") :
				NSLocalizedString("Star", comment: "Star")

			let starAction = UIContextualAction(style: .normal, title: starTitle) { [weak self] _, _, completion in

				// Post the accessibility announcement immediately so VoiceOver
				// doesn’t lag behind user actions.
				let announcement = article.status.starred ?
					NSLocalizedString("Unstarred", comment: "Accessibility announcement") :
					NSLocalizedString("Starred", comment: "Starred")
				UIAccessibility.post(notification: .announcement, argument: announcement)

				self?.swipedArticleID = article.articleID
				self?.toggleStar(article)
				completion(true)
			}

			starAction.image = article.status.starred ? Assets.Images.starOpen : Assets.Images.starClosed
			starAction.backgroundColor = Assets.Colors.star

			// Set up the read action
			let moreTitle = NSLocalizedString("More", comment: "More")
			let moreAction = UIContextualAction(style: .normal, title: moreTitle) { [weak self] (action, view, completion) in

				if let self = self {

					let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
					if let popoverController = alert.popoverPresentationController {
						popoverController.sourceView = view
						popoverController.sourceRect = CGRect(x: view.frame.size.width/2, y: view.frame.size.height/2, width: 1, height: 1)
					}

					// Wireloom 1.2: in Stories and Coverage Gaps only opening a story marks it read.
					if !self.isStoryList {
						if let action = self.markAboveAsReadAlertAction(article, indexPath: indexPath, completion: completion) {
							alert.addAction(action)
						}

						if let action = self.markBelowAsReadAlertAction(article, indexPath: indexPath, completion: completion) {
							alert.addAction(action)
						}
					}

					if let action = self.discloseFeedAlertAction(article, completion: completion) {
						alert.addAction(action)
					}

					if let action = self.markAllInFeedAsReadAlertAction(article, indexPath: indexPath, completion: completion) {
						alert.addAction(action)
					}

					if let action = self.openInBrowserAlertAction(article, completion: completion) {
						alert.addAction(action)
					}

					if let action = self.shareAlertAction(article, indexPath: indexPath, completion: completion) {
						alert.addAction(action)
					}

					let cancelTitle = NSLocalizedString("Cancel", comment: "Cancel button")
					alert.addAction(UIAlertAction(title: cancelTitle, style: .cancel) { _ in
						completion(true)
					})

					self.present(alert, animated: true)

				}

			}

			moreAction.image = Assets.Images.more
			moreAction.backgroundColor = UIColor.systemGray

			// Wireloom 1.2: in Stories and Coverage Gaps, Save takes Star’s place.
			if let saveAction = self.saveStorySwipeAction(article) {
				actions.append(saveAction)
			} else {
				actions.append(starAction)
			}
			actions.append(moreAction)

			let config = UISwipeActionsConfiguration(actions: actions)
			config.performsFirstActionWithFullSwipe = true

			return config
		}
		config.leadingSwipeActionsConfigurationProvider = { [weak self] indexPath in
			guard let self else {
				return nil
			}
			// Wireloom 1.2: a Stories or Coverage Gaps row shows no read state, and has no swipe that changes it.
			guard !self.isStoryList else {
				return nil
			}
			guard let article = dataSource.itemIdentifier(for: indexPath) else { return nil }
			guard !article.status.read || article.isAvailableToMarkUnread else { return nil }
			var actions = [UIContextualAction]()

			// Set up the read action
			let readTitle = article.status.read ?
				NSLocalizedString("Mark as Unread", comment: "Command") :
				NSLocalizedString("Mark as Read", comment: "Command")

			let readAction = UIContextualAction(style: .normal, title: readTitle) { [weak self] _, _, completion in

				// Post the accessibility announcement immediately so VoiceOver
				// doesn’t lag behind user actions.
				let announcement = article.status.read ?
					NSLocalizedString("Marked as Unread", comment: "Accessibility announcement") :
					NSLocalizedString("Marked as Read", comment: "Accessibility announcement")
				UIAccessibility.post(notification: .announcement, argument: announcement)

				self?.swipedArticleID = article.articleID
				self?.toggleRead(article)
				completion(true)
			}

			readAction.image = article.status.read ? Assets.Images.circleClosed : Assets.Images.circleOpen
			readAction.backgroundColor = Assets.Colors.primaryAccent
			actions.append(readAction)

			let config = UISwipeActionsConfiguration(actions: actions)
			config.performsFirstActionWithFullSwipe = true
			return config
		}

		collectionView?.refreshControl = UIRefreshControl()
		collectionView?.refreshControl?.addTarget(self, action: #selector(refreshAccounts(_:)), for: .valueChanged)
		collectionView?.contentInsetAdjustmentBehavior = .automatic

		let layout = UICollectionViewCompositionalLayout { [weak self] _, layoutEnvironment in
			var listConfig = config
			// Wireloom: the Your Feeds by Lean card and the Filtered-by line are the section’s header, only
			// while there is one to show. Its view comes from the data source’s supplementary view provider.
			if self?.showsStoryListHeader ?? false {
				listConfig.headerMode = .supplementary
				listConfig.headerTopPadding = 0
			}

			let section = NSCollectionLayoutSection.list(using: listConfig, layoutEnvironment: layoutEnvironment)

			/// Note to future self: apply insets that affect cell width
			/// calculations (leading swipe actions with sidebar visible)
			let sidebarOverlapWidth = layoutEnvironment.container.contentInsets.leading
			// container.contentSize includes the width under the sidebar.
			let remainingWidth = layoutEnvironment.container.contentSize.width - sidebarOverlapWidth
			let leadingInset = remainingWidth > 0 ? sidebarOverlapWidth : 0
			section.contentInsets = NSDirectionalEdgeInsets(
				top: 0,
				leading: leadingInset,
				bottom: 0,
				trailing: 0
			)

			for boundarySupplementaryItem in section.boundarySupplementaryItems {
				// Plain lists pin headers and footers to the visible area. The footer belongs after the last row,
				// and the header scrolls away with the rows.
				boundarySupplementaryItem.pinToVisibleBounds = false
				// The section’s inset doesn’t apply to the header or the footer, so each gets its own, to keep it out from under the sidebar.
				boundarySupplementaryItem.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: leadingInset, bottom: 0, trailing: 0)
			}

			// Wireloom: on a wide window the rows and the footer sit in a centred column.
			ListColumnLayout.apply(to: section, layoutEnvironment: layoutEnvironment)

			return section
		}
		layout.configuration.contentInsetsReference = .safeArea
		collectionView?.collectionViewLayout = layout
	}

	private func makeDataSource(_ collectionView: UICollectionView) -> UICollectionViewDiffableDataSource<Int, Article> {
		collectionView.register(MainTimelineCell.self, forCellWithReuseIdentifier: MainTimelineCell.reuseIdentifier)

		let dataSource: UICollectionViewDiffableDataSource<Int, Article> =
			MainTimelineCollectionViewDataSource(collectionView: collectionView, cellProvider: { [weak self] collectionView, indexPath, article in
				guard let self else {
					return nil
				}
				let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MainTimelineCell.reuseIdentifier, for: indexPath) as! MainTimelineCell
				cell.cellData = self.configure(article: article)
				// Wireloom: Show Coverage Gap, wherever the row shows a badge or the gap line.
				cell.rowAccessibilityCustomActions = self.coverageGapAccessibilityActions(for: article)
				return cell
			})
		// UIKit requires creating the registration before the provider runs, not inside it.
		let nextUnreadFooterRegistration = UICollectionView.SupplementaryRegistration<MainTimelineNextUnreadFooterView>(elementKind: UICollectionView.elementKindSectionFooter) { [weak self] footerView, _, _ in
			self?.configureNextUnreadFooter(footerView)
		}
		// Wireloom: the header above a story list’s rows (MainTimelineViewController+StoryListHeader.swift).
		let storyListHeaderRegistration = UICollectionView.SupplementaryRegistration<UICollectionViewCell>(elementKind: UICollectionView.elementKindSectionHeader) { [weak self] headerView, _, _ in
			self?.configureStoryListHeader(headerView)
		}
		dataSource.supplementaryViewProvider = { collectionView, elementKind, indexPath in
			if elementKind == UICollectionView.elementKindSectionHeader {
				return collectionView.dequeueConfiguredReusableSupplementary(using: storyListHeaderRegistration, for: indexPath)
			}
			return collectionView.dequeueConfiguredReusableSupplementary(using: nextUnreadFooterRegistration, for: indexPath)
		}

		return dataSource
	}

	@discardableResult
	private func configure(article: Article) -> MainTimelineCellData {
		let showFeedNames = coordinator?.showFeedNames ?? ShowFeedName.none
		var thumbnail: UIImage?
		var hasPicture = false
		if let thumbnailMode, let thumbnailURL = timelineThumbnailURL(for: article, mode: thumbnailMode) {
			hasPicture = true
			thumbnail = ThumbnailDownloader.shared.thumbnail(url: thumbnailURL, mode: thumbnailMode, feedName: article.feed?.nameForDisplay, articleTitle: article.title)
		}

		// Wireloom: everything the cell layout knows about the row’s arrangement comes from its TimelineRowLayout.
		// The stacked layout of accessibility text sizes is as it always was: the logo when the timeline shows
		// logos and the feed has one, and the picture below the text.
		let iconImage: IconImage?
		let showIcon: Bool
		let showThumbnail: Bool
		var thumbnailIsLeading = false
		var thumbnailSlotShowsIcon = false
		var rowShowFeedNames = showFeedNames
		if coordinator?.usesStackedTimelineLayout ?? false {
			iconImage = (coordinator?.showIcons ?? false) ? article.iconImage() : nil
			showIcon = iconImage != nil
			showThumbnail = hasPicture
		} else {
			let rowLayout = coordinator?.timelineRowLayout(hasPicture: hasPicture) ?? TimelineRowLayout(.b)
			iconImage = rowLayout.showsLogo || rowLayout.pictureSlotShowsLogo ? article.iconImage() : nil
			showIcon = rowLayout.showsLogo // Room for the logo even before it has arrived, so the text’s edge doesn’t move
			rowShowFeedNames = rowLayout.showsFeedName ? showFeedNames : .none
			showThumbnail = rowLayout.showsPictureSlot
			thumbnailIsLeading = rowLayout.pictureIsLeading
			thumbnailSlotShowsIcon = rowLayout.pictureSlotShowsLogo
		}
		// Wireloom: a story row names no source, to VoiceOver either.
		let rowFeedName = isStoryList ? nil : article.feed?.nameForDisplay
		let rowByline = isStoryList ? nil : article.byline()
		var cellData = MainTimelineCellData(article: article, showFeedName: rowShowFeedNames, feedName: rowFeedName, byline: rowByline, iconImage: iconImage, showIcon: showIcon, numberOfLines: numberOfTextLines, iconSize: iconSize, thumbnail: thumbnail, showThumbnail: showThumbnail, thumbnailsDisplay: thumbnailsDisplay, fadesReadArticles: fadesReadArticles, feedNameAndDateAboveTitle: feedNameAndDateAboveTitle, showsFullTitles: showsFullTitles, thumbnailIsLeading: thumbnailIsLeading, thumbnailSlotShowsIcon: thumbnailSlotShowsIcon)
		cellData.coverage = StoryCoverageProvider.shared.timelineSummary(for: article)
		cellData.coverageStyle = isCoverageGapsList ? .coverageGap : .standard
		cellData.storyRow = storyRowState(for: article)
		return cellData
	}

	func searchArticles(_ searchString: String, _ searchScope: SearchScope) {
		assert(coordinator != nil)
		coordinator?.searchArticles(searchString, searchScope)
	}

	/// Wireloom: the timeline has no bottom toolbar, at any width, and its tab’s stack shows none: Mark All as Read
	/// and the filter are in the navigation bar, and Next Unread is in the article cover’s toolbar and on the keyboard.
	/// A bar button item can be in one bar only, so the storyboard’s toolbar items are removed before Mark All as
	/// Read joins the navigation bar.
	func configureToolbar() {
		markAllAsReadButton?.image = Assets.Images.markAllAsRead
		setToolbarItems(nil, animated: false)
		updateNavigationBarTrailingItems()
	}

	/// Mark All as Read at the trailing end, with the filter to its left when the timeline can filter.
	/// Stories and Coverage Gaps always can: their filter is the menu.
	///
	/// Wireloom 1.2: Stories and Coverage Gaps have no Mark All as Read. Their trailing items are the filter and
	/// then the bell, which is at the trailing end.
	private func updateNavigationBarTrailingItems() {
		updateNavigationBarLeadingItem()
		let shouldShowFilterButton = usesStoryListFilterMenu || (coordinator?.shouldShowFilterButton() ?? false)
		let trailingItems: [UIBarButtonItem?]
		if showsStoryListBarItems {
			updateNotificationsButton()
			trailingItems = [notificationsButton, shouldShowFilterButton ? filterButton : nil]
		} else {
			trailingItems = [markAllAsReadButton, shouldShowFilterButton ? filterButton : nil]
		}
		let items = trailingItems.compactMap { $0 }
		// Set only when they change: setting them again would close the filter’s menu if it is open.
		let currentItems = navigationItem.rightBarButtonItems ?? []
		guard !currentItems.elementsEqual(items, by: { $0 === $1 }) else {
			return
		}
		navigationItem.rightBarButtonItems = items
	}

	/// Wireloom: the Stories, Coverage Gaps and Search lists are their tab’s first screen, and have Settings as
	/// their one leading item, in every state of the list. Kept up wherever the trailing items are. A list
	/// pushed in the Feeds tab keeps its Back button and has no leading item.
	private func updateNavigationBarLeadingItem() {
		guard let coordinator, !coordinator.role.isFeeds else {
			return
		}
		if navigationItem.leftBarButtonItem !== settingsButton {
			navigationItem.leftBarButtonItem = settingsButton
		}
	}

	func resetUI(resetScroll: Bool) {
		updateNavigationBarTrailingItems()

		// Wireloom: a standard bar button item, as Mark All as Read beside it is; a menu in Stories and Coverage Gaps.
		updateFilterButton()

		collectionView?.selectItem(at: nil, animated: false, scrollPosition: .top)

		if resetScroll {
			if let dataSource {
				let snapshot = dataSource.snapshot()
				if snapshot.sectionIdentifiers.count > 0 && snapshot.itemIdentifiers(inSection: 0).count > 0 {
					// collectionView.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: .top)
				}
			}
		}

		updateToolbar()
	}

	func updateToolbar() {
		markAllAsReadButton?.isEnabled = isTimelineUnreadAvailable
	}

	func applyChanges(animated: Bool, completion: (() -> Void)? = nil) {
		Self.logger.debug("MainTimelineViewController: applyChanges")
		guard let dataSource else {
			return
		}

		var snapshot = NSDiffableDataSourceSnapshot<Int, Article>()
		snapshot.appendSections([0])
		snapshot.appendItems(articles ?? ArticleArray(), toSection: 0)

		// Wireloom 1.2: stories that arrive while a story list is scrolled down leave the rows on screen where
		// they are. The list never moves by itself; the “N new stories” capsule offers the top.
		let scrollAnchors = storyListScrollAnchors()
		dataSource.apply(snapshot, animatingDifferences: animated && scrollAnchors.isEmpty) { [weak self] in
			self?.restoreStoryListScrollPosition(scrollAnchors)
			self?.restoreSelectionIfNecessary(adjustScroll: false)
			self?.updateNextUnreadFooter()
			self?.updateRowsShown()
			self?.storyListContentsDidChange()
			completion?()
		}
		// Wireloom: the locked screen or the empty Coverage Gaps list (see MainTimelineViewController+CoverageGaps.swift).
		updateCoverageGapsScreen()
	}

}

// MARK: - Article cover (Wireloom)

extension MainTimelineViewController {

	/// Wireloom: the row showing `article`, for the article cover’s zoom transition to grow out of and shrink back
	/// into: the cell’s content view, the whole row. Nil unless the list is loaded, on top of its tab’s stack in the
	/// selected tab, and the row is in the part of the list not under the bars. Not required to be in a window:
	/// under a full-screen cover the list leaves the window until the cover’s dismissal starts.
	func rowView(for article: Article) -> UIView? {
		guard isViewLoaded, let collectionView, let dataSource, let navigationController,
			  navigationController.topViewController === self,
			  navigationController.tabBarController?.selectedViewController === navigationController,
			  let indexPath = dataSource.indexPath(for: article),
			  let cell = collectionView.cellForItem(at: indexPath) else {
			return nil
		}
		let visibleRect = collectionView.bounds.inset(by: collectionView.adjustedContentInset)
		guard visibleRect.intersects(cell.frame) else {
			return nil
		}
		return cell.contentView
	}
}

// MARK: - Keeping a story list where it is (Wireloom)

/// A row on screen before the list’s contents change, and how far below the top of the visible content it was.
struct StoryListScrollAnchor {
	let article: Article
	let distanceFromContentOffset: CGFloat
}

extension MainTimelineViewController {

	/// True while the reader can see the list (`isListInView`), for the reading model’s visits.
	var isListShownToReader: Bool {
		isListInView
	}

	/// The rows on screen, top first, when a story list is in its window and scrolled away from its top.
	/// Empty otherwise: a list at its top stays at its top, so new stories come into view there.
	func storyListScrollAnchors() -> [StoryListScrollAnchor] {
		guard isViewLoaded, storyListKind != nil, view.window != nil, !isStoryListAtTop, let collectionView, let dataSource else {
			return []
		}
		var anchors = [StoryListScrollAnchor]()
		for indexPath in collectionView.indexPathsForVisibleItems.sorted() {
			guard let article = dataSource.itemIdentifier(for: indexPath), let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else {
				continue
			}
			anchors.append(StoryListScrollAnchor(article: article, distanceFromContentOffset: frame.minY - collectionView.contentOffset.y))
		}
		return anchors
	}

	/// Puts the first of `anchors` still in the list back where it was on screen.
	func restoreStoryListScrollPosition(_ anchors: [StoryListScrollAnchor]) {
		guard !anchors.isEmpty, let collectionView, let dataSource else {
			return
		}
		for anchor in anchors {
			guard let indexPath = dataSource.indexPath(for: anchor.article) else {
				continue
			}
			collectionView.layoutIfNeeded()
			guard let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else {
				return
			}
			let minimumOffsetY = -collectionView.adjustedContentInset.top
			let maximumOffsetY = max(minimumOffsetY, collectionView.contentSize.height + collectionView.adjustedContentInset.bottom - collectionView.bounds.height)
			let offsetY = min(max(frame.minY - anchor.distanceFromContentOffset, minimumOffsetY), maximumOffsetY)
			if abs(offsetY - collectionView.contentOffset.y) > 0.5 {
				collectionView.contentOffset = CGPoint(x: collectionView.contentOffset.x, y: offsetY)
			}
			return
		}
	}
}

// MARK: - Mark Read When Shown

private extension MainTimelineViewController {

	/// True while the reader can see the list: its scene is active, it is in a window (a tab that isn’t
	/// selected has none, nor a list under the full-screen article cover), it is the top of its navigation
	/// stack, and nothing is presented over it (the article cover is presented by the window’s root).
	var isListInView: Bool {
		guard isViewLoaded, let window = view.window, window.windowScene?.activationState == .foregroundActive else {
			return false
		}
		if let navigationController, navigationController.topViewController !== self {
			return false
		}
		// The Search tab’s search controller is presented by this list itself, and covers nothing.
		let presentedViewControllers = [presentedViewController, window.rootViewController?.presentedViewController].compactMap { $0 }
		return !presentedViewControllers.contains { !($0 is UISearchController) }
	}

	/// The part of the list not under the navigation bar, the toolbar or tab bar, or the keyboard,
	/// in the collection view’s coordinates.
	func visibleListRect(_ collectionView: UICollectionView) -> CGRect {
		var visibleRect = collectionView.bounds.inset(by: collectionView.adjustedContentInset)
		let keyboardTop = collectionView.convert(view.keyboardLayoutGuide.layoutFrame, from: view).minY
		if keyboardTop < visibleRect.maxY {
			visibleRect.size.height = max(0, keyboardTop - visibleRect.minY)
		}
		return visibleRect
	}

	/// Starts the clock for unread rows newly shown, drops it for rows no longer shown, and marks the rows
	/// shown for `MarkReadWhenShown.interval`. Called on scrolling, when the articles change, and when the
	/// list comes into view; one scheduled check covers a list that stays still.
	func updateRowsShown() {
		// Wireloom: during a push or pop, or the article cover’s presentation or dismissal (including a drag that
		// may be let go), no row counts as shown. Checked again when the transition ends, and when the list
		// appears again after the cover has gone (`viewDidAppear`).
		if let transitionCoordinator = navigationController?.transitionCoordinator ?? transitionCoordinator {
			stopTrackingRowsShown()
			guard !isRowsShownCheckWaitingForTransition else {
				return
			}
			let isQueued = transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
				self?.isRowsShownCheckWaitingForTransition = false
				self?.updateRowsShown()
			}
			isRowsShownCheckWaitingForTransition = isQueued
			return
		}
		// Wireloom: scrolling past marks nothing in Stories and Coverage Gaps, whatever the setting.
		guard markReadBehavior == .selectionAndShown, !isStoryList, isListInView, let collectionView, let dataSource else {
			stopTrackingRowsShown()
			return
		}
		let visibleRect = visibleListRect(collectionView)
		var shownArticles = [ArticleIdentityKey: Article]()
		for indexPath in collectionView.indexPathsForVisibleItems {
			guard let article = dataSource.itemIdentifier(for: indexPath), !article.status.read,
				  let rowFrame = collectionView.layoutAttributesForItem(at: indexPath)?.frame,
				  MarkReadWhenShown.isShown(rowFrame: rowFrame, visibleRect: visibleRect) else {
				continue
			}
			shownArticles[ArticleIdentityKey(article)] = article
		}
		let now = ProcessInfo.processInfo.systemUptime
		shownRowTracker.update(shownKeys: Set(shownArticles.keys), now: now)
		let articlesToMark = shownRowTracker.removeDueKeys(now: now).compactMap { shownArticles[$0] }
		scheduleShownRowsCheck()
		guard !articlesToMark.isEmpty else {
			return
		}
		// As marking on scroll did: the rows stay in the list. In Stories and Coverage Gaps every source’s article
		// in these rows’ stories is marked too, as Mark All as Read does, in one Undo.
		coordinator?.markAllAsRead(StoryReadMarking.articlesForMarkingListRead(articlesToMark, isStoryFeed: isStoryList))
	}

	/// The list is out of view or its contents are replaced: every row starts over when it is shown again.
	func stopTrackingRowsShown() {
		shownRowTracker.removeAll()
		scheduleShownRowsCheck()
	}

	/// One pending check, at the time the row shown longest is due. Moved only when that time changes.
	func scheduleShownRowsCheck() {
		let checkTime = shownRowTracker.nextDueTime
		guard checkTime != shownRowsCheckTime else {
			return
		}
		NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(checkRowsShown), object: nil)
		shownRowsCheckTime = checkTime
		guard let checkTime else {
			return
		}
		perform(#selector(checkRowsShown), with: nil, afterDelay: max(0, checkTime - ProcessInfo.processInfo.systemUptime))
	}

	@objc func checkRowsShown() {
		shownRowsCheckTime = nil
		updateRowsShown()
	}
}

// MARK: - Next Unread Footer

private extension MainTimelineViewController {

	/// The footer’s button shows when another feed or folder has unread articles.
	func updateNextUnreadFooter() {
		guard isViewLoaded else {
			return
		}
		var sidebarItem: SidebarItem?
		// Search results aren’t a feed or folder to move on from.
		if AppDefaults.timelineShowNextFeedButton, let coordinator, !coordinator.isSearching, let nextSidebarItem = coordinator.nextSidebarItemWithUnreadArticles(), nextSidebarItem.sidebarItemID != timelineFeed?.sidebarItemID {
			sidebarItem = nextSidebarItem
		}
		nextSidebarItemWithUnreadArticles = sidebarItem
		if sidebarItem == nil {
			isNextUnreadButtonFocused = false
		}
		updateVisibleNextUnreadFooters()
	}

	func updateVisibleNextUnreadFooters() {
		guard isViewLoaded, let collectionView else {
			return
		}
		for case let footerView as MainTimelineNextUnreadFooterView in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter) {
			configureNextUnreadFooter(footerView)
		}
	}

	var nextUnreadButtonKeyCommands: [UIKeyCommand] {
		let activateTitle = NSLocalizedString("Go to Next Feed or Folder", comment: "Keyboard command: activates the Next button after the last article")
		let unfocusTitle = NSLocalizedString("Back to Articles", comment: "Keyboard command: moves keyboard focus from the Next button back to the articles")
		let activateInputs = ["\r", " "]
		var keyCommands = activateInputs.map { KeyboardManager.createKeyCommand(title: activateTitle, action: "activateNextUnreadButton:", input: $0, modifiers: []) }
		keyCommands.append(KeyboardManager.createKeyCommand(title: unfocusTitle, action: "unfocusNextUnreadButton:", input: UIKeyCommand.inputEscape, modifiers: []))
		return keyCommands
	}

	/// Scrolls to the footer first, so its view exists, then to the button in it.
	func scrollNextUnreadButtonToVisible() {
		guard let collectionView, collectionView.numberOfSections > 0, let attributes = collectionView.layoutAttributesForSupplementaryElement(ofKind: UICollectionView.elementKindSectionFooter, at: IndexPath(item: 0, section: 0)) else {
			return
		}
		collectionView.scrollRectToVisible(CGRect(x: attributes.frame.minX, y: attributes.frame.minY, width: attributes.frame.width, height: 1), animated: false)
		collectionView.layoutIfNeeded()
		for case let footerView as MainTimelineNextUnreadFooterView in collectionView.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionFooter) {
			collectionView.scrollRectToVisible(footerView.convert(footerView.buttonFrame, to: collectionView), animated: true)
		}
	}

	func configureNextUnreadFooter(_ footerView: MainTimelineNextUnreadFooterView) {
		footerView.showsKeyboardFocus = isNextUnreadButtonFocused
		// “12 unread” only when unread counts are shown as numbers.
		let showUnreadCount = AppDefaults.unreadCountDisplay == .count
		guard let sidebarItem = nextSidebarItemWithUnreadArticles else {
			footerView.configureHidden(showSubtitle: showUnreadCount)
			return
		}
		let titleFormat = NSLocalizedString("Next: %@", comment: "Button after the last article: goes to the next feed or folder with unread articles")
		let subtitle = showUnreadCount ? AppDefaults.unreadCountDisplay.accessibilityText(for: sidebarItem.unreadCount) : nil
		footerView.configure(title: String(format: titleFormat, sidebarItem.nameForDisplay), subtitle: subtitle)
		footerView.action = { [weak self] in
			self?.selectNextSidebarItemWithUnreadArticles()
		}
	}

	func invalidateNextUnreadFooterSize() {
		guard let collectionView, collectionView.numberOfSections > 0 else {
			return
		}
		let context = UICollectionViewLayoutInvalidationContext()
		context.invalidateSupplementaryElements(ofKind: UICollectionView.elementKindSectionFooter, at: [IndexPath(item: 0, section: 0)])
		collectionView.collectionViewLayout.invalidateLayout(with: context)
	}

	func selectNextSidebarItemWithUnreadArticles() {
		guard let sidebarItem = nextSidebarItemWithUnreadArticles else {
			return
		}
		isNextUnreadButtonFocused = false
		coordinator?.selectFeed(sidebarItem, animations: [.navigation, .scroll])
	}
}

// MARK: - Thumbnails

private extension MainTimelineViewController {

	/// Reloads the visible cells for those articles.
	func thumbnailURLsDidChange(for articleIDs: Set<String>) {
		guard !articleIDs.isEmpty else {
			return
		}
		reloadCells(visibleArticles().filter { articleIDs.contains($0.articleID) })
	}

	func visibleArticles() -> [Article] {
		guard let collectionView, let dataSource else {
			return []
		}
		return collectionView.indexPathsForVisibleItems.compactMap { dataSource.itemIdentifier(for: $0) }
	}
}

// MARK: - Notifications API
private extension MainTimelineViewController {
	@objc dynamic func unreadCountDidChange(_ notification: Notification) {
		queueUpdateUI()
	}

	@objc func statusesDidChange(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: statusesDidChange")

		guard isViewLoaded, let collectionView, let dataSource else {
			return
		}
		guard let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String>, !articleIDs.isEmpty else {
			return
		}
		let indexPaths = collectionView.indexPathsForVisibleItems
		if indexPaths.count == 0 {
			return
		}

		var visibleUpdatedArticles = indexPaths.compactMap { dataSource.itemIdentifier(for: $0) }.filter { articleIDs.contains($0.articleID) }

		// The swiped row is updated in place, since a snapshot reload during the swipe animation triggers a UICollectionView
		// “unexpected removal of the current swipe occurrence’s mask view” error. A status change doesn’t change a row’s height.
		if let swipedArticleID, articleIDs.contains(swipedArticleID) {
			self.swipedArticleID = nil
			if let index = visibleUpdatedArticles.firstIndex(where: { $0.articleID == swipedArticleID }) {
				let swipedArticle = visibleUpdatedArticles.remove(at: index)
				if let indexPath = dataSource.indexPath(for: swipedArticle), let cell = collectionView.cellForItem(at: indexPath) as? MainTimelineCell {
					cell.cellData = configure(article: swipedArticle)
				}
			}
		}

		reloadCells(visibleUpdatedArticles)
	}

	@objc func handleFeedIconImageDidChange(_ notification: Notification) {
		Self.logger.debug("MainTimelineViewController: handleFeedIconImageDidChange")
		queueReloadIfVisibleArticleMightShowIcon(in: notification)
	}

	@objc func handleAuthorAvatarImageDidChange(_ notification: Notification) {
		Self.logger.debug("MainTimelineViewController: handleAuthorAvatarImageDidChange")
		queueReloadIfVisibleArticleMightShowIcon(in: notification)
	}

	@objc func handleGrayscaleIconsDidChange(_ notification: Notification) {
		Self.logger.debug("MainTimelineViewController: handleGrayscaleIconsDidChange")
		guard rowsUseIcons else {
			return
		}
		reloadVisibleCells()
	}

	@objc func timelineIconSizeDidChange(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: timelineIconSizeDidChange")
		if iconSize != AppDefaults.timelineIconSize {
			iconSize = AppDefaults.timelineIconSize
			reloadVisibleCells()
		}
	}

	@objc func timelineNumberOfLinesDidChange(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: timelineNumberOfLinesDidChange")
		if numberOfTextLines != AppDefaults.timelineNumberOfLines {
			numberOfTextLines = AppDefaults.timelineNumberOfLines
			reloadVisibleCells()
		}
	}

	@objc func handleMarkReadBehaviorDidChange(_ notification: Notification) {
		markReadBehavior = AppDefaults.markReadBehavior
	}

	/// Rows shown while this list’s scene was inactive start their clock now.
	@objc func sceneDidActivate(_ notification: Notification) {
		guard isViewLoaded, (notification.object as? UIScene) === view.window?.windowScene else {
			return
		}
		updateRowsShown()
		updateStoryListVisit()
	}

	@objc func sceneWillDeactivate(_ notification: Notification) {
		guard isViewLoaded, (notification.object as? UIScene) === view.window?.windowScene else {
			return
		}
		stopTrackingRowsShown()
		// Wireloom 1.2: an inactive app is not at the top of a story list.
		DispatchQueue.main.async { [weak self] in
			self?.updateStoryListVisit()
		}
	}

	/// The footer’s height depends on whether it shows an unread count.
	@objc func handleUnreadCountDisplaySettingDidChange(_ notification: Notification) {
		updateNextUnreadFooter()
		invalidateNextUnreadFooterSize()
	}

	@objc func handleTimelineThumbnailsDisplayDidChange(_ notification: Notification) {
		guard thumbnailsDisplay != AppDefaults.timelineThumbnailsDisplay else {
			return
		}
		thumbnailsDisplay = AppDefaults.timelineThumbnailsDisplay
		if thumbnailMode == nil {
			ArticleThumbnailFinder.shared.emptyHTMLThumbnailCache()
		}
		coordinator?.timelineRowSettingsDidChange() // Wireloom: with Feed Icons on Automatic, small thumbnails take the logo’s place
		reloadAllCells()
	}

	@objc func handleTimelineFadeReadArticlesDidChange(_ notification: Notification) {
		guard fadesReadArticles != AppDefaults.timelineFadeReadArticles else {
			return
		}
		fadesReadArticles = AppDefaults.timelineFadeReadArticles
		reloadVisibleCells()
	}

	@objc func handleTimelineFeedNameAndDateAboveTitleDidChange(_ notification: Notification) {
		guard feedNameAndDateAboveTitle != AppDefaults.timelineFeedNameAndDateAboveTitle else {
			return
		}
		feedNameAndDateAboveTitle = AppDefaults.timelineFeedNameAndDateAboveTitle
		reloadAllCells()
	}

	@objc func handleTimelineShowFullTitlesDidChange(_ notification: Notification) {
		guard showsFullTitles != AppDefaults.timelineShowFullTitles else {
			return
		}
		showsFullTitles = AppDefaults.timelineShowFullTitles
		reloadAllCells()
	}

	@objc func handleThumbnailDidBecomeAvailable(_ notification: Notification) {
		guard let thumbnailMode, let collectionView, let dataSource, let url = notification.userInfo?[ThumbnailDownloader.urlKey] as? String else {
			return
		}
		// The row’s height already allows for the thumbnail, so only the cell’s contents change.
		for indexPath in collectionView.indexPathsForVisibleItems {
			guard let article = dataSource.itemIdentifier(for: indexPath), timelineThumbnailURL(for: article, mode: thumbnailMode) == url, let cell = collectionView.cellForItem(at: indexPath) as? MainTimelineCell, let thumbnail = ThumbnailDownloader.shared.thumbnail(url: url, mode: thumbnailMode, feedName: article.feed?.nameForDisplay, articleTitle: article.title) else {
				continue
			}
			cell.thumbnail = thumbnail
		}
	}

	@objc func handleArticleThumbnailDownloadDidFail(_ notification: Notification) {
		guard thumbnailMode != nil, let articleIDs = notification.userInfo?[ArticleThumbnailFinder.articleIDsKey] as? Set<String> else {
			return
		}
		// Articles that used the failed URL now get their next source, or none.
		thumbnailURLsDidChange(for: articleIDsOfRowsShowingImages(of: articleIDs))
	}

	@objc func handleNetworkStatusDidChange(_ notification: Notification) {
		guard thumbnailMode != nil, ThumbnailDownloader.shared.networkAllowsDownloads else {
			return
		}
		// Thumbnails that couldn’t download while offline try again.
		reloadVisibleCells()
	}

	/// Wireloom: stories or lean labels changed, so coverage lines may have, and Coverage Gaps may have locked or unlocked.
	@objc func handleStoriesDidChange(_ note: Notification) {
		queueReloadAvailableCells()
		updateCoverageGapsScreen()
	}

	@objc func contentSizeCategoryDidChange(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: contentSizeCategoryDidChange")
		coordinator?.timelineRowSettingsDidChange() // Wireloom: accessibility text sizes have their own row layout
		reloadVisibleCells()
	}

	@objc func displayNameDidChange(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: displayNameDidChange")
		updateNavigationBarTitle(timelineFeed?.nameForDisplay ?? "")
	}

	@objc func willEnterForeground(_ note: Notification) {
		Self.logger.debug("MainTimelineViewController: willEnterForeground")
		queueUpdateUI()
		storyListWillEnterForeground()
	}

	@objc func handleLowMemory(_ note: Notification) {
		emptyTextSizerCaches()
	}

	@objc func handleAppDidGoToBackground(_ note: Notification) {
		emptyTextSizerCaches()
	}

	func emptyTextSizerCaches() {
		MultilineUILabelSizer.emptyCache()
		SingleLineUILabelSizer.emptyCache()
	}

}

extension MainTimelineViewController: UISearchControllerDelegate {

	func willPresentSearchController(_ searchController: UISearchController) {
		coordinator?.beginSearching()
		searchController.searchBar.showsScopeBar = !isSearchTab // Wireloom: the Search tab searches every article
	}

	func willDismissSearchController(_ searchController: UISearchController) {
		searchController.searchBar.showsScopeBar = false
		// Async to avoid iOS 26 UINavigationBar crashes during the search-bar dismissal
		// transition — endSearching() mutates the timeline and the navigation stack.
		DispatchQueue.main.async {
			self.coordinator?.endSearching()
			self.updateToolbar()
		}
	}
}

extension MainTimelineViewController: UISearchResultsUpdating {

	func updateSearchResults(for searchController: UISearchController) {
		let searchScope = SearchScope(rawValue: searchController.searchBar.selectedScopeButtonIndex)!
		searchArticles(searchController.searchBar.text!, searchScope)
	}

}

extension MainTimelineViewController: UISearchBarDelegate {
	func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) {
		let searchScope = SearchScope(rawValue: selectedScope)!
		searchArticles(searchBar.text!, searchScope)
	}
}

// MARK: Article Actions
extension MainTimelineViewController {
	func toggleRead(_ article: Article) {
		assert(coordinator != nil)
		coordinator?.toggleRead(article)
	}

	func toggleArticleReadStatusAction(_ article: Article) -> UIAction? {
		guard !article.status.read || article.isAvailableToMarkUnread else { return nil }

		let title = article.status.read ?
			NSLocalizedString("Mark as Unread", comment: "Command") :
			NSLocalizedString("Mark as Read", comment: "Command")
		let image = article.status.read ? Assets.Images.circleClosed : Assets.Images.circleOpen

		let action = UIAction(title: title, image: image) { [weak self] _ in
			// Post the accessibility announcement immediately so VoiceOver
			// doesn’t lag behind user actions.
			let announcement = article.status.read ?
				NSLocalizedString("Marked as Unread", comment: "Accessibility announcement") :
				NSLocalizedString("Marked as Read", comment: "Accessibility announcement")
			UIAccessibility.post(notification: .announcement, argument: announcement)

			DispatchQueue.main.asyncAfter(wallDeadline: .now() + 1.0) {
				self?.toggleRead(article)
			}
		}

		return action
	}

	func toggleStar(_ article: Article) {
		assert(coordinator != nil)
		coordinator?.toggleStar(article)
	}

	func toggleArticleStarStatusAction(_ article: Article) -> UIAction {

		let title = article.status.starred ?
			NSLocalizedString("Mark as Unstarred", comment: "Command") :
			NSLocalizedString("Mark as Starred", comment: "Command")
		let image = article.status.starred ? Assets.Images.starOpen : Assets.Images.starClosed

		let action = UIAction(title: title, image: image) { [weak self] _ in
			// Post the accessibility announcement immediately so VoiceOver
			// doesn’t lag behind user actions.
			let announcement = article.status.starred ?
				NSLocalizedString("Unstarred", comment: "Accessibility announcement") :
				NSLocalizedString("Starred", comment: "Starred")
			UIAccessibility.post(notification: .announcement, argument: announcement)

			DispatchQueue.main.asyncAfter(wallDeadline: .now() + 1.0) {
				self?.toggleStar(article)
			}
		}

		return action
	}

	// MARK: Saving a story (Wireloom 1.2)

	/// Saves the article’s story, or removes it from the saved stories.
	func toggleStorySaved(_ article: Article) {
		guard let story = StoryCoordinator.shared.story(for: article) else {
			return
		}
		let savedStories = SavedStories.shared
		savedStories.setSaved(!savedStories.isSaved(story), for: story)
	}

	/// The trailing swipe action of a Stories or Coverage Gaps row: Save, or Unsave. Nil in every other list,
	/// which keeps Star.
	func saveStorySwipeAction(_ article: Article) -> UIContextualAction? {
		guard isStoryList, let story = StoryCoordinator.shared.story(for: article) else {
			return nil
		}
		let isSaved = SavedStories.shared.isSaved(story)
		let title = isSaved ? StoryReadingStrings.unsaveTitle : StoryReadingStrings.saveTitle
		let action = UIContextualAction(style: .normal, title: title) { [weak self] _, _, completion in
			// Before the change, so VoiceOver doesn’t lag behind.
			let announcement = isSaved ? StoryReadingStrings.removedFromSavedAnnouncement : StoryReadingStrings.savedAnnouncement
			UIAccessibility.post(notification: .announcement, argument: announcement)

			self?.toggleStorySaved(article)
			// The swiped row is updated in place, as for Star: a snapshot reload during the swipe animation is an error.
			self?.reconfigureRowInPlace(article)
			completion(true)
		}
		// As Star and Unstar: the symbol shows what the row will be.
		action.image = UIImage(systemName: isSaved ? StoryReadingStrings.notSavedSymbolName : StoryReadingStrings.savedSymbolName)
		action.backgroundColor = Assets.Colors.primaryAccent
		return action
	}

	/// Shows the row’s new state at once, without a snapshot reload.
	private func reconfigureRowInPlace(_ article: Article) {
		guard let collectionView, let dataSource, let indexPath = dataSource.indexPath(for: article), let cell = collectionView.cellForItem(at: indexPath) as? MainTimelineCell else {
			return
		}
		cell.cellData = configure(article: article)
	}

	/// The row menu’s Save Story, or Remove from Saved and the Notify Me of Updates toggle, in a Stories or
	/// Coverage Gaps row. Nil in every other list, which keeps Star.
	func saveStoryMenuActions(_ article: Article) -> [UIAction]? {
		guard isStoryList, let story = StoryCoordinator.shared.story(for: article) else {
			return nil
		}
		let savedStories = SavedStories.shared
		let isSaved = savedStories.isSaved(story)
		let title = isSaved ? StoryReadingStrings.removeFromSavedTitle : StoryReadingStrings.saveStoryTitle
		let image = UIImage(systemName: isSaved ? StoryReadingStrings.removeFromSavedSymbolName : StoryReadingStrings.notSavedSymbolName)
		let saveAction = UIAction(title: title, image: image) { [weak self] _ in
			let announcement = isSaved ? StoryReadingStrings.removedFromSavedAnnouncement : StoryReadingStrings.savedAnnouncement
			UIAccessibility.post(notification: .announcement, argument: announcement)

			// After the menu has closed, as Star does.
			DispatchQueue.main.asyncAfter(wallDeadline: .now() + 1.0) {
				self?.toggleStorySaved(article)
			}
		}
		guard isSaved else {
			return [saveAction]
		}
		let notifies = savedStories.notifiesOfUpdates(story)
		let notifyImage = UIImage(systemName: StoryReadingStrings.notificationsSymbolName)
		let notifyAction = UIAction(title: StoryReadingStrings.notifyMeOfUpdatesTitle, image: notifyImage, state: notifies ? .on : .off) { _ in
			guard let story = StoryCoordinator.shared.story(for: article) else {
				return
			}
			SavedStories.shared.setNotifiesOfUpdates(!notifies, for: story)
		}
		return [saveAction, notifyAction]
	}

	func markAboveAsRead(_ article: Article) {
		assert(coordinator != nil)
		coordinator?.markAboveAsRead(article)
	}

	func canMarkAboveAsRead(for article: Article) -> Bool {
		assert(coordinator != nil)
		return coordinator?.canMarkAboveAsRead(for: article) ?? false
	}

	func markAboveAsReadAction(_ article: Article, indexPath: IndexPath) -> UIAction? {
		guard canMarkAboveAsRead(for: article), let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let title = NSLocalizedString("Mark Above as Read", comment: "Command")
		let image = Assets.Images.markAboveAsRead
		let action = UIAction(title: title, image: image) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView) { [weak self] in
				self?.markAboveAsRead(article)
			}
		}
		return action
	}

	func markBelowAsRead(_ article: Article) {
		assert(coordinator != nil)
		coordinator?.markBelowAsRead(article)
	}

	func canMarkBelowAsRead(for article: Article) -> Bool {
		assert(coordinator != nil)
		return coordinator?.canMarkBelowAsRead(for: article) ?? false
	}

	func markBelowAsReadAction(_ article: Article, indexPath: IndexPath) -> UIAction? {
		guard canMarkBelowAsRead(for: article), let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let title = NSLocalizedString("Mark Below as Read", comment: "Command")
		let image = Assets.Images.markBelowAsRead
		let action = UIAction(title: title, image: image) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView) { [weak self] in
				self?.markBelowAsRead(article)
			}
		}
		return action
	}

	func markAboveAsReadAlertAction(_ article: Article, indexPath: IndexPath, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard canMarkAboveAsRead(for: article), let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let title = NSLocalizedString("Mark Above as Read", comment: "Command")
		let cancel = {
			completion(true)
		}

		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView, cancelCompletion: cancel) { [weak self] in
				self?.markAboveAsRead(article)
				completion(true)
			}
		}
		return action
	}

	func markBelowAsReadAlertAction(_ article: Article, indexPath: IndexPath, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard canMarkBelowAsRead(for: article), let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let title = NSLocalizedString("Mark Below as Read", comment: "Command")
		let cancel = {
			completion(true)
		}

		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView, cancelCompletion: cancel) { [weak self] in
				self?.markBelowAsRead(article)
				completion(true)
			}
		}
		return action
	}

	func timelineFeedIsEqualTo(_ feed: Feed) -> Bool {
		assert(coordinator != nil)
		return coordinator?.timelineFeedIsEqualTo(feed) ?? false
	}

	func discloseFeed(_ feed: Feed, animations: Animations = []) {
		assert(coordinator != nil)
		coordinator?.discloseFeed(feed, animations: animations)
	}

	func discloseFeedAction(_ article: Article) -> UIAction? {
		guard let feed = article.feed,
			!timelineFeedIsEqualTo(feed) else { return nil }

		let title = NSLocalizedString("Go to Feed", comment: "Go to Feed")
		let action = UIAction(title: title, image: Assets.Images.openInSidebar) { [weak self] _ in
			self?.discloseFeed(feed, animations: [.scroll, .navigation])
		}
		return action
	}

	func discloseFeedAlertAction(_ article: Article, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard let feed = article.feed,
			!timelineFeedIsEqualTo(feed) else { return nil }

		let title = NSLocalizedString("Go to Feed", comment: "Go to Feed")
		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			self?.discloseFeed(feed, animations: [.scroll, .navigation])
			completion(true)
		}
		return action
	}

	func markAllAsRead(_ articles: ArticleArray) {
		assert(coordinator != nil)
		coordinator?.markAllAsReadInTimeline(articles)
	}

	func markAllInFeedAsReadAction(_ article: Article, indexPath: IndexPath) -> UIAction? {
		guard let feed = article.feed else {
			return nil
		}

		guard feed.unreadCount > 0, let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let localizedMenuText = NSLocalizedString("Mark All as Read in “%@”", comment: "Command")
		let title = NSString.localizedStringWithFormat(localizedMenuText as NSString, feed.nameForDisplay) as String

		let action = UIAction(title: title, image: Assets.Images.markAllAsRead) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView) { [weak self] in
				let articles = feed.fetchUnreadArticles()
				self?.markAllAsRead(Array(articles))
			}
		}
		return action
	}

	func markAllInFeedAsReadAlertAction(_ article: Article, indexPath: IndexPath, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard let feed = article.feed else {
			return nil
		}

		guard feed.unreadCount > 0, let collectionView, let contentView = collectionView.cellForItem(at: indexPath)?.contentView else {
			return nil
		}

		let localizedMenuText = NSLocalizedString("Mark All as Read in “%@”", comment: "Command")
		let title = NSString.localizedStringWithFormat(localizedMenuText as NSString, feed.nameForDisplay) as String
		let cancel = {
			completion(true)
		}

		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			MarkAsReadAlertController.confirm(self, confirmTitle: title, sourceType: contentView, cancelCompletion: cancel) { [weak self] in
				let articles = feed.fetchUnreadArticles()
				self?.markAllAsRead(Array(articles))
				completion(true)
			}
		}
		return action
	}

	func copyArticleURLAction(_ article: Article) -> UIAction? {
		guard let url = article.preferredURL else { return nil }
		let title = NSLocalizedString("Copy Article URL", comment: "Command")
		let action = UIAction(title: title, image: Assets.Images.copy) { _ in
			UIPasteboard.general.url = url
		}
		return action
	}

	func copyExternalURLAction(_ article: Article) -> UIAction? {
		guard let externalLink = article.externalLink, externalLink != article.preferredLink, let url = URL(string: externalLink) else { return nil }
		let title = NSLocalizedString("Copy External URL", comment: "Command")
		let action = UIAction(title: title, image: Assets.Images.copy) { _ in
			UIPasteboard.general.url = url
		}
		return action
	}

	func showBrowserForArticle(_ article: Article) {
		assert(coordinator != nil)
		coordinator?.showBrowserForArticle(article)
	}

	/// Wireloom: Summarize Article and, when the article’s story has two or more sources, Summarize Story.
	/// Choosing one selects the article, opens the AI Summary panel on that scope and starts.
	/// Empty while summaries are Disabled.
	func summarizeActions(_ article: Article) -> [UIAction] {
		let controller = StorySummaryController.shared
		guard controller.isEnabled, controller.canSummarize(article) else {
			return []
		}
		var actions = [UIAction]()
		actions.append(UIAction(title: StorySummaryStrings.summarizeArticleTitle, image: UIImage(systemName: SummarySymbol.summarize)) { [weak self] _ in
			self?.coordinator?.summarize(article, scope: .article)
		})
		if controller.summarizableStory(for: article) != nil {
			actions.append(UIAction(title: StorySummaryStrings.summarizeStoryTitle, image: UIImage(systemName: SummarySymbol.summarize)) { [weak self] _ in
				self?.coordinator?.summarize(article, scope: .story)
			})
		}
		return actions
	}

	func openInBrowserAction(_ article: Article) -> UIAction? {
		guard article.preferredURL != nil else {
			return nil
		}
		let title = NSLocalizedString("Open in Browser", comment: "Command")
		let action = UIAction(title: title, image: Assets.Images.safari) { [weak self] _ in
			self?.showBrowserForArticle(article)
		}
		return action
	}

	func openInBrowserAlertAction(_ article: Article, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard article.preferredURL != nil else {
			return nil
		}

		let title = NSLocalizedString("Open in Browser", comment: "Command")
		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			self?.showBrowserForArticle(article)
			completion(true)
		}
		return action
	}

	func shareDialogForTableCell(indexPath: IndexPath, url: URL, title: String?) {
		let activityViewController = UIActivityViewController(url: url, title: title, applicationActivities: nil)

		guard let collectionView, let cell = collectionView.cellForItem(at: indexPath) else {
			return
		}
		let popoverController = activityViewController.popoverPresentationController
		popoverController?.sourceView = cell
		popoverController?.sourceRect = CGRect(x: 0, y: 0, width: cell.frame.size.width, height: cell.frame.size.height)

		present(activityViewController, animated: true)
	}

	func shareAction(_ article: Article, indexPath: IndexPath) -> UIAction? {
		guard let url = article.preferredURL else { return nil }
		let title = NSLocalizedString("Share", comment: "Share button")
		let action = UIAction(title: title, image: Assets.Images.share) { [weak self] _ in
			self?.shareDialogForTableCell(indexPath: indexPath, url: url, title: article.title)
		}
		return action
	}

	func shareAlertAction(_ article: Article, indexPath: IndexPath, completion: @escaping (Bool) -> Void) -> UIAlertAction? {
		guard let url = article.preferredURL else { return nil }
		let title = NSLocalizedString("Share", comment: "Share button")
		let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
			completion(true)
			self?.shareDialogForTableCell(indexPath: indexPath, url: url, title: article.title)
		}
		return action
	}
}
