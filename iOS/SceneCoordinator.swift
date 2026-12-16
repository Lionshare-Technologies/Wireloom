//
//  NavigationModelController.swift
//  NetNewsWire-iOS
//
//  Created by Maurice Parker on 4/21/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit
import os
import UserNotifications
import Account
import Articles
import ErrorLog
import RSCore
import RSTree
import SafariServices
import SwiftUI
import Images
import StorySummarizer

enum SearchScope: Int {
	case timeline = 0
	case global = 1
}

enum ShowFeedName {
	case none
	case byline
	case feed
}

struct SidebarItemNode: Hashable, Sendable {
	let node: Node
	let sidebarItemID: SidebarItemIdentifier
	let folderID: Int? // Identifies this folder (nil if not a folder)
	let parentFolderID: Int?

	@MainActor init(_ node: Node) {
		self.node = node
		self.sidebarItemID = (node.representedObject as! SidebarItem).sidebarItemID!
		self.folderID = (node.representedObject as? Folder)?.folderID
		self.parentFolderID = (node.parent?.representedObject as? Folder)?.folderID
	}

	nonisolated func hash(into hasher: inout Hasher) {
		hasher.combine(sidebarItemID)
		hasher.combine(folderID)
		hasher.combine(parentFolderID)
	}

	nonisolated static func == (lhs: SidebarItemNode, rhs: SidebarItemNode) -> Bool {
		lhs.sidebarItemID == rhs.sidebarItemID && lhs.folderID == rhs.folderID && lhs.parentFolderID == rhs.parentFolderID
	}
}

@MainActor final class SceneCoordinator: NSObject, UndoableCommandRunner {
	var undoableCommands = [UndoableCommand]()
	var undoManager: UndoManager? {
		return rootSplitViewController.undoManager
	}

	private var activityManager = ActivityManager()

	/// Wireloom: the tab layout’s router. Nil in the classic layout.
	weak var router: SceneRouter?

	/// Wireloom: always `.feeds` in the classic layout.
	let role: CoordinatorRole

	private var rootSplitViewController: RootSplitViewController!

	private var mainFeedCollectionViewController: MainFeedCollectionViewController!
	private var mainTimelineViewController: MainTimelineViewController?
	private var articleViewController: ArticleViewController?

	private let fetchAndMergeArticlesQueue = CoalescingQueue(name: "Fetch and Merge Articles", interval: 0.5)
	private let rebuildBackingStoresQueue = CoalescingQueue(name: "Rebuild The Backing Stores", interval: 0.5)
	private let saveColumnWidthsQueue = CoalescingQueue(name: "Save Column Widths", interval: 0.5)
	private var fetchSerialNumber = 0
	private let fetchRequestQueue = FetchRequestQueue()

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "SceneCoordinator")

	// Which Containers are expanded
	private var expandedContainers = Set<ContainerIdentifier>()

	// Which Containers used to be expanded. Reset by rebuilding the sidebar.
	private var lastExpandedContainers = Set<ContainerIdentifier>()

	/// Wireloom: in the tab layout one instance is shared by every coordinator, and only the Feeds role saves it.
	private let hidingReadArticlesState: HidingReadArticlesState

	private(set) var preSearchTimelineFeed: SidebarItem?
	private var lastSearchString = ""
	private var lastSearchScope: SearchScope?
	private(set) var isSearching: Bool = false
	private var savedSearchArticles: ArticleArray?
	private var savedSearchArticleIDs: Set<String>?
	private var isRestoringState = false
	private var hasStartedTabRole = false // Wireloom

	/// Wireloom: the tab bar’s view moving along with a push or pop (`moveTabBar`).
	private struct TabBarTransition {
		let serialNumber: Int
		let isHiding: Bool
		weak var transitionCoordinator: (any UIViewControllerTransitionCoordinator)?
	}

	/// Wireloom: nil when the tab bar is at rest.
	private var tabBarTransition: TabBarTransition?
	private var tabBarTransitionSerialNumber = 0

	var isTimelineViewControllerPending = false
	var isArticleViewControllerPending = false

	/// `Bool` to track whether a refresh is scheduled.
	private var isNavigationBarSubtitleRefreshScheduled: Bool = false

	private(set) var sortDirection = AppDefaults.timelineSortDirection {
		didSet {
			if sortDirection != oldValue {
				sortParametersDidChange()
			}
		}
	}

	private(set) var groupByFeed = AppDefaults.timelineGroupByFeed {
		didSet {
			if groupByFeed != oldValue {
				sortParametersDidChange()
			}
		}
	}

	var prefersStatusBarHidden = false

	private let treeControllerDelegate = SidebarTreeControllerDelegate()
	private let treeController: TreeController

	var stateRestorationActivity: NSUserActivity {
		activityManager.stateRestorationActivity
	}

	var isNavigationDisabled = false

	var isRootSplitCollapsed: Bool {
		return rootSplitViewController.isCollapsed
	}

	// In collapsed mode, the article view is in the window only while it’s on top of the navigation stack.
	var isArticleViewControllerShowing: Bool {
		articleViewController?.viewIfLoaded?.window != nil
	}

	var isReadFeedsFiltered: Bool {
		return treeControllerDelegate.isReadFiltered
	}

	var isReadArticlesFiltered: Bool {
		guard let sidebarItemID = timelineFeed?.sidebarItemID else {
			return false
		}
		return hidingReadArticlesState.isHidingReadArticles(for: sidebarItemID)
	}

	var timelineDefaultReadFilterType: ReadFilterType {
		return timelineFeed?.defaultReadFilterType ?? .none
	}

	var rootNode: Node {
		return treeController.rootNode
	}

	// At some point we should refactor the current Feed IndexPath out and only use the timeline feed
	private(set) var currentFeedIndexPath: IndexPath?

	var timelineIconImage: IconImage? {
		guard let timelineFeed = timelineFeed else {
			return nil
		}
		return IconImageCache.shared.imageForFeed(timelineFeed)
	}

	private var exceptionArticleFetcher: ArticleFetcher?
	private(set) var timelineFeed: SidebarItem? {
		didSet {
			mainTimelineViewController?.updateNavigationBarTitle(timelineFeed?.nameForDisplay ?? "")
			updateNavigationBarSubtitles(nil)
		}
	}

	private(set) var showFeedNames = ShowFeedName.none
	private(set) var showIcons = false

	/// Wireloom: what Feed Icons’ Automatic decides for this timeline, before thumbnails are considered. Set by `updateShowNamesAndIcons()`.
	private var automaticShowsIcons = false

	/// Wireloom: true at accessibility text sizes, where rows are stacked: the logo above the text and the picture
	/// below it. That layout is as it always was, so the Thumbnails setting doesn’t affect its logo and it has no stand-in logo.
	var usesStackedTimelineLayout: Bool {
		UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
	}

	/// Wireloom: the Thumbnails setting as the row layouts see it for deciding the logo.
	private var thumbnailsDisplayForLogo: TimelineThumbnailsDisplay {
		usesStackedTimelineLayout ? .none : AppDefaults.timelineThumbnailsDisplay
	}

	/// Wireloom: which of the nine row layouts a row of the timeline has. The one place it is decided on iOS,
	/// for the regular layout. See TimelineRowLayout.swift.
	func timelineRowLayout(hasPicture: Bool) -> TimelineRowLayout {
		TimelineRowLayout.layout(thumbnails: AppDefaults.timelineThumbnailsDisplay, feedIcons: AppDefaults.timelineFeedIconsDisplay, isStoryList: SmartFeedsController.shared.isStoryFeed(timelineFeed), automaticShowsLogo: automaticShowsIcons, hasPicture: hasPicture)
	}

	/// Wireloom: true when the timeline needs its feeds’ icons: for the logo at a row’s top left (`showIcons`),
	/// or to stand in for a missing picture in a row’s thumbnail slot.
	var timelineRowsUseIcons: Bool {
		if showIcons {
			return true
		}
		if usesStackedTimelineLayout {
			return false
		}
		return TimelineRowLayout.usesStandInLogo(thumbnails: AppDefaults.timelineThumbnailsDisplay, feedIcons: AppDefaults.timelineFeedIconsDisplay, isStoryList: SmartFeedsController.shared.isStoryFeed(timelineFeed), automaticShowsLogo: automaticShowsIcons)
	}

	/// Wireloom: for the timeline to call when the Thumbnails setting or the text size changes,
	/// since with Feed Icons on Automatic either can change whether rows show a logo.
	func timelineRowSettingsDidChange() {
		updateShowNamesAndIcons()
	}

	var prevFeedIndexPath: IndexPath? {
		guard let indexPath = currentFeedIndexPath else {
			return nil
		}

		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot

		let prevIndexPath: IndexPath? = {
			if indexPath.row - 1 < 0 {
				for i in (0..<indexPath.section).reversed() {
					let numberOfItems = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[i])
					if numberOfItems > 0 {
						return IndexPath(row: numberOfItems - 1, section: i)
					}
				}
				return nil
			} else {
				return IndexPath(row: indexPath.row - 1, section: indexPath.section)
			}
		}()

		return prevIndexPath
	}

	var nextFeedIndexPath: IndexPath? {
		guard let indexPath = currentFeedIndexPath else {
			return nil
		}

		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		let numberOfSections = snapshot.numberOfSections

		let nextIndexPath: IndexPath? = {
			let numberOfItems = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[indexPath.section])
			if indexPath.row + 1 >= numberOfItems {
				for i in indexPath.section + 1..<numberOfSections {
					let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[i])
					if count > 0 {
						return IndexPath(row: 0, section: i)
					}
				}
				return nil
			} else {
				return IndexPath(row: indexPath.row + 1, section: indexPath.section)
			}
		}()

		return nextIndexPath
	}

	var isPrevArticleAvailable: Bool {
		guard let articleRow = currentArticleRow else {
			return false
		}
		return articleRow > 0
	}

	var isNextArticleAvailable: Bool {
		guard let articleRow = currentArticleRow else {
			return false
		}
		return articleRow + 1 < articles.count
	}

	var prevArticle: Article? {
		guard isPrevArticleAvailable, let articleRow = currentArticleRow else {
			return nil
		}
		return articles[articleRow - 1]
	}

	var nextArticle: Article? {
		guard isNextArticleAvailable, let articleRow = currentArticleRow else {
			return nil
		}
		return articles[articleRow + 1]
	}

	var firstUnreadArticleIndexPath: IndexPath? {
		for (row, article) in articles.enumerated() {
			if !article.status.read {
				return IndexPath(row: row, section: 0)
			}
		}
		return nil
	}

	var currentArticle: Article? {
		didSet {
			if role.writesSavedState { // Wireloom: only the Feeds role saves the selection
				if let article = currentArticle {
					AppDefaults.selectedArticle = ArticleSpecifier(article: article)
				} else {
					AppDefaults.selectedArticle = nil
				}
			}
			if oldValue?.articleID != currentArticle?.articleID || oldValue?.accountID != currentArticle?.accountID {
				storySourceArticle = nil // Wireloom: the article view shows the current article again
			}
		}
	}

	/// Wireloom: another source of the current article’s story, shown in the article view in place of the
	/// current article. It is chosen in the article’s Coverage section while the timeline is Stories or
	/// Coverage Gaps. The timeline, its selected row and `currentArticle` stay as they are.
	private(set) var storySourceArticle: Article?

	/// Wireloom: the article in the article view, which the commands for the article being read act on.
	var articleForArticleCommands: Article? {
		ArticleCommandTarget.article(selected: currentArticle, storySource: storySourceArticle)
	}

	private(set) var articles = ArticleArray() {
		didSet {
			articleDictionaryNeedsUpdate = true
		}
	}

	private var articleDictionaryNeedsUpdate = true
	private var _idToArticleDictionary = [String: Article]()
	private var idToArticleDictionary: [String: Article] {
		if articleDictionaryNeedsUpdate {
			rebuildArticleDictionaries()
		}
		return _idToArticleDictionary
	}

	private var currentArticleRow: Int? {
		guard let article = currentArticle else {
			return nil
		}
		return articles.firstIndex(of: article)
	}

	var isTimelineUnreadAvailable: Bool {
		return timelineUnreadCount > 0
	}

	var isNextUnreadAvailable: Bool {
		// Wireloom: outside the Feeds role Next Unread stays in this list.
		if !role.isFeeds {
			if timelineUnreadCount == 1, let article = currentArticle, !article.status.read {
				return false
			}
			return timelineUnreadCount > 0
		}
		// Return false when the only unread article is the selected article.
		// With nothing selected — e.g. the collapsed timeline — this falls through to "is there any unread at all".
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5008>
		if AccountManager.shared.unreadCount == 1, let article = currentArticle, !article.status.read {
			return false
		}
		return AccountManager.shared.unreadCount > 0
	}

	var timelineUnreadCount: Int = 0 {
		didSet {
			updateNavigationBarSubtitles(nil)
		}
	}

	private var isTimelineUnreadCountSubtitleShown: Bool {
		timelineFeed != nil && timelineUnreadCount > 0 && AppDefaults.unreadCountDisplay == .count
	}

	private static let minimumTimelineWidth: CGFloat = 280
	private static let maximumTimelineWidth: CGFloat = 440

	private static func clampTimelineWidth(_ width: CGFloat) -> CGFloat {
		if width < minimumTimelineWidth {
			return minimumTimelineWidth
		}
		if width > maximumTimelineWidth {
			return maximumTimelineWidth
		}
		return width
	}

	private static let minimumSidebarWidth: CGFloat = 300
	private static let maximumSidebarWidth: CGFloat = 500

	private static func clampSidebarWidth(_ width: CGFloat) -> CGFloat {
		if width < minimumSidebarWidth {
			return minimumSidebarWidth
		}
		if width > maximumSidebarWidth {
			return maximumSidebarWidth
		}
		return width
	}

	/// Wireloom: `role`, `hiddenFeedsList` and `hidingReadArticlesState` are for the tab layout. The Feeds role
	/// uses the storyboard’s three columns. The other roles use a two-column split view from `TimelineSplitFactory`
	/// (timeline primary, article secondary) and its `hiddenFeedsList`, which is never shown.
	init(rootSplitViewController: RootSplitViewController, role: CoordinatorRole = .feeds, hiddenFeedsList: MainFeedCollectionViewController? = nil, hidingReadArticlesState: HidingReadArticlesState? = nil) {
		self.role = role
		self.hidingReadArticlesState = hidingReadArticlesState ?? HidingReadArticlesState()
		self.rootSplitViewController = rootSplitViewController
		if role.isFeeds {
			self.rootSplitViewController.minimumPrimaryColumnWidth = SceneCoordinator.minimumSidebarWidth
			self.rootSplitViewController.maximumPrimaryColumnWidth = SceneCoordinator.maximumSidebarWidth
			self.rootSplitViewController.minimumSupplementaryColumnWidth = SceneCoordinator.minimumTimelineWidth
			self.rootSplitViewController.maximumSupplementaryColumnWidth = SceneCoordinator.maximumTimelineWidth
			let restoredTimelineWidth: CGFloat
			if let savedTimelineWidth = AppDefaults.timelineWidth {
				restoredTimelineWidth = CGFloat(savedTimelineWidth)
			} else {
				restoredTimelineWidth = 400
			}
			self.rootSplitViewController.preferredSupplementaryColumnWidth = Self.clampTimelineWidth(restoredTimelineWidth)
			if let savedSidebarWidth = AppDefaults.sidebarWidth {
				self.rootSplitViewController.preferredPrimaryColumnWidth = Self.clampSidebarWidth(CGFloat(savedSidebarWidth))
			}
		} else {
			// Wireloom: the timeline is the primary column, at a fixed width that isn’t saved.
			self.rootSplitViewController.minimumPrimaryColumnWidth = SceneCoordinator.minimumTimelineWidth
			self.rootSplitViewController.maximumPrimaryColumnWidth = SceneCoordinator.maximumTimelineWidth
			self.rootSplitViewController.preferredPrimaryColumnWidth = TimelineSplitFactory.listWidth
		}
		self.rootSplitViewController.preferredSplitBehavior = .tile

		// Wireloom: which rows the feeds list has. The tree is built when the tree controller is created.
		switch role {
		case .feeds:
			if SceneRouter.isTabLayout {
				let smartFeeds = SmartFeedsController.shared
				treeControllerDelegate.excludedSmartFeedIDs = Set([smartFeeds.storiesFeed.sidebarItemID, smartFeeds.coverageGapsFeed.sidebarItemID].compactMap { $0 })
			}
		case .pinned(let smartFeed):
			treeControllerDelegate.onlySmartFeed = smartFeed
		case .search:
			treeControllerDelegate.isTreeEmpty = true
		}

		self.treeController = TreeController(delegate: treeControllerDelegate)

		super.init()

		if role.isFeeds {
			self.mainFeedCollectionViewController = rootSplitViewController.viewController(for: .primary) as? MainFeedCollectionViewController
		} else {
			self.mainFeedCollectionViewController = hiddenFeedsList
		}
		self.mainFeedCollectionViewController.coordinator = self
		self.mainFeedCollectionViewController?.navigationController?.delegate = self
		updateNavigationBarSubtitles(nil)

		let timelineColumn: UISplitViewController.Column = role.isFeeds ? .supplementary : .primary
		self.mainTimelineViewController = rootSplitViewController.viewController(for: timelineColumn) as? MainTimelineViewController
		self.mainTimelineViewController?.coordinator = self
		self.mainTimelineViewController?.navigationController?.delegate = self

		self.articleViewController = rootSplitViewController.viewController(for: .secondary) as? ArticleViewController
		self.articleViewController?.coordinator = self
		self.articleViewController?.navigationController?.delegate = self
		configureNativeTabBarHiding()

		for sectionNode in treeController.rootNode.childNodes {
			markExpanded(sectionNode)
		}

		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDidInitialize(_:)), name: .UnreadCountDidInitialize, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDidChange(_:)), name: .UnreadCountDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(containerChildrenDidChange(_:)), name: .ChildrenDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(displayNameDidChange(_:)), name: .DisplayNameDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountStateDidChange(_:)), name: .AccountStateDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(userDidAddAccount(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(userDidDeleteAccount(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(userDidAddFeed(_:)), name: .UserDidAddFeed, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountDidDownloadArticles(_:)), name: .AccountDidDownloadArticles, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(willEnterForeground(_:)), name: UIApplication.willEnterForegroundNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(importDownloadedTheme(_:)), name: .didEndDownloadingTheme, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(themeDownloadDidFail(_:)), name: .didFailToImportThemeWithError, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(updateNavigationBarSubtitles(_:)), name: .progressInfoDidChange, object: CombinedRefreshProgress.shared)
		NotificationCenter.default.addObserver(self, selector: #selector(handleUnreadCountDisplaySettingDidChange(_:)), name: .unreadCountDisplaySettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTimelineFeedIconsDisplayDidChange(_:)), name: .timelineFeedIconsDisplayDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSidebarSmartFeedsVisibilityDidChange(_:)), name: .sidebarSmartFeedsVisibilityDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoriesDidChange(_:)), name: .StoriesDidChange, object: nil)

		NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
			Task { @MainActor in
				self?.userDefaultsDidChange()
			}
		}
	}

	func restoreWindowState(restoreSelection: Bool) {
		Self.logger.debug("SceneCoordinator: restoreWindowState")

		let stateInfo = StateRestorationInfo()

		isRestoringState = true

		if AppDefaults.isFirstRun {
			// Expand top-level items on first run.
			for sectionNode in treeController.rootNode.childNodes {
				markExpanded(sectionNode)
			}
			saveExpandedContainers()
		} else {
			expandedContainers = stateInfo.expandedContainers
		}

		hidingReadArticlesState.copy(from: stateInfo)

		// Ensure the view is loaded so dataSource is initialized before rebuilding
		_ = mainFeedCollectionViewController.view

		rebuildBackingStores(initialLoad: true)

		// You can’t assign the Feeds Read Filter until we’ve built the backing stores at least once or there is nothing
		// for state restoration to work with while we are waiting for the unread counts to initialize.
		treeControllerDelegate.isReadFiltered = stateInfo.hideReadFeeds

		guard restoreSelection else {
			isRestoringState = false
			return
		}

		restoreSelectedSidebarItemAndArticle(stateInfo)
	}

	/// Wireloom: the tab layout restores the Feeds tab’s selection the first time the tab is on screen,
	/// after `restoreWindowState(restoreSelection: false)` at launch.
	func restoreSelection(_ stateInfo: StateRestorationInfo) {
		isRestoringState = true
		restoreSelectedSidebarItemAndArticle(stateInfo)
	}

	private func restoreSelectedSidebarItemAndArticle(_ stateInfo: StateRestorationInfo) {
		guard let selectedSidebarItem = stateInfo.selectedSidebarItem else {
			// Wireloom: first launch selects Stories. In the tab layout Stories is its own tab, so the Feeds tab selects nothing.
			if AppDefaults.isFirstRun && router == nil {
				selectDefaultSmartFeedDuringRestoration()
			} else {
				isRestoringState = false
			}
			return
		}

		guard let sidebarItemNode = nodeFor(sidebarItemID: selectedSidebarItem),
			  let indexPath = indexPathFor(sidebarItemNode) else {
			// Wireloom: a smart feed that is now hidden gives way to Stories. Not in the tab layout (see above).
			if SmartFeedsController.shared.find(by: selectedSidebarItem) != nil && router == nil {
				selectDefaultSmartFeedDuringRestoration()
			} else {
				isRestoringState = false
			}
			return
		}
		selectSidebarItem(indexPath: indexPath, animations: []) {
			self.restoreSelectedArticle(stateInfo)
		}
	}

	/// Wireloom: selects Stories, or else the first shown smart feed that lists articles.
	private func selectDefaultSmartFeedDuringRestoration() {
		guard let defaultSelection = SmartFeedsController.shared.defaultSelection,
			  let indexPath = indexPathFor(defaultSelection as AnyObject) else {
			isRestoringState = false
			return
		}
		selectSidebarItem(indexPath: indexPath, animations: []) {
			self.isRestoringState = false
		}
	}

	private func restoreSelectedArticle(_ stateInfo: StateRestorationInfo) {
		defer {
			isRestoringState = false
		}

		guard let articleSpecifier = stateInfo.selectedArticle else {
			return
		}

		let article = articles.article(matching: articleSpecifier) ??
		AccountManager.shared.fetchArticle(accountID: articleSpecifier.accountID,
										   articleID: articleSpecifier.articleID)

		if let article {
			// Disable animation since this function runs only during state restoration on launch.
			UIView.performWithoutAnimation {
				selectArticle(article, isShowingExtractedArticle: stateInfo.isShowingExtractedArticle, articleWindowScrollY: stateInfo.articleWindowScrollY)
			}
		}
	}

	func handle(_ activity: NSUserActivity) {
		guard let activityType = ActivityType(rawValue: activity.activityType) else {
			return
		}

		// Add Feed just presents a sheet — unlike the activities below, it doesn’t navigate,
		// so it must not clear the current selection.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4352>
		if activityType == .addFeedIntent {
			showAddFeed()
			return
		}

		selectSidebarItem(indexPath: nil) {
			switch activityType {
			case .selectFeed:
				self.handleSelectFeed(activity.userInfo)
			case .nextUnread:
				self.selectFirstUnreadInAllUnread()
			case .readArticle:
				self.handleReadArticle(activity.userInfo)
			case .restoration, .addFeedIntent:
				break
			}
		}
	}

	func handle(_ response: UNNotificationResponse) {
		let userInfo = response.notification.request.content.userInfo
		handleReadArticle(userInfo)
	}

	/// Wireloom: shows an article chosen in the article view’s Coverage section.
	func showArticle(withPath articlePathUserInfo: [AnyHashable: Any]) {
		handleReadArticle([UserInfoKey.articlePath: articlePathUserInfo])
	}

	/// Wireloom: shows the article of a source chosen in the article view’s Coverage section.
	/// In Stories and Coverage Gaps only the article view changes: the timeline and its selected row stay as they are.
	func showCoverageSource(_ sourceArticle: Article) {
		let isStoryList = SmartFeedsController.shared.isStoryFeed(timelineFeed)
		switch StorySourceChoice.choice(isStoryList: isStoryList, rowArticle: currentArticle, sourceArticle: sourceArticle) {
		case .goToArticle:
			showArticle(withPath: sourceArticle.pathUserInfo)
		case .showRowArticle:
			showCurrentArticleInArticleView()
		case .showInArticlePane:
			storySourceArticle = sourceArticle
			activityManager.reading(feed: timelineFeed, article: sourceArticle)
			// Opening an article marks it read.
			markArticles(Set([sourceArticle]), statusKey: .read, flag: true)
			articleViewController?.article = sourceArticle
		}
	}

	// MARK: AI Summary (Wireloom)

	/// True when the article in the article view is shown from the Stories or Coverage Gaps list:
	/// a press on Summarize then opens on Story. Search results are another list.
	var isArticleShownFromStoryList: Bool {
		!isSearching && SmartFeedsController.shared.isStoryFeed(timelineFeed)
	}

	/// Summarize Article and Summarize Story from the keyboard and the article’s Coverage section:
	/// opens the AI Summary panel on `scope` for the article in the article view, and starts it.
	func summarizeCurrentArticle(_ scope: SummaryScope) {
		guard articleForArticleCommands != nil else {
			return
		}
		articleViewController?.summarize(scope)
	}

	/// Summarize Article and Summarize Story from a timeline row’s menu: selects the article,
	/// opens the AI Summary panel on `scope` and starts it.
	func summarize(_ article: Article, scope: SummaryScope) {
		selectArticle(article, animations: [.scroll, .select, .navigation])
		articleViewController?.summarize(scope)
	}

	/// Opens Settings on the Stories screen.
	func showStoriesSettings() {
		// Wireloom: in the tab layout the coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showStoriesSettings()
			return
		}
		let settingsView = SettingsView(presentingParentController: rootSplitViewController, opensStories: true)
		let hostingController = UIHostingController(rootView: settingsView)
		hostingController.modalPresentationStyle = .formSheet
		rootSplitViewController.present(hostingController, animated: true)
	}

	// MARK: Coverage Gaps (Wireloom)

	/// True when the article in the article view is shown from the Coverage Gaps list: it then
	/// starts with the gap card (Coverage Gaps design 8.1). Search results are another list.
	var isArticleShownFromCoverageGaps: Bool {
		!isSearching && SmartFeedsController.shared.isCoverageGapsFeed(timelineFeed)
	}

	/// Show Coverage Gap from the article’s Coverage section or gap card: the panel, anchored
	/// to `sourceRect` in `sourceView` when the page gave the link’s rectangle.
	func showCoverageGapForCurrentArticle(from sourceRect: CGRect?, in sourceView: UIView?) {
		articleViewController?.showCoverageGap(from: sourceRect, in: sourceView)
	}

	/// Show Coverage Gap from a timeline row’s menu or its VoiceOver action: selects the
	/// article, which opens it, then opens the panel (Coverage Gaps design 7.2).
	func showCoverageGap(for article: Article) {
		selectArticle(article, animations: [.scroll, .select, .navigation])
		articleViewController?.showCoverageGap(from: nil, in: nil)
	}

	/// Your Feeds by Side, from the panel and the sidebar’s Coverage Gaps menu: a sheet (design 4.4).
	func showFeedsBySide() {
		let presenter = topPresentingViewController
		var dismissSheet: () -> Void = {}
		let sheetView = FeedMixSheet(mix: CoverageGapModel.shared.feedMix, labelFeeds: { [weak self] in
			dismissSheet()
			self?.showFeedLeanLabelsAfterDelay()
		}, close: {
			dismissSheet()
		})
		let hostingController = UIHostingController(rootView: sheetView)
		dismissSheet = { [weak hostingController] in
			hostingController?.dismiss(animated: true)
		}
		hostingController.modalPresentationStyle = .formSheet
		if let sheet = hostingController.sheetPresentationController {
			sheet.detents = [.medium(), .large()]
			sheet.prefersGrabberVisible = true
		}
		presenter.present(hostingController, animated: true)
	}

	/// Label Feeds…: Feed Lean Labels in a sheet, showing only the feeds with no label when there are any (design 4.3).
	func showFeedLeanLabels() {
		let showsOnlyUnlabelled = CoverageGapModel.shared.feedMix.unlabelledCount > 0
		let labelsView = CoverageGapLabelFeedsSheet(showsOnlyUnlabelled: showsOnlyUnlabelled)
		let hostingController = UIHostingController(rootView: labelsView)
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize
		topPresentingViewController.present(hostingController, animated: true)
	}

	/// Search for This Story: the search field, searching every article for `searchText` (decision 12).
	func searchAllArticles(for searchText: String) {
		// Wireloom: in the tab layout searching is the Search tab’s.
		if let router {
			router.showSearch(for: searchText)
			return
		}
		selectSidebarItem(indexPath: nil) {
			self.rootSplitViewController.showColumn(.supplementary)
			DispatchQueue.main.async {
				self.mainTimelineViewController?.showSearchAll(for: searchText)
			}
		}
	}

	/// The view controller to present a sheet from: whatever is on top.
	private var topPresentingViewController: UIViewController {
		var presenter: UIViewController = presentationBase
		while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
			presenter = presented
		}
		return presenter
	}

	/// Wireloom: where the search for the frontmost controller starts. In the tab layout that is the
	/// tab bar controller, so a sheet can go over any tab, even when this coordinator’s tab isn’t on screen.
	private var presentationBase: UIViewController {
		if let tabBarController = router?.tabBarController {
			return tabBarController
		}
		return rootSplitViewController
	}

	/// Wireloom: false while another tab is selected. A coordinator that isn’t on screen doesn’t navigate.
	private var isOnScreen: Bool {
		rootSplitViewController.viewIfLoaded?.window != nil
	}

	/// After Your Feeds by Side has gone.
	private func showFeedLeanLabelsAfterDelay() {
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
			self?.showFeedLeanLabels()
		}
	}

	/// Wireloom: puts the current article back in the article view when it shows another source.
	private func showCurrentArticleInArticleView() {
		guard storySourceArticle != nil else {
			return
		}
		storySourceArticle = nil
		activityManager.reading(feed: timelineFeed, article: currentArticle)
		articleViewController?.article = currentArticle
	}

	/// Wireloom: the article whose row stands for `article` in the timeline. That is the current article
	/// when `article` is the other source shown in its place, so paging goes on from the selected row.
	private func timelineArticle(for article: Article) -> Article {
		if let storySourceArticle, let currentArticle, article.articleID == storySourceArticle.articleID, article.accountID == storySourceArticle.accountID {
			return currentArticle
		}
		return article
	}

	func resetFocus() {
		if currentArticle != nil || !role.isFeeds { // Wireloom: other roles’ feeds list is never shown
			mainTimelineViewController?.focus()
		} else {
			mainFeedCollectionViewController?.focus()
		}
	}

	func selectFirstUnreadInAllUnread() {
		guard SmartFeedsController.shared.isShown(SmartFeedsController.shared.unreadFeed) else {
			// Wireloom: All Unread is hidden by default. Go to an unread article the way Next Unread does.
			selectNextUnread()
			return
		}
		markExpanded(SmartFeedsController.shared)
		self.ensureFeedIsAvailableToSelect(SmartFeedsController.shared.unreadFeed) {
			self.selectFeed(SmartFeedsController.shared.unreadFeed) {
				self.selectFirstUnreadArticleInTimeline()
			}
		}
	}

	func showSearch() {
		// Wireloom: in the tab layout searching is the Search tab’s.
		if let router {
			router.showSearch(for: nil)
			return
		}
		selectSidebarItem(indexPath: nil) {
			self.rootSplitViewController.showColumn(.supplementary)
			DispatchQueue.main.asyncAfter(deadline: .now()) {
				self.mainTimelineViewController!.showSearchAll()
			}
		}
	}

	// MARK: Notifications

	@objc func unreadCountDidInitialize(_ notification: Notification) {
		Self.logger.debug("SceneCoordinator: unreadCountDidInitialize")

		guard notification.object is AccountManager else {
			return
		}

		if isReadFeedsFiltered {
			rebuildBackingStores()
		}
	}

	@objc func unreadCountDidChange(_ note: Notification) {
		// We will handle the filtering of unread feeds in unreadCountDidInitialize after they have all be calculated
		guard AccountManager.shared.areUnreadCountsInitialized else {
			return
		}
		queueRebuildBackingStores()
	}

	@objc func statusesDidChange(_ note: Notification) {
		updateUnreadCount()

		if isTimelineStarredFeed, let account = note.object as? Account, let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String>, let statusKey = note.userInfo?[Account.UserInfoKey.statusKey] as? ArticleStatus.Key, statusKey == .starred, let starred = note.userInfo?[Account.UserInfoKey.statusFlag] as? Bool {
			if starred {
				queueFetchAndMergeArticles()
			} else {
				// An unstar from another device isn’t an action here, so the open article stays.
				let isFromSyncService = note.userInfo?[Account.UserInfoKey.isFromSyncService] as? Bool ?? false
				removeUnstarredArticles(articleIDs, accountID: account.accountID, keepingCurrentArticle: isFromSyncService || keepsCurrentArticleInTimeline)
			}
		}
	}

	@objc func containerChildrenDidChange(_ note: Notification) {
		Self.logger.debug("SceneCoordinator: containerChildrenDidChange")
		if timelineFetcherContainsAnyPseudoFeed() || timelineFetcherContainsAnyFolder() {
			fetchAndMergeArticlesAsync(animated: true) {
				self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
				self.queueRebuildBackingStores()
			}
		} else {
			queueRebuildBackingStores()
		}
	}

	@objc func displayNameDidChange(_ note: Notification) {
		Self.logger.debug("SceneCoordinator: displayNameDidChange")

		if let sidebarItem = note.object as? SidebarItem {
			reconfigureSidebarItem(sidebarItem)
		}
		queueRebuildBackingStores()
	}

	@objc func accountStateDidChange(_ note: Notification) {
		Self.logger.debug("SceneCoordinator: accountStateDidChange")

		if timelineFetcherContainsAnyPseudoFeed() {
			fetchAndMergeArticlesAsync(animated: true) {
				self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
				self.rebuildBackingStores()
			}
		} else {
			self.rebuildBackingStores()
		}
	}

	@objc func userDidAddAccount(_ note: Notification) {
		Self.logger.debug("SceneCoordinator: userDidAddAccount")

		let expandNewAccount = {
			if let account = note.userInfo?[Account.UserInfoKey.account] as? Account,
				let node = self.treeController.rootNode.childNodeRepresentingObject(account) {
				self.markExpanded(node)
			}
		}

		if timelineFetcherContainsAnyPseudoFeed() {
			fetchAndMergeArticlesAsync(animated: true) {
				self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
				self.rebuildBackingStores(updateExpandedNodes: expandNewAccount)
			}
		} else {
			self.rebuildBackingStores(updateExpandedNodes: expandNewAccount)
		}
	}

	@objc func userDidDeleteAccount(_ note: Notification) {
		Self.logger.debug("SceneCoordinator: userDidDeleteAccount")

		undoManager?.removeAllActions() // Undo stack may contain actions for the deleted account.

		let cleanupAccount = {
			if let account = note.userInfo?[Account.UserInfoKey.account] as? Account,
				let node = self.treeController.rootNode.childNodeRepresentingObject(account) {
				self.unmarkExpanded(node)
			}
		}

		if timelineFetcherContainsAnyPseudoFeed() {
			fetchAndMergeArticlesAsync(animated: true) {
				self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
				self.rebuildBackingStores(updateExpandedNodes: cleanupAccount)
			}
		} else {
			self.rebuildBackingStores(updateExpandedNodes: cleanupAccount)
		}
	}

	@objc func userDidAddFeed(_ notification: Notification) {
		guard let feed = notification.userInfo?[UserInfoKey.feed] as? Feed else {
			return
		}

		// Disclosing navigates away from whatever the user was reading, so do it only when
		// nothing is selected — otherwise adding a feed would cost them their place.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4352>
		guard timelineFeed == nil else {
			return
		}

		// Wireloom: in the tab layout only the Feeds tab discloses, and only while it’s on screen.
		guard router == nil || (role.isFeeds && isOnScreen) else {
			return
		}

		discloseFeed(feed, animations: [.scroll, .navigation])
	}

	func userDefaultsDidChange() {
		sortDirection = AppDefaults.timelineSortDirection
		groupByFeed = AppDefaults.timelineGroupByFeed
	}

	@objc func accountDidDownloadArticles(_ note: Notification) {
		guard let feeds = note.userInfo?[Account.UserInfoKey.feeds] as? Set<Feed> else {
			return
		}

		let shouldFetchAndMergeArticles = timelineFetcherContainsAnyFeed(feeds) || timelineFetcherContainsAnyPseudoFeed()
		if shouldFetchAndMergeArticles {
			queueFetchAndMergeArticles()
		}
	}

	@objc func willEnterForeground(_ note: Notification) {
		// Don’t interfere with any fetch requests that we may have initiated before the app was returned to the foreground.
		// For example if you select Next Unread from the Home Screen Quick actions, you can start a request before we are
		// in the foreground.
		if !fetchRequestQueue.isAnyCurrentRequest {
			queueFetchAndMergeArticles()
		}
		AccountManager.shared.repairStatusesIfNeeded()
	}

	@objc func importDownloadedTheme(_ note: Notification) {
		guard isPresentingCoordinator, let userInfo = note.userInfo,
			let url = userInfo["url"] as? URL else {
			return
		}

		DispatchQueue.main.async {
			self.importTheme(filename: url.path)
		}
	}

	@objc func themeDownloadDidFail(_ note: Notification) {
		guard isPresentingCoordinator, let userInfo = note.userInfo,
			  let error = userInfo["error"] as? Error else {
				  return
			  }
		DispatchQueue.main.async {
			self.withFrontmostController { controller in
				let title = NSLocalizedString("Theme Error", comment: "Theme download error")
				controller.presentError(title: title, message: ArticleThemesManager.importErrorMessage(for: error))
			}
		}
	}

	@objc func handleUnreadCountDisplaySettingDidChange(_ notification: Notification) {
		updateNavigationBarSubtitles(nil)
	}

	/// Wireloom: the Stories and Coverage Gaps timelines list different articles when stories change.
	@objc func handleStoriesDidChange(_ notification: Notification) {
		guard SmartFeedsController.shared.isStoryFeed(timelineFeed) else {
			return
		}
		fetchAndReplaceArticlesAsync(animated: true, emptyFirst: false) {
		}
	}

	/// Clears the selection when the selected smart feed is hidden, the same as on Mac.
	@objc func handleSidebarSmartFeedsVisibilityDidChange(_ notification: Notification) {
		rebuildBackingStores(completion: {
			// Wireloom: a Stories or Coverage Gaps tab shows its smart feed whatever the sidebar settings.
			guard self.role.isFeeds, let timelineFeed = self.timelineFeed, let sidebarItemID = timelineFeed.sidebarItemID, SmartFeedsController.shared.find(by: sidebarItemID) != nil, !SmartFeedsController.shared.isShown(timelineFeed) else {
				return
			}
			self.selectSidebarItem(indexPath: nil)
		})
	}

	@objc func handleTimelineFeedIconsDisplayDidChange(_ notification: Notification) {
		updateShowNamesAndIcons()
		// Showing the icon changes the text width, and so the height of every row.
		mainTimelineViewController?.reloadAllCells()
	}

	/// Updates navigation bar subtitles in response to feed selection, unread count changes,
	/// `progressInfoDidChange` notifications, and a timed refresh every
	/// 60s.
	///
	/// Subtitles are handled differently on iPhone and iPad.
	///
	/// `MainFeedViewController`
	/// - When refreshing: Feeds will display "Updating..." on both iPhone and iPad.
	/// - When refreshed: Feeds will display "Updated <#relative_time#>" on both iPhone and iPad.
	///
	/// `MainTimelineViewController`
	/// - Where the unread count for the timeline is > 0 and the Unread Counts setting is Show, this is displayed on both iPhone and iPad.
	/// - If the timeline count is 0, the iPhone follows the same logic as `MainFeedViewController`
	/// - Specific to iPad, if the unread count is 0, the iPad will not display a subtitle. The refresh text
	/// will generally be visible in the sidebar and there’s no need to display it twice.
	///
	/// - Parameter note: Optional `Notification`
	@objc func updateNavigationBarSubtitles(_ note: Notification?) {
		let progressInfo = CombinedRefreshProgress.shared.progressInfo

		if progressInfo.isComplete {
			if let accountLastArticleFetchEndTime = AccountManager.shared.lastRefreshCompletedDate {
				if Date.now > accountLastArticleFetchEndTime.addingTimeInterval(60) {
					let relativeDateTimeFormatter = RelativeDateTimeFormatter()
					relativeDateTimeFormatter.dateTimeStyle = .named
					let refreshed = relativeDateTimeFormatter.localizedString(for: accountLastArticleFetchEndTime, relativeTo: Date())
					let localizedRefreshText = NSLocalizedString("Updated %@", comment: "Updated")
					let refreshText = NSString.localizedStringWithFormat(localizedRefreshText as NSString, refreshed) as String

					// Update Feeds with Updated text
					if #available(iOS 26, *) {
						self.mainFeedCollectionViewController?.navigationItem.subtitle = refreshText
					}

					// If unread count > 0, add unread string to timeline
					if isTimelineUnreadCountSubtitleShown {
						let localizedUnreadCount = NSLocalizedString("%i Unread", comment: "14 Unread")
						let unreadCount = NSString.localizedStringWithFormat(localizedUnreadCount as NSString, timelineUnreadCount) as String
						self.mainTimelineViewController?.updateNavigationBarSubtitle(unreadCount)
					} else {
						// When unread count == 0, iPhone timeline displays Updated Just Now; iPad is blank
						if UIDevice.current.userInterfaceIdiom == .phone {
							self.mainTimelineViewController?.updateNavigationBarSubtitle(refreshText)
						} else {
							self.mainTimelineViewController?.updateNavigationBarSubtitle("")
						}
					}
				} else {
					// Use 'Updated Just Now' while <60s have passed since refresh.
					if #available(iOS 26, *) {
						self.mainFeedCollectionViewController?.navigationItem.subtitle = NSLocalizedString("Updated Just Now", comment: "Updated Just Now")
					}

					// If unread count > 0, add unread string to timeline
					if isTimelineUnreadCountSubtitleShown {
						let localizedUnreadCount = NSLocalizedString("%i Unread", comment: "14 Unread")
						let refreshTextWithUnreadCount = NSString.localizedStringWithFormat(localizedUnreadCount as NSString, timelineUnreadCount) as String
						self.mainTimelineViewController?.updateNavigationBarSubtitle(refreshTextWithUnreadCount)
					} else {
						// When unread count == 0, iPhone timeline displays Updated Just Now; iPad is blank
						if UIDevice.current.userInterfaceIdiom == .phone {
							self.mainTimelineViewController?.updateNavigationBarSubtitle(NSLocalizedString("Updated Just Now", comment: "Updated Just Now"))
						} else {
							self.mainTimelineViewController?.updateNavigationBarSubtitle("")
						}
					}
				}
			} else {
				if #available(iOS 26, *) {
					self.mainFeedCollectionViewController?.navigationItem.subtitle = ""
				}
				// If unread count > 0, add unread string to timeline
				if isTimelineUnreadCountSubtitleShown {
					let localizedUnreadCount = NSLocalizedString("%i Unread", comment: "14 Unread")
					let refreshTextWithUnreadCount = NSString.localizedStringWithFormat(localizedUnreadCount as NSString, timelineUnreadCount) as String
					self.mainTimelineViewController?.updateNavigationBarSubtitle(refreshTextWithUnreadCount)
				} else {
					// When unread count == 0, iPhone timeline displays Updated Just Now; iPad is blank
					if UIDevice.current.userInterfaceIdiom == .phone {
						self.mainTimelineViewController?.updateNavigationBarSubtitle(NSLocalizedString("Updated Just Now", comment: "Updated Just Now"))
					} else {
						self.mainTimelineViewController?.updateNavigationBarSubtitle("")
					}
				}
			}
		} else {
			// Updating in progress, apply to both iPhone and iPad Feeds.
			if #available(iOS 26, *) {
				self.mainFeedCollectionViewController?.navigationItem.subtitle = NSLocalizedString("Updating…", comment: "Updating…")
			}
		}

		scheduleNavigationBarSubtitleUpdate()
	}

	func scheduleNavigationBarSubtitleUpdate() {
		if isNavigationBarSubtitleRefreshScheduled {
			return
		}
		isNavigationBarSubtitleRefreshScheduled = true
		DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in
			self?.isNavigationBarSubtitleRefreshScheduled = false
			self?.updateNavigationBarSubtitles(nil)
		}
	}

	// MARK: API

	func didEnterBackground() {
		settleTabBar() // Wireloom
		guard role.writesSavedState else {
			return
		}
		hidingReadArticlesState.save()
		saveExpandedContainers()
	}

	func timelineDidLayout() {
		saveColumnWidthsQueue.add(self, #selector(saveTimelineWidth))
	}

	@objc private func saveTimelineWidth() {
		guard role.writesSavedState, !rootSplitViewController.isCollapsed, rootSplitViewController.displayMode != .secondaryOnly else {
			return
		}
		// The timeline view extends under the sidebar, so its bounds are wider than the column looks.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5401>
		let width = mainTimelineViewController?.view.safeAreaLayoutGuide.layoutFrame.width ?? 0
		guard width > 0 else {
			return
		}
		AppDefaults.timelineWidth = Int(SceneCoordinator.clampTimelineWidth(width))
	}

	func sidebarDidLayout() {
		saveColumnWidthsQueue.add(self, #selector(saveSidebarWidth))
	}

	@objc private func saveSidebarWidth() {
		// The sidebar is only on screen in the "two" display modes. In the others, a layout pass
		// during a hide animation could measure a transient width that the clamp would floor to the minimum.
		let displayMode = rootSplitViewController.displayMode
		let sidebarIsVisible = displayMode == .twoBesideSecondary || displayMode == .twoOverSecondary || displayMode == .twoDisplaceSecondary
		guard role.writesSavedState, !rootSplitViewController.isCollapsed, sidebarIsVisible else {
			return
		}
		let width = mainFeedCollectionViewController?.view.safeAreaLayoutGuide.layoutFrame.width ?? 0
		guard width > 0 else {
			return
		}
		AppDefaults.sidebarWidth = Int(SceneCoordinator.clampSidebarWidth(width))
	}

	func suspend() {
		fetchAndMergeArticlesQueue.performCallsImmediately()
		rebuildBackingStoresQueue.performCallsImmediately()
		fetchRequestQueue.cancelAllRequests()
	}

	func saveExpandedContainers() {
		guard role.writesSavedState else {
			return
		}
		AppDefaults.expandedContainers = expandedContainers
	}

	func cleanUp(conditional: Bool) {
		Self.logger.debug("SceneCoordinator: cleanUp: conditional \(conditional ? "true" : "false")")
		if isReadFeedsFiltered {
			rebuildBackingStores()
		}
		if AppDefaults.refreshClearsReadArticles || !conditional {
			// The cleanup that follows a refresh keeps the open article. Only Clean Up removes it.
			removeArticlesHiddenByReadFilter(keepingCurrentArticle: conditional || keepsCurrentArticleInTimeline)
		}
	}

	func removeArticlesHiddenByReadFilter(keepingCurrentArticle: Bool) {
		removeReadArticles(keepingCurrentArticle: keepingCurrentArticle) { _ in true }
	}

	// Marking one feed read shouldn’t make another feed’s already-read rows disappear.
	func removeArticlesHiddenByReadFilter(among articleKeys: Set<ArticleIdentityKey>, keepingCurrentArticle: Bool) {
		removeReadArticles(keepingCurrentArticle: keepingCurrentArticle) { articleKeys.contains(ArticleIdentityKey($0)) }
	}

	func removeUnstarredArticles(_ articleIDs: Set<String>, accountID: String, keepingCurrentArticle: Bool) {
		removeArticles(isTimelineEligible: self.isTimelineStarredFeed, keepingCurrentArticle: keepingCurrentArticle) { article in
			!article.status.starred && article.accountID == accountID && articleIDs.contains(article.articleID)
		}
	}

	// Cleanup dropped these articles, so fetching is the only way to get the rows back.
	// The article that was open comes back open, unless the user has since opened another.
	// If a newer fetch supersedes this one, its completion doesn’t run, and the article stays closed.
	func restoreArticlesToTimeline(selecting articleToSelect: Article?, sidebarItemID markedSidebarItemID: SidebarItemIdentifier?) {
		guard isReadArticlesFiltered else {
			return
		}
		guard let articleToSelect, let account = articleToSelect.account, currentArticle == nil, timelineFeed?.sidebarItemID == markedSidebarItemID else {
			queueFetchAndMergeArticles()
			return
		}

		// An already-read article isn’t in the filtered fetch, so fetch it individually.
		let articleFetcher = SingleArticleFetcher(account: account, articleID: articleToSelect.articleID)
		let articleKey = ArticleIdentityKey(articleToSelect)
		fetchAndMergeArticlesAsync(animated: true, including: [articleFetcher]) {
			self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
			// In a collapsed layout, reopening would push the article view over the timeline.
			guard self.currentArticle == nil, !self.isRootSplitCollapsed, let article = self.articles.first(where: { ArticleIdentityKey($0) == articleKey }) else {
				self.mainTimelineViewController?.restoreSelectionIfNecessary(adjustScroll: false)
				return
			}
			// Restoring isn’t the user opening the article, so it doesn’t mark it read.
			self.selectArticle(article, markingRead: false)
		}
	}

	private func removeReadArticles(keepingCurrentArticle: Bool, where isEligible: @escaping (Article) -> Bool) {
		removeArticles(isTimelineEligible: self.isReadArticlesFiltered, keepingCurrentArticle: keepingCurrentArticle) { article in
			article.status.read && isEligible(article)
		}
	}

	private func removeArticles(isTimelineEligible: @autoclosure @escaping () -> Bool, keepingCurrentArticle: Bool, where shouldRemove: @escaping (Article) -> Bool) {
		let sidebarItemID = timelineFeed?.sidebarItemID

		// A snapshot applied during a UIKit transition gets dropped, so wait it out.
		Task { @MainActor in
			// If the timeline moved on while we waited, it’s not the one the user acted on.
			guard sidebarItemID == self.timelineFeed?.sidebarItemID, isTimelineEligible() else {
				return
			}

			let removesCurrentArticle = !keepingCurrentArticle && self.articles.contains { shouldRemove($0) && self.isCurrentArticle($0) }
			let remainingArticles = self.articles.filter { article in
				!shouldRemove(article) || (keepingCurrentArticle && self.isCurrentArticle(article))
			}
			guard remainingArticles.count != self.articles.count else {
				return
			}
			self.replaceArticles(with: remainingArticles, animated: true)
			if removesCurrentArticle {
				// The timeline is already showing, so the columns stay as they are.
				self.selectArticle(nil, changingColumns: false)
			}
		}
	}

	/// When only the article view is showing — iPhone layout, or full-screen on iPad — the article stays open, and in the timeline.
	/// During navigation, deselecting would collide with the push that’s underway.
	private var keepsCurrentArticleInTimeline: Bool {
		if isNavigationDisabled {
			return true
		}
		if !isRootSplitCollapsed {
			return rootSplitViewController.displayMode == .secondaryOnly
		}
		return isArticleViewControllerShowing || isArticleViewControllerPending
	}

	private var isTimelineStarredFeed: Bool {
		timelineFeed?.sidebarItemID == SmartFeedsController.shared.starredFeed.sidebarItemID
	}

	private func isCurrentArticle(_ article: Article) -> Bool {
		guard let currentArticle else {
			return false
		}
		return ArticleIdentityKey(article) == ArticleIdentityKey(currentArticle)
	}

	func toggleReadFeedsFilter() {
		Self.logger.debug("SceneCoordinator: toggleReadFeedsFilter")

		// Wireloom: only the Feeds tab has a feeds list to filter.
		guard role.isFeeds else {
			return
		}

		let newValue = !isReadFeedsFiltered
		treeControllerDelegate.isReadFiltered = newValue
		AppDefaults.hideReadFeeds = newValue
		rebuildBackingStores()
		mainFeedCollectionViewController?.updateUI()
	}

	func shouldShowFilterButton() -> Bool {
		guard let sidebarItemID = timelineFeed?.sidebarItemID else {
			return false
		}
		return hidingReadArticlesState.canToggleHidingReadArticles(for: sidebarItemID)
	}

	func toggleReadArticlesFilter() {
		guard let sidebarItemID = timelineFeed?.sidebarItemID else {
			return
		}
		hidingReadArticlesState.toggleHidingReadArticles(for: sidebarItemID)
		refreshTimeline(resetScroll: false)
	}

	func nodeFor(sidebarItemID: SidebarItemIdentifier) -> Node? {
		return treeController.rootNode.descendantNode(where: { node in
			if let sidebarItem = node.representedObject as? SidebarItem {
				return sidebarItem.sidebarItemID == sidebarItemID
			} else {
				return false
			}
		})
	}

	func nodeFor(_ indexPath: IndexPath) -> Node? {
		guard let sidebarItemNode = mainFeedCollectionViewController.sidebarItemNode(for: indexPath) else {
			return nil
		}
		return sidebarItemNode.node
	}

	func indexPathFor(_ node: Node) -> IndexPath? {
		let sidebarItemNode = SidebarItemNode(node)
		return mainFeedCollectionViewController.indexPath(for: sidebarItemNode)
	}

	func articleFor(_ articleID: String) -> Article? {
		// Check if it’s the currently displayed article
		if let currentArticle, currentArticle.articleID == articleID {
			return currentArticle
		}
		if let storySourceArticle, storySourceArticle.articleID == articleID { // Wireloom: the article view can show another source
			return storySourceArticle
		}
		return idToArticleDictionary[articleID]
	}

	func unreadCountFor(_ node: Node) -> Int {
		// The coordinator supplies the unread count for the currently selected feed
		if node.representedObject === timelineFeed as AnyObject {
			return timelineUnreadCount
		}
		if let unreadCountProvider = node.representedObject as? UnreadCountProvider {
			return unreadCountProvider.unreadCount
		}
		assertionFailure("This method should only be called for nodes that have an UnreadCountProvider as the represented object.")
		return 0
	}

	func refreshTimeline(resetScroll: Bool) {
		// Decided once, so a layout change during the fetch can’t split the decision.
		let keepsCurrentArticle = keepsCurrentArticleInTimeline
		fetchAndReplaceArticlesAsync(animated: true, emptyFirst: false, keepingCurrentArticle: keepsCurrentArticle) {
			self.mainTimelineViewController?.reinitializeArticles(resetScroll: resetScroll)
			if !keepsCurrentArticle, self.currentArticle != nil, !self.articles.contains(where: self.isCurrentArticle) {
				self.selectArticle(nil, changingColumns: false)
			}
		}
	}

	func isExpanded(_ containerID: ContainerIdentifier) -> Bool {
		return expandedContainers.contains(containerID)
	}

	func isExpanded(_ containerIdentifiable: ContainerIdentifiable) -> Bool {
		if let containerID = containerIdentifiable.containerID {
			return isExpanded(containerID)
		}
		return false
	}

	func isExpanded(_ node: Node) -> Bool {
		if let containerIdentifiable = node.representedObject as? ContainerIdentifiable {
			return isExpanded(containerIdentifiable)
		}
		return false
	}

	func expand(_ containerID: ContainerIdentifier) {
		Self.logger.debug("SceneCoordinator: expand")

		markExpanded(containerID)
		rebuildBackingStores()
		saveExpandedContainers()
	}

	/// This is a special function that expects the caller to change the disclosure arrow state outside this function.
	/// Failure to do so will get the Sidebar into an invalid state.
	func expand(_ node: Node) {
		guard let containerID = (node.representedObject as? ContainerIdentifiable)?.containerID else {
			return
		}
		lastExpandedContainers.insert(containerID)
		expand(containerID)
	}

	func expandAllSectionsAndFolders() {
		Self.logger.debug("SceneCoordinator: expandAllSectionsAndFolders")

		for sectionNode in treeController.rootNode.childNodes {
			markExpanded(sectionNode)
			for topLevelNode in sectionNode.childNodes {
				if topLevelNode.representedObject is Folder {
					markExpanded(topLevelNode)
				}
			}
		}
		rebuildBackingStores()
		saveExpandedContainers()
	}

	func collapse(_ containerID: ContainerIdentifier) {
		Self.logger.debug("SceneCoordinator: collapse")
		unmarkExpanded(containerID)
		rebuildBackingStores()
		clearTimelineIfNoLongerAvailable()
		saveExpandedContainers()
	}

	/// This is a special function that expects the caller to change the disclosure arrow state outside this function.
	/// Failure to do so will get the Sidebar into an invalid state.
	func collapse(_ node: Node) {
		guard let containerID = (node.representedObject as? ContainerIdentifiable)?.containerID else {
			return
		}
		lastExpandedContainers.remove(containerID)
		collapse(containerID)
	}

	func collapseAllFolders() {
		Self.logger.debug("SceneCoordinator: collapseAllFolders")
		for sectionNode in treeController.rootNode.childNodes {
			for topLevelNode in sectionNode.childNodes {
				if topLevelNode.representedObject is Folder {
					unmarkExpanded(topLevelNode)
				}
			}
		}
		rebuildBackingStores()
		clearTimelineIfNoLongerAvailable()
		saveExpandedContainers()
	}

	func mainFeedIndexPathForCurrentTimeline() -> IndexPath? {
		guard let node = treeController.rootNode.descendantNodeRepresentingObject(timelineFeed as AnyObject) else {
			return nil
		}
		return indexPathFor(node)
	}

	/// Wireloom: the feeds list changed between its full and filtered forms (design 5.3), so the
	/// current feed’s row moved, or is no longer in the list.
	func feedsListLayoutDidChange() {
		currentFeedIndexPath = mainFeedIndexPathForCurrentTimeline()
		mainFeedCollectionViewController.updateFeedSelection(animations: [])
	}

	/// Wireloom: the Feeds tab’s health filter rebuilds the feeds list. `rebuildBackingStores` is file-private.
	func rebuildFeedsList(completion: (() -> Void)? = nil) {
		rebuildBackingStores(completion: completion)
	}

	func selectFeed(_ sidebarItem: SidebarItem?, animations: Animations = [], deselectArticle: Bool = true, completion: (() -> Void)? = nil) {
		// Wireloom: a feed the Feeds tab’s health filter leaves out is shown by removing the filter first.
		if let sidebarItem, mainFeedCollectionViewController.isHealthFilterActive, indexPathFor(sidebarItem as AnyObject) == nil {
			mainFeedCollectionViewController.setHealthFilter(nil) { [weak self] in
				self?.selectFeed(sidebarItem, animations: animations, deselectArticle: deselectArticle, completion: completion)
			}
			return
		}
		let indexPath: IndexPath? = {
			if let sidebarItem, let indexPath = indexPathFor(sidebarItem as AnyObject) {
				return indexPath
			} else {
				return nil
			}
		}()
		selectSidebarItem(indexPath: indexPath, animations: animations, deselectArticle: deselectArticle, completion: completion)
		updateNavigationBarSubtitles(nil)
	}

	func selectSidebarItem(indexPath: IndexPath?, animations: Animations = [], deselectArticle: Bool = true, completion: (() -> Void)? = nil) {
		Self.logger.debug("SceneCoordinator: selectSidebarItem")

		// Compare by feed identity, not indexPath — indexPath can change when feeds are added/removed
		var tappedFeed: AnyObject?
		if let indexPath {
			tappedFeed = nodeFor(indexPath)?.representedObject as AnyObject?
		}
		guard tappedFeed !== timelineFeed as AnyObject? else {
			// Same feed — just make sure the timeline is showing.
			if indexPath != nil {
				rootSplitViewController.showColumn(.supplementary)
			}
			completion?()
			return
		}

		currentFeedIndexPath = indexPath
		mainFeedCollectionViewController.updateFeedSelection(animations: animations)

		if deselectArticle {
			selectArticle(nil)
		}

		if let ip = indexPath, let node = nodeFor(ip), let sidebarItem = node.representedObject as? SidebarItem {

			self.activityManager.selecting(sidebarItem: sidebarItem)
			self.rootSplitViewController.showColumn(.supplementary)
			setTimelineFeed(sidebarItem, animated: false) {
				if self.isReadFeedsFiltered {
					self.rebuildBackingStores()
				}
				if self.role.writesSavedState {
					AppDefaults.selectedSidebarItem = sidebarItem.sidebarItemID
				}
				completion?()
			}

		} else {

			setTimelineFeed(nil, animated: false) {
				if self.isReadFeedsFiltered {
					self.rebuildBackingStores()
				}
				self.activityManager.invalidateSelecting()
				self.rootSplitViewController.showColumn(.primary)
				if self.role.writesSavedState {
					AppDefaults.selectedSidebarItem = nil
				}
				completion?()
			}

		}
		updateNavigationBarSubtitles(nil)
	}

	func selectPrevFeed() {
		if handOffToFeeds({ $0.selectPrevFeed() }) {
			return
		}
		if let indexPath = prevFeedIndexPath {
			selectSidebarItem(indexPath: indexPath, animations: [.navigation, .scroll])
		}
	}

	func selectNextFeed() {
		if handOffToFeeds({ $0.selectNextFeed() }) {
			return
		}
		if let indexPath = nextFeedIndexPath {
			selectSidebarItem(indexPath: indexPath, animations: [.navigation, .scroll])
		}
	}

	func selectTodayFeed(completion: (() -> Void)? = nil) {
		selectSmartFeed(SmartFeedsController.shared.todayFeed, completion: completion)
	}

	func selectAllUnreadFeed(completion: (() -> Void)? = nil) {
		selectSmartFeed(SmartFeedsController.shared.unreadFeed, completion: completion)
	}

	func selectStarredFeed(completion: (() -> Void)? = nil) {
		selectSmartFeed(SmartFeedsController.shared.starredFeed, completion: completion)
	}

	/// Wireloom: for the Top Stories widget.
	func selectStoriesFeed(completion: (() -> Void)? = nil) {
		selectSmartFeed(SmartFeedsController.shared.storiesFeed, completion: completion)
	}

	/// Wireloom: ⌘2 in the classic layout, as the Mac’s Go menu.
	func selectCoverageGapsFeed(completion: (() -> Void)? = nil) {
		selectSmartFeed(SmartFeedsController.shared.coverageGapsFeed, completion: completion)
	}

	/// Wireloom: a row of the Feeds group in the iPad tab sidebar (`FeedsSidebarGroup`), sent by the router
	/// once the Feeds tab is on screen. A smart feed or folder is selected as a tap in the feeds list selects
	/// it; an account, which has no timeline on iOS, is expanded and scrolled to. The feeds list stays shown.
	func openFromTabSidebar(_ target: FeedsSidebarTarget) {
		guard role.isFeeds else {
			return
		}
		if isSearching {
			mainTimelineViewController?.hideSearch()
		}
		let showsFeedsList = { [weak self] in
			guard let self, !self.rootSplitViewController.isCollapsed else {
				return
			}
			self.rootSplitViewController.showColumn(.primary, bypassDisplayModeRestriction: true)
		}
		switch target {
		case .smartFeed(let sidebarItemID):
			guard let smartFeed = SmartFeedsController.shared.find(by: sidebarItemID) else {
				return
			}
			selectSmartFeed(smartFeed, completion: showsFeedsList)
		case .folder(let accountID, let folderID):
			guard let account = AccountManager.shared.existingAccount(accountID: accountID),
				  let folder = account.existingFolder(withID: folderID) else {
				return
			}
			markExpanded(account)
			ensureFeedIsAvailableToSelect(folder) {
				self.selectFeed(folder, animations: [.navigation, .scroll], completion: showsFeedsList)
			}
		case .account(let accountID):
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				return
			}
			let revealAccount = { [weak self] in
				guard let self else {
					return
				}
				showsFeedsList()
				self.mainFeedCollectionViewController.expandAndRevealAccount(account)
			}
			if mainFeedCollectionViewController.isHealthFilterActive {
				mainFeedCollectionViewController.setHealthFilter(nil, completion: revealAccount)
			} else {
				revealAccount()
			}
		}
	}

	/// Does nothing when the smart feed is hidden, since it isn’t in the sidebar to select.
	private func selectSmartFeed(_ smartFeed: SidebarItem, completion: (() -> Void)?) {
		// Wireloom: a Stories or Coverage Gaps tab shows only its own smart feed; the others are in the Feeds tab.
		if let pinnedSmartFeed = role.pinnedSmartFeed, pinnedSmartFeed === smartFeed as AnyObject {
			selectFeed(smartFeed, animations: [.navigation, .scroll], completion: completion)
			return
		}
		if handOffToFeeds({ $0.selectSmartFeed(smartFeed, completion: completion) }) {
			return
		}
		guard SmartFeedsController.shared.isShown(smartFeed) else {
			return
		}
		markExpanded(SmartFeedsController.shared)
		ensureFeedIsAvailableToSelect(smartFeed) {
			self.selectFeed(smartFeed, animations: [.navigation, .scroll], completion: completion)
		}
	}

	func selectArticle(_ article: Article?, animations: Animations = [], markingRead: Bool = true, changingColumns: Bool = true, isShowingExtractedArticle: Bool? = nil, articleWindowScrollY: Int? = nil) {
		guard article != currentArticle || isReselectingHiddenArticle(article) else {
			showCurrentArticleInArticleView() // Wireloom: selecting the same row again while another source is shown
			return
		}
		if article == currentArticle {
			reportReselectedHiddenArticle(article)
		}

		currentArticle = article
		activityManager.reading(feed: timelineFeed, article: article)

		if article == nil {
			isArticleViewControllerPending = false
			articleViewController?.article = nil
			if changingColumns {
				rootSplitViewController.showColumn(.supplementary)
			}
			mainTimelineViewController?.updateArticleSelection(animations: animations)
			return
		}

		if !isNavigationDisabled, rootSplitViewController.isCollapsed, !isArticleViewControllerShowing {
			// A push will follow — set to false in ArticleViewController.viewDidAppear.
			// <https://github.com/Ranchero-Software/NetNewsWire/issues/5417>
			isArticleViewControllerPending = true
		}

		rootSplitViewController.showColumn(.secondary)
		mainTimelineViewController?.didPushArticleViewController = true

		// Mark article as read before navigating to it, so the read status does not flash unread/read on display
		// Wireloom: in Stories and Coverage Gaps opening a row marks every source’s article in its story, as Mark All as Read does.
		if markingRead, AppDefaults.markReadBehavior != .manual, let article {
			markArticles(Set(StoryReadMarking.articlesForMarkingListRead([article], isStoryFeed: isArticleShownFromStoryList)), statusKey: .read, flag: true)
		}

		mainTimelineViewController?.updateArticleSelection(animations: animations)
		articleViewController?.article = article
		if let isShowingExtractedArticle = isShowingExtractedArticle, let articleWindowScrollY = articleWindowScrollY {
			articleViewController?.restoreScrollPosition = (isShowingExtractedArticle, articleWindowScrollY)
		}
	}

	/// Selecting the current article while the article view isn’t showing should show it again.
	/// <https://github.com/Ranchero-Software/NetNewsWire/issues/5516>
	private func isReselectingHiddenArticle(_ article: Article?) -> Bool {
		article != nil && isRootSplitCollapsed && !isArticleViewControllerShowing
	}

	/// The current article should have been cleared on returning to the timeline, so log the state for diagnosis.
	/// <https://github.com/Ranchero-Software/NetNewsWire/issues/5516>
	private func reportReselectedHiddenArticle(_ article: Article?, fileName: String = #fileID, functionName: String = #function, lineNumber: Int = #line) {
		guard let article else {
			return
		}

		let selectedItemCount = mainTimelineViewController?.collectionView?.indexPathsForSelectedItems?.count ?? 0
		let navigationStackDepth = mainTimelineViewController?.navigationController?.viewControllers.count ?? 0
		let message = """
		Reselected the current article while the article view was hidden. Showing it again.
		Article: \(article.title ?? "(no title)") [\(article.articleID)]
		Feed: \(article.feed?.nameForDisplay ?? "(unknown)")
		Timeline: \(timelineFeed?.nameForDisplay ?? "(none)")
		isArticleViewControllerPending: \(isArticleViewControllerPending)
		isRestoringState: \(isRestoringState)
		isNavigationDisabled: \(isNavigationDisabled)
		Navigation stack depth: \(navigationStackDepth)
		Selected item count: \(selectedItemCount)
		"""
		let userInfo = ErrorLogUserInfoKey.userInfo(sourceName: "Timeline", sourceID: 102, operation: "Selecting article", errorMessage: message, fileName: fileName, functionName: functionName, lineNumber: lineNumber)
		NotificationCenter.default.post(name: .appDidEncounterError, object: nil, userInfo: userInfo)
	}

	func beginSearching() {
		isSearching = true
		preSearchTimelineFeed = timelineFeed
		savedSearchArticles = articles
		savedSearchArticleIDs = Set(articles.map { $0.articleID })
		setTimelineFeed(nil, animated: true)
		selectArticle(nil)
	}

	func endSearching() {
		// Cleared first, so the restored timeline’s footer sees that searching has ended.
		isSearching = false
		if let oldTimelineFeed = preSearchTimelineFeed {
			emptyTheTimeline()
			timelineFeed = oldTimelineFeed
			mainTimelineViewController?.reinitializeArticles(resetScroll: true)
			replaceArticles(with: savedSearchArticles!, animated: true)
		} else {
			setTimelineFeed(nil, animated: true)
		}

		lastSearchString = ""
		lastSearchScope = nil
		preSearchTimelineFeed = nil
		savedSearchArticleIDs = nil
		savedSearchArticles = nil
		selectArticle(nil)
		mainTimelineViewController?.focus()
	}

	func searchArticles(_ searchString: String, _ searchScope: SearchScope) {

		guard isSearching else {
			return
		}

		if searchString.count < 3 {
			setTimelineFeed(nil, animated: true)
			return
		}

		if searchString != lastSearchString || searchScope != lastSearchScope {

			switch searchScope {
			case .global:
				setTimelineFeed(SmartFeed(delegate: SearchFeedDelegate(searchString: searchString)), animated: true)
			case .timeline:
				setTimelineFeed(SmartFeed(delegate: SearchTimelineFeedDelegate(searchString: searchString, articleIDs: savedSearchArticleIDs!)), animated: true)
			}

			lastSearchString = searchString
			lastSearchScope = searchScope
		}

	}

	func findPrevArticle(_ article: Article) -> Article? {
		guard let index = articles.firstIndex(of: timelineArticle(for: article)), index > 0 else {
			return nil
		}
		return articles[index - 1]
	}

	func findNextArticle(_ article: Article) -> Article? {
		guard let index = articles.firstIndex(of: timelineArticle(for: article)), index + 1 != articles.count else {
			return nil
		}
		return articles[index + 1]
	}

	func selectPrevArticle() {
		if let article = prevArticle {
			selectArticle(article, animations: [.navigation, .scroll])
		}
	}

	func selectNextArticle() {
		if let article = nextArticle {
			selectArticle(article, animations: [.navigation, .scroll])
		}
	}

	func selectPrevUnread() {

		// This should never happen, but I don’t want to risk throwing us
		// into an infinite loop searching for an unread that isn’t there.
		if AccountManager.shared.unreadCount < 1 {
			return
		}

		if selectPrevUnreadArticleInTimeline() {
			return
		}

		// Wireloom: outside the Feeds role Next Unread stays in this list, going round from the end.
		guard role.isFeeds else {
			_ = selectPrevArticleInTimeline(startingRow: articles.count - 1)
			return
		}

		// Disable navigation only while hopping to another feed, so the intermediate
		// timeline isn’t pushed. Selecting within the current timeline must be able to
		// push the article view controller.
		isNavigationDisabled = true
		defer {
			isNavigationDisabled = false
		}

		selectPrevUnreadFeedFetcher()
		selectPrevUnreadArticleInTimeline()
	}

	/// The feed or folder that Next Unread would select after the current timeline, without selecting it.
	func nextSidebarItemWithUnreadArticles() -> SidebarItem? {
		// Wireloom: no next feed or folder outside the Feeds role.
		guard role.isFeeds, let indexPath = indexPathOfNextUnreadFeed() else {
			return nil
		}
		return nodeFor(indexPath)?.representedObject as? SidebarItem
	}

	func selectNextUnread() {

		// Flush coalesced unread-count updates so folder counts are current.
		CoalescingQueue.standard.performCallsImmediately()

		// This should never happen, but I don’t want to risk throwing us
		// into an infinite loop searching for an unread that isn’t there.
		if AccountManager.shared.unreadCount < 1 {
			return
		}

		if selectNextUnreadArticleInTimeline() {
			return
		}

		// Wireloom: outside the Feeds role Next Unread stays in this list, going round to the top.
		guard role.isFeeds else {
			_ = selectNextArticleInTimeline(startingRow: 0, animated: false)
			return
		}

		// Disable navigation only while hopping to another feed, so the intermediate
		// timeline isn’t pushed. Selecting within the current timeline must be able to
		// push the article view controller.
		isNavigationDisabled = true
		defer {
			isNavigationDisabled = false
		}

		if self.isSearching {
			self.mainTimelineViewController?.hideSearch()
		}

		selectNextUnreadFeed {
			// The supplementary push from selectSidebarItem may still be animating when
			// this completion fires — the async data fetch can outrun the push animation
			// in compact mode. Wait for the in-flight transition before pushing the
			// article view controller, or UIKit aborts with NSInternalInconsistencyException
			// from -[UINavigationController pushViewController:transition:forceImmediate:].
			if let coordinator = self.mainTimelineViewController?.navigationController?.transitionCoordinator {
				coordinator.animate(alongsideTransition: nil) { _ in
					self.selectNextUnreadArticleInTimeline()
				}
			} else {
				self.selectNextUnreadArticleInTimeline()
			}
		}
	}

	func scrollOrGoToNextUnread() {
		if articleViewController?.canScrollDown() ?? false {
			articleViewController?.scrollPageDown()
		} else {
			selectNextUnread()
		}
	}

	func scrollUp() {
		if articleViewController?.canScrollUp() ?? false {
			articleViewController?.scrollPageUp()
		}
	}

	func markAllAsRead(_ articles: [Article], completion: (() -> Void)? = nil) {
		markArticlesWithUndo(articles, statusKey: .read, flag: true, completion: completion)
	}

	// The marked articles are in the timeline. Remove them. Undo brings them back.
	func markAllAsReadInTimeline(_ articlesToMark: [Article], completion: (() -> Void)? = nil) {
		let articleKeys = articlesToMark.articleIdentityKeys()
		// Wireloom: in Stories and Coverage Gaps this also marks the other sources’ articles in the listed stories.
		let allArticlesToMark = StoryReadMarking.articlesForMarkingListRead(articlesToMark, isStoryFeed: SmartFeedsController.shared.isStoryFeed(timelineFeed))
		// Decided once, so removal and undo agree. A kept article is never removed, so there’s nothing to reopen on undo.
		let keepsCurrentArticle = keepsCurrentArticleInTimeline
		// An open article that isn’t being marked isn’t removed, so undo has nothing to reopen.
		let markedCurrentArticle: Article? = if let currentArticle, !keepsCurrentArticle, articleKeys.contains(ArticleIdentityKey(currentArticle)) {
			currentArticle
		} else {
			nil
		}
		let markedSidebarItemID = timelineFeed?.sidebarItemID

		markArticlesWithUndo(allArticlesToMark, statusKey: .read, flag: true, completion: completion) { [weak self] markedAsRead in
			if markedAsRead {
				self?.removeArticlesHiddenByReadFilter(among: articleKeys, keepingCurrentArticle: keepsCurrentArticle)
			} else {
				self?.restoreArticlesToTimeline(selecting: markedCurrentArticle, sidebarItemID: markedSidebarItemID)
			}
		}
	}

	// From the sidebar: clean up only when the marked item is the one the timeline is showing.
	func markAllAsRead(_ articlesToMark: [Article], in sidebarItem: SidebarItem, completion: (() -> Void)? = nil) {
		if sidebarItem.sidebarItemID == timelineFeed?.sidebarItemID {
			markAllAsReadInTimeline(articlesToMark, completion: completion)
		} else {
			let allArticlesToMark = StoryReadMarking.articlesForMarkingListRead(articlesToMark, isStoryFeed: SmartFeedsController.shared.isStoryFeed(sidebarItem))
			markAllAsRead(allArticlesToMark, completion: completion)
		}
	}

	func markAsReadAndShowSidebar(_ articlesToMark: [Article], completion: (() -> Void)? = nil) {
		// Wireloom: a two-column split view has no sidebar to show.
		guard role.isFeeds else {
			markAllAsReadInTimeline(articlesToMark, completion: completion)
			return
		}
		markAllAsReadInTimeline(articlesToMark) {
			self.rootSplitViewController.preferredDisplayMode = .twoBesideSecondary
			self.rootSplitViewController.showColumn(.primary, bypassDisplayModeRestriction: true)
			completion?()
		}
	}

	func canMarkAboveAsRead(for article: Article) -> Bool {
		let articlesAboveArray = articles.articlesAbove(article: article)
		return articlesAboveArray.canMarkAllAsRead()
	}

	func markAboveAsRead() {
		guard let currentArticle = currentArticle else {
			return
		}

		markAboveAsRead(currentArticle)
	}

	func markAboveAsRead(_ article: Article) {
		let articlesAboveArray = articles.articlesAbove(article: article)
		markAllAsReadInTimeline(articlesAboveArray)
	}

	func canMarkBelowAsRead(for article: Article) -> Bool {
		let articleBelowArray = articles.articlesBelow(article: article)
		return articleBelowArray.canMarkAllAsRead()
	}

	func markBelowAsRead() {
		guard let currentArticle = currentArticle else {
			return
		}

		markBelowAsRead(currentArticle)
	}

	func markBelowAsRead(_ article: Article) {
		let articleBelowArray = articles.articlesBelow(article: article)
		markAllAsReadInTimeline(articleBelowArray)
	}

	func markAsReadForCurrentArticle() {
		if let article = articleForArticleCommands {
			markArticlesWithUndo([article], statusKey: .read, flag: true)
		}
	}

	func markAsUnreadForCurrentArticle() {
		if let article = articleForArticleCommands {
			markArticlesWithUndo([article], statusKey: .read, flag: false)
		}
	}

	func toggleReadForCurrentArticle() {
		if let article = articleForArticleCommands {
			toggleRead(article)
		}
	}

	func toggleReaderViewForCurrentArticle() {
		guard currentArticle != nil else {
			return
		}
		articleViewController?.toggleReaderView(nil)
	}

	func toggleRead(_ article: Article) {
		guard !article.status.read || article.isAvailableToMarkUnread else {
			return
		}
		markArticlesWithUndo([article], statusKey: .read, flag: !article.status.read)
	}

	func toggleStarredForCurrentArticle() {
		if let article = articleForArticleCommands {
			toggleStar(article)
		}
	}

	func toggleStar(_ article: Article) {
		markArticlesWithUndo([article], statusKey: .starred, flag: !article.status.starred)
	}

	func timelineFeedIsEqualTo(_ feed: Feed) -> Bool {
		guard let timelineFeed = timelineFeed as? Feed else {
			return false
		}

		return timelineFeed == feed
	}

	func discloseFeed(_ feed: Feed, initialLoad: Bool = false, animations: Animations = [], completion: (() -> Void)? = nil) {
		Self.logger.debug("SceneCoordinator: discloseFeed")

		// Wireloom: Go to Feed from a Stories, Coverage Gaps or Search tab opens the feed in the Feeds tab.
		if handOffToFeeds({ $0.discloseFeed(feed, initialLoad: initialLoad, animations: animations, completion: completion) }) {
			return
		}

		if isSearching {
			mainTimelineViewController?.hideSearch()
		}

		guard let account = feed.account else {
			completion?()
			return
		}

		let parentFolder = account.sortedFolders?.first(where: { $0.objectIsChild(feed) })

		markExpanded(account)
		if let parentFolder = parentFolder {
			markExpanded(parentFolder)
		}

		if let feedSidebarItemID = feed.sidebarItemID {
			self.treeControllerDelegate.addFilterException(feedSidebarItemID)
		}
		if let parentFolderSidebarItemID = parentFolder?.sidebarItemID {
			self.treeControllerDelegate.addFilterException(parentFolderSidebarItemID)
		}

		rebuildBackingStores(initialLoad: initialLoad, completion: {
			self.selectFeed(nil) {
				// Deselecting rebuilds the sidebar, which can hide the feed when
				// read feeds are filtered — put it back right before selecting it.
				let ensureAndSelect: @MainActor () -> Void = {
					if self.isReadFeedsFiltered {
						self.ensureFeedIsAvailableToSelect(feed) {
							self.selectFeed(feed, animations: animations, completion: completion)
						}
					} else {
						self.selectFeed(feed, animations: animations, completion: completion)
					}
				}
				if self.rootSplitViewController.traitCollection.horizontalSizeClass == .compact {
					DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: ensureAndSelect)
				} else {
					ensureAndSelect()
				}
			}
		})
	}

	func showStatusBar() {
		prefersStatusBarHidden = false
		UIView.animate(withDuration: 0.15) {
			self.rootSplitViewController.setNeedsStatusBarAppearanceUpdate()
		}
	}

	func hideStatusBar() {
		prefersStatusBarHidden = true
		UIView.animate(withDuration: 0.15) {
			self.rootSplitViewController.setNeedsStatusBarAppearanceUpdate()
		}
	}

	func showSettings() {
		// Wireloom: in the tab layout the coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showSettings()
			return
		}
		let settingsView = SettingsView(presentingParentController: rootSplitViewController)
		let hostingController = UIHostingController(rootView: settingsView)
		hostingController.modalPresentationStyle = .formSheet
		rootSplitViewController.present(hostingController, animated: true)
	}

	func showCurrentActivity() {
		let hostingController = UIHostingController(rootView: NavigationStack { CurrentActivityView() })
		if let sheet = hostingController.sheetPresentationController {
			sheet.detents = [.medium(), .large()]
			sheet.prefersGrabberVisible = true
		}
		rootSplitViewController.present(hostingController, animated: true)
	}

	func showAccountInspector(for account: Account) {
		let hostingController = UIHostingController(rootView: NavigationStack { AccountInspectorView(account: account, isModal: true) })
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize
		rootSplitViewController.present(hostingController, animated: true)
	}

	func showNotificationInspector(for account: Account) {
		let hostingController = UIHostingController(rootView: AccountNotificationInspectorView(account: account))
		hostingController.modalPresentationStyle = .formSheet
		rootSplitViewController.present(hostingController, animated: true)
	}

	func showFeedInspector() {
		guard let feed = timelineFeed as? Feed ?? currentArticle?.feed else {
			return
		}
		showFeedInspector(for: feed)
	}

	func showFeedInspector(for feed: Feed) {
		let feedInspectorNavController =
			UIStoryboard.inspector.instantiateViewController(identifier: "FeedInspectorNavigationViewController") as! UINavigationController
		let feedInspectorController = feedInspectorNavController.topViewController as! FeedInspectorViewController
		feedInspectorNavController.modalPresentationStyle = .formSheet
		feedInspectorNavController.preferredContentSize = FeedInspectorViewController.preferredContentSizeForFormSheetDisplay
		feedInspectorController.feed = feed
		rootSplitViewController.present(feedInspectorNavController, animated: true)
	}

	func showAddFeed(initialFeed: String? = nil, initialFeedName: String? = nil, initialMode: AddFeedMode? = nil) {

		// The sheet appears over the current screen, so the feed and article selection stay as they are.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4352>

		let addFeedView = AddFeedView(initialFeed: initialFeed, initialFeedName: initialFeedName, initialMode: initialMode)
		let hostingController = UIHostingController(rootView: addFeedView)
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize

		// Presenting over an active nav-bar-hosted search bar crashes inside UIKit.
		guard let mainTimelineViewController else {
			rootSplitViewController.present(hostingController, animated: true)
			return
		}
		mainTimelineViewController.hideSearch {
			self.rootSplitViewController.present(hostingController, animated: true)
		}
	}

	/// Wireloom: Browse Sources, from the Feeds tab’s Add menu. For now the same as Add Feed by Address;
	/// the source picker (design section 3) goes here.
	func showBrowseSources() {
		showAddFeed(initialMode: .browseSources)
	}

	func showAddFolder() {
		let hostingController = UIHostingController(rootView: AddFolderView())
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize
		if role.isFeeds {
			mainFeedCollectionViewController.present(hostingController, animated: true)
		} else {
			rootSplitViewController.present(hostingController, animated: true) // Wireloom: the feeds list isn’t shown
		}
	}

	func showFullScreenImage(image: UIImage, imageTitle: String?, transition: ImageTransition) {
		let imageVC = UIStoryboard.main.instantiateController(ofType: ImageViewController.self)
		imageVC.image = image
		imageVC.imageTitle = imageTitle
		imageVC.transition = transition
		let navController = UINavigationController(rootViewController: imageVC)
		navController.modalPresentationStyle = .currentContext
		navController.transitioningDelegate = transition
		rootSplitViewController.present(navController, animated: true)
	}

	func homePageURLForFeed(_ indexPath: IndexPath) -> URL? {
		guard let node = nodeFor(indexPath),
			let feed = node.representedObject as? Feed,
			let homePageURL = feed.homePageURL,
			let url = URL(string: homePageURL) else {
				return nil
		}
		return url
	}

	func showBrowserForCurrentFeed() {
		if let ip = currentFeedIndexPath, let url = homePageURLForFeed(ip) {
			UIApplication.shared.open(url, options: [:])
		}
	}

	func showBrowserForArticle(_ article: Article) {
		guard let url = article.preferredURL else {
			return
		}
		UIApplication.shared.open(url, options: [:])
	}

	func showBrowserForCurrentArticle() {
		guard let url = articleForArticleCommands?.preferredURL else {
			return
		}
		UIApplication.shared.open(url, options: [:])
	}

	func showInAppBrowser() {
		if currentArticle != nil {
			articleViewController?.openInAppBrowser()
		} else if role.isFeeds { // Wireloom: other roles’ feeds list is never shown
			mainFeedCollectionViewController.openInAppBrowser()
		}
	}

	func beganBrowsing(url: URL) {
		activityManager.browsing(url: url)
	}

	func endedBrowsing() {
		activityManager.invalidateBrowsing()
	}

	func navigateToFeeds() {
		// Wireloom: a two-column split view’s primary column is the timeline, already to the left.
		guard role.isFeeds else {
			return
		}
		revealColumn(.primary) { [weak self] in
			self?.mainFeedCollectionViewController?.focus()
		}
	}

	func navigateToTimeline() {
		// Only auto-select the first article in three-pane mode, where it populates the
		// detail pane without hiding the timeline.
		let displayMode = rootSplitViewController.displayMode
		let isThreePane = !isRootSplitCollapsed && displayMode != .oneBesideSecondary && displayMode != .secondaryOnly
		if isThreePane && currentArticle == nil && articles.count > 0 {
			selectArticle(articles[0])
		}
		revealColumn(.supplementary) { [weak self] in
			self?.mainTimelineViewController?.focus()
		}
	}

	func navigateToDetail() {
		// If nothing is selected, open the first article so right-arrow reveals the detail even in
		// collapsed and two-pane layouts. selectArticle reveals/pushes the detail column itself.
		if currentArticle == nil {
			guard articles.count > 0 else {
				return
			}
			selectArticle(articles[0])
		}
		revealColumn(.secondary) { [weak self] in
			self?.articleViewController?.focus()
		}
	}

	// Widget deep links have no account ID, so a nil accountID matches any account.
	func selectArticleInCurrentFeed(_ articleID: String, accountID: String?, isShowingExtractedArticle: Bool? = nil, articleWindowScrollY: Int? = nil) {
		if let article = self.articles.first(where: { $0.articleID == articleID && (accountID == nil || $0.accountID == accountID) }) {
			self.selectArticle(article, isShowingExtractedArticle: isShowingExtractedArticle, articleWindowScrollY: articleWindowScrollY)
		}
	}

	func importTheme(filename: String) {
		withFrontmostController { controller in
			do {
				try ArticleThemeImporter.importTheme(controller: controller, url: URL(fileURLWithPath: filename))
			} catch {
				NotificationCenter.default.post(name: .didFailToImportThemeWithError, object: nil, userInfo: ["error": error])
			}
		}
	}

	/// This will dismiss the foremost view controller if the user
	/// has launched from an external action (i.e., a widget tap, or
	/// selecting an article via a notification).
	///
	/// The dismiss is only applicable if the view controller is a
	/// `SFSafariViewController` or Settings,
	/// otherwise, this function does nothing.
	func dismissIfLaunchingFromExternalAction() {
		// Wireloom: other roles’ feeds list is never shown.
		let presentingController: UIViewController
		if role.isFeeds {
			presentingController = mainFeedCollectionViewController
		} else {
			presentingController = rootSplitViewController
		}
		guard let presentedController = presentingController.presentedViewController else {
			return
		}

		if presentedController.isKind(of: SFSafariViewController.self) {
			presentedController.dismiss(animated: true, completion: nil)
		}
		guard presentedController is UIHostingController<SettingsView> else {
			return
		}
		presentedController.dismiss(animated: true, completion: nil)
	}

}

// MARK: UISplitViewControllerDelegate

extension SceneCoordinator: UISplitViewControllerDelegate {

	func splitViewController(_ svc: UISplitViewController, topColumnForCollapsingToProposedTopColumn proposedTopColumn: UISplitViewController.Column) -> UISplitViewController.Column {
		// Wireloom: a two-column split view has no supplementary column: the timeline is primary.
		guard role.isFeeds else {
			return currentArticle != nil && proposedTopColumn == .secondary ? .secondary : .primary
		}
		switch proposedTopColumn {
		case .supplementary:
			if currentFeedIndexPath != nil {
				return .supplementary
			} else {
				return .primary
			}
		case .secondary:
			if currentArticle != nil {
				return .secondary
			} else {
				if currentFeedIndexPath != nil {
					return .supplementary
				} else {
					return .primary
				}
			}
		default:
			return .primary
		}
	}

	func splitViewController(_ svc: UISplitViewController, willChangeTo displayMode: UISplitViewController.DisplayMode) {
		// Save only user-initiated changes. UIKit also changes the display mode during
		// rotation, window resizes, and background snapshots, and those must not be saved.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5524>
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5602>
		let isSceneActive = svc.view.window?.windowScene?.activationState == .foregroundActive
		if role.writesSavedState && isSceneActive && !svc.isCollapsed && !rootSplitViewController.isSizeChanging {
			AppDefaults.splitViewPreferredDisplayMode = displayMode.rawValue
		}
		mainTimelineViewController?.updateToolbarProgressView(for: displayMode)
		mainTimelineViewController?.preserveScrollPosition(alongside: svc.transitionCoordinator)
	}

	func splitViewControllerDidCollapse(_ svc: UISplitViewController) {
		mainFeedCollectionViewController?.splitViewStateDidChange()
		mainTimelineViewController?.splitViewStateDidChange()
		settleTabBar() // Wireloom
	}

	func splitViewControllerDidExpand(_ svc: UISplitViewController) {
		mainFeedCollectionViewController?.splitViewStateDidChange()
		mainTimelineViewController?.splitViewStateDidChange()
		settleTabBar() // Wireloom
	}

}

// MARK: UINavigationControllerDelegate

extension SceneCoordinator: UINavigationControllerDelegate {

	/// Wireloom: in the tab layout the tab bar is hidden below the tab’s first screen in a collapsed split view
	/// (design 6.5). Its view moves and fades along with the push or pop (`moveTabBar`).
	func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
		guard router != nil, !SceneRouter.usesNativeTabBarHiding else {
			return
		}
		// A column’s own navigation controller, pushed inside the stack’s, doesn’t know what the stack shows,
		// and the transition is the stack’s.
		let isStack = navigationController === stackNavigationController
		let shownViewController = isStack ? viewController : stackNavigationController?.topViewController
		let transitionCoordinator = stackNavigationController?.transitionCoordinator ?? navigationController.transitionCoordinator
		logTabBarDiagnostics("willShow \(type(of: viewController)) isStack=\(isStack) animated=\(animated) coordinator=\(transitionCoordinator != nil) coordinatorAnimated=\(transitionCoordinator?.isAnimated ?? false) interactive=\(transitionCoordinator?.isInteractive ?? false) wantsHidden=\(shouldHideTabBar(showing: shownViewController))")
		guard isStack || transitionCoordinator != nil else {
			return // `didShow` follows
		}
		moveTabBar(toHidden: shouldHideTabBar(showing: shownViewController), alongside: transitionCoordinator)
	}

	func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
		logTabBarDiagnostics("didShow \(type(of: viewController)) isStack=\(navigationController === stackNavigationController)")
		updateTabBarVisibility()
		if router != nil {
			// Again once UIKit has finished its own work at the end of the transition, and once more after the
			// feeds list has cleared its selection, which follows a pop back to it.
			DispatchQueue.main.async { [weak self] in
				self?.updateTabBarVisibility()
			}
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
				self?.updateTabBarVisibility()
			}
		}

		guard UIApplication.shared.applicationState != .background else {
			return
		}

		guard rootSplitViewController.isCollapsed else {
			return
		}

		// If we are showing the Feeds and only the feeds start clearing stuff
		if viewController === mainFeedCollectionViewController && !isTimelineViewControllerPending {
			activityManager.invalidateCurrentActivities()
			selectFeed(nil, animations: [.scroll, .select, .navigation])
			return
		}

		// If we are using a phone and navigate away from the detail, clear up the article resources (including activity).
		// Don’t clear it if we have pushed an ArticleViewController, but don’t yet see it on the navigation stack.
		// This happens when we are going to the next unread and we need to grab another timeline to continue.  The
		// ArticleViewController will be pushed, but we will briefly show the Timeline.  Don’t clear things out when that happens.
		// Also skip during state restoration so we don’t clear the restored article.
		if viewController === mainTimelineViewController && rootSplitViewController.isCollapsed && !isArticleViewControllerPending && !isRestoringState {
			currentArticle = nil
			mainTimelineViewController?.updateArticleSelection(animations: [.scroll, .select, .navigation])
			activityManager.invalidateReading()

			// Restore any bars hidden by the article controller
			showStatusBar()
			navigationController.setNavigationBarHidden(false, animated: true)
			navigationController.setToolbarHidden(SceneRouter.hidesTimelineToolbar(in: rootSplitViewController), animated: true) // Wireloom: false in the classic layout
			return
		}
	}

}

// MARK: Tab Layout (Wireloom)

extension SceneCoordinator {

	/// A Stories, Coverage Gaps or Search tab, the first time it is on screen: builds its list, and Stories and
	/// Coverage Gaps then show their smart feed. Nothing else is restored, and nothing is saved.
	func startTabRoleIfNeeded() {
		guard !role.isFeeds, !hasStartedTabRole else {
			return
		}
		hasStartedTabRole = true
		// The feeds list is never shown. Load its view so its data source exists before the snapshot.
		_ = mainFeedCollectionViewController.view
		markExpanded(SmartFeedsController.shared)
		rebuildBackingStores(initialLoad: true, completion: { [weak self] in
			// In case the snapshot wasn’t in the data source yet when selecting below.
			self?.selectPinnedSmartFeedIfNeeded()
		})
		selectPinnedSmartFeedIfNeeded()
	}

	/// The Search tab: back to the results and into the search field, searching every article for `searchText`
	/// when given. Without text, a search the user left is left as it is.
	func activateSearch(for searchText: String?) {
		guard role.isSearch else {
			return
		}
		if searchText == nil && isSearching {
			return
		}
		rootSplitViewController.showColumn(.primary)
		DispatchQueue.main.async {
			if let searchText {
				self.mainTimelineViewController?.showSearchAll(for: searchText)
			} else {
				self.mainTimelineViewController?.showSearchAll()
			}
		}
	}

	/// A Stories or Coverage Gaps tab: back to its list, then the article in `articleUserInfo` when the list has it.
	/// For Handoff and Spotlight.
	func showPinnedList(articleUserInfo: [AnyHashable: Any]? = nil) {
		guard let pinnedSmartFeed = role.pinnedSmartFeed else {
			return
		}
		selectFeed(pinnedSmartFeed, animations: [.navigation, .scroll]) {
			guard let articlePath = articleUserInfo?[UserInfoKey.articlePath] as? [AnyHashable: Any],
				  let articleID = articlePath[ArticlePathKey.articleID] as? String else {
				return
			}
			let accountID = articlePath[ArticlePathKey.accountID] as? String
			// As the widgets do: wait for the list before selecting the article.
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
				self.selectArticleInCurrentFeed(articleID, accountID: accountID)
			}
		}
	}

	/// The list of a Stories or Coverage Gaps tab is its smart feed, at the first row.
	private func selectPinnedSmartFeedIfNeeded() {
		guard timelineFeed == nil, let pinnedSmartFeed = role.pinnedSmartFeed, let indexPath = indexPathFor(pinnedSmartFeed as AnyObject) else {
			return
		}
		selectSidebarItem(indexPath: indexPath, animations: [])
	}

	/// In a Stories, Coverage Gaps or Search tab, commands about feeds and folders go to the Feeds tab:
	/// the router selects it, then runs `action` on its coordinator. True when handed off.
	private func handOffToFeeds(_ action: @escaping (SceneCoordinator) -> Void) -> Bool {
		guard !role.isFeeds, let router else {
			return false
		}
		router.show(.feeds, then: action)
		return true
	}

	/// The one coordinator that handles theme downloads: in the tab layout, the one on screen.
	private var isPresentingCoordinator: Bool {
		guard let router else {
			return true
		}
		return router.presentingCoordinator === self
	}

	/// Design 6.5: the tab bar shows on the tab’s first screen (the feeds list, or the Stories, Coverage Gaps or
	/// Search list) and is hidden on any screen below it in a collapsed split view. For the router after it
	/// selects this coordinator’s tab, and after a push, pop, collapse or expand.
	///
	/// While the bar is moving along with a push or pop this does nothing: that transition’s end sets the bar.
	func updateTabBarVisibility() {
		guard let router, !SceneRouter.usesNativeTabBarHiding else {
			return
		}
		if let tabBarTransition {
			// Still running while its transition coordinator is alive and the stack is in a transition.
			guard tabBarTransition.transitionCoordinator == nil || stackNavigationController?.transitionCoordinator == nil else {
				return
			}
			// The transition has gone without its completion running.
			self.tabBarTransition = nil
		}
		guard isOnScreen else {
			return
		}
		// Reset before the bar is set, in the same turn, so that nothing of ours is changed on a hidden bar.
		router.resetTabBarAppearance()
		setTabBarHidden(prefersTabBarHidden, animated: false)
	}

	/// Ends a tab bar animation at once, for what the stack shows now: the split view expanded or collapsed,
	/// or the scene went to the background, during a push or pop.
	func settleTabBar() {
		tabBarTransition = nil
		updateTabBarVisibility()
	}

	/// The router is about to set the tab bar itself (a tab was selected) and has reset the bar’s view: an
	/// animation still in flight here is forgotten, and its completion then does nothing.
	func abandonTabBarTransition() {
		tabBarTransition = nil
	}

	/// Whether the tab bar should be hidden for what this coordinator’s stack shows now (`updateTabBarVisibility`).
	/// The router reads it when it selects this coordinator’s tab, before the tab is on screen.
	var prefersTabBarHidden: Bool {
		shouldHideTabBar(showing: stackNavigationController?.topViewController)
	}

	/// The navigation controller that holds the stack when collapsed: the feeds list’s, or in two columns the timeline’s.
	private var stackNavigationController: UINavigationController? {
		role.isFeeds ? mainFeedCollectionViewController?.navigationController : mainTimelineViewController?.navigationController
	}

	/// True when `viewController`, as the stack’s top, is below the tab’s first screen of a collapsed split view.
	/// Collapsed, a column’s navigation controller can be pushed inside the stack’s, so the screen is found by
	/// following nested navigation controllers to their top.
	private func shouldHideTabBar(showing viewController: UIViewController?) -> Bool {
		guard router != nil, rootSplitViewController.isViewLoaded, rootSplitViewController.isCollapsed, var screen = viewController else {
			return false
		}
		while let navigationController = screen as? UINavigationController, let topViewController = navigationController.topViewController {
			screen = topViewController
		}
		let firstScreen: UIViewController?
		if role.isFeeds {
			firstScreen = mainFeedCollectionViewController
		} else {
			firstScreen = mainTimelineViewController
		}
		return screen !== firstScreen
	}

	/// Design 6.5, the motion: the tab bar slides down off the bottom edge and fades out with a push below a tab’s
	/// first screen, and slides up and fades in with a pop back to it, as part of that transition, so it follows
	/// a back swipe and returns if the swipe is let go. With Reduce Motion it only fades. Only the bar’s view is
	/// animated (`SceneRouter.moveTabBarAway(by:)`); UIKit’s own hidden state changes only at rest: after a
	/// push, and before a pop with the bar’s view already away. Called from `willShow`.
	private func moveTabBar(toHidden hidden: Bool, alongside transitionCoordinator: (any UIViewControllerTransitionCoordinator)?) {
		guard isOnScreen, let router else {
			return
		}
		let tabBarController = router.tabBarController
		if let tabBarTransition {
			// `willShow` comes more than once for one transition: from a column’s navigation controller inside
			// the stack’s, and again when a back swipe is let go (the transition then reverses the bar itself).
			let inFlightCoordinator = tabBarTransition.transitionCoordinator
			if tabBarTransition.isHiding == hidden || inFlightCoordinator?.isCancelled == true || (inFlightCoordinator != nil && inFlightCoordinator === transitionCoordinator) {
				return
			}
			// Another transition began before the first one’s completion ran.
			self.tabBarTransition = nil
			router.resetTabBarAppearance()
		}
		let usesBottomTabBar = rootSplitViewController.isCollapsed && tabBarController.traitCollection.horizontalSizeClass == .compact
		guard let transitionCoordinator, transitionCoordinator.isAnimated, usesBottomTabBar else {
			logTabBarDiagnostics("moveTabBar: no animation (usesBottomTabBar=\(usesBottomTabBar)), end state at once, hidden=\(hidden)")
			// Not animated, or not the bottom bar of a compact width: the end state at once.
			router.resetTabBarAppearance()
			setTabBarHidden(hidden, animated: false)
			return
		}
		guard tabBarController.isTabBarHidden != hidden else {
			logTabBarDiagnostics("moveTabBar: bar already hidden=\(hidden), nothing to animate")
			// Between two screens below the first, or the bar is already as wanted: checked when it ends.
			transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
				self?.updateTabBarVisibility()
			}
			return
		}

		tabBarTransitionSerialNumber += 1
		let serialNumber = tabBarTransitionSerialNumber
		tabBarTransition = TabBarTransition(serialNumber: serialNumber, isHiding: hidden, transitionCoordinator: transitionCoordinator)

		// Far enough for a floating bar to clear the bottom edge.
		let tabBarSlideMargin: CGFloat = 8
		let offset = UIAccessibility.isReduceMotionEnabled ? 0 : tabBarController.tabBar.bounds.height + tabBarController.view.safeAreaInsets.bottom + tabBarSlideMargin

		if !hidden {
			// The bar is there again for UIKit, with its view away, and comes in with the pop.
			setTabBarHidden(false, animated: false)
			router.revealTabBarView()
			UIView.performWithoutAnimation {
				router.moveTabBarAway(by: offset)
			}
		}
		// The bar isn’t inside the navigation transition’s container view, so its view is named.
		let isQueued = transitionCoordinator.animateAlongsideTransition(in: tabBarController.view, animation: { [weak router] _ in
			if hidden {
				router?.moveTabBarAway(by: offset)
			} else {
				router?.moveTabBarBack()
			}
		}, completion: { [weak self] context in
			self?.tabBarTransitionDidEnd(serialNumber, isCancelled: context.isCancelled)
		})
		logTabBarDiagnostics("moveTabBar: animating toHidden=\(hidden) offset=\(offset) queued=\(isQueued)")
		if !isQueued {
			tabBarTransitionDidEnd(serialNumber, isCancelled: false)
		}
	}

	/// One of this coordinator’s screens is about to appear. Wireloom: the tab bar’s motion (design 6.5) starts
	/// here as well as in `willShow`, because on a device the navigation controller’s delegate calls did not
	/// arrive in the tab layout. `moveTabBar` ignores a second call for the same transition.
	func screenWillAppear(_ viewController: UIViewController) {
		guard router != nil, !SceneRouter.usesNativeTabBarHiding else {
			return
		}
		let transitionCoordinator = viewController.transitionCoordinator
		let wantsHidden = shouldHideTabBar(showing: viewController)
		logTabBarDiagnostics("viewWillAppear \(type(of: viewController)) coordinator=\(transitionCoordinator != nil) coordinatorAnimated=\(transitionCoordinator?.isAnimated ?? false) interactive=\(transitionCoordinator?.isInteractive ?? false) wantsHidden=\(wantsHidden)")
		moveTabBar(toHidden: wantsHidden, alongside: transitionCoordinator)
	}

	/// Temporary, while the tab bar’s motion is being worked out on a device: one line per event in the
	/// console, each starting TABBAR, with where the bar’s view is and what UIKit says about it. The first
	/// line also lists the views around the bar.
	private func logTabBarDiagnostics(_ event: String) {
		guard let tabBarController = router?.tabBarController else {
			return
		}
		if !Self.didLogTabBarMarker {
			Self.didLogTabBarMarker = true
			print("TABBAR diagnostics are on (build 13)")
		}
		let tabBar = tabBarController.tabBar
		let frame = tabBar.frame
		let state = "uikitHidden=\(tabBarController.isTabBarHidden) viewHidden=\(tabBar.isHidden) alpha=\(tabBar.alpha) frame=(\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height))) inWindow=\(tabBar.window != nil) superview=\(tabBar.superview.map { String(describing: type(of: $0)) } ?? "none")"
		Self.logger.info("TABBAR \(event, privacy: .public) | \(state, privacy: .public)")
		print("TABBAR \(event) | \(state)") // plain output too, in case the console is filtering log levels
		guard !Self.didLogTabBarHierarchy, let containerView = tabBarController.viewIfLoaded else {
			return
		}
		Self.didLogTabBarHierarchy = true
		Self.logger.info("TABBAR hierarchy: \(Self.viewHierarchyDescription(of: containerView, depth: 0, maximumDepth: 3), privacy: .public)")
		print("TABBAR hierarchy: \(Self.viewHierarchyDescription(of: containerView, depth: 0, maximumDepth: 3))")
	}

	private static var didLogTabBarHierarchy = false
	private static var didLogTabBarMarker = false

	private static func viewHierarchyDescription(of view: UIView, depth: Int, maximumDepth: Int) -> String {
		let frame = view.frame
		var description = "\(String(repeating: ">", count: depth))\(type(of: view))(\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height)))"
		guard depth < maximumDepth else {
			return description
		}
		for subview in view.subviews {
			description += " " + viewHierarchyDescription(of: subview, depth: depth + 1, maximumDepth: maximumDepth)
		}
		return description
	}

	/// The push or pop that moved the tab bar has ended: completed, or cancelled (a back swipe let go).
	private func tabBarTransitionDidEnd(_ serialNumber: Int, isCancelled: Bool) {
		guard let tabBarTransition, tabBarTransition.serialNumber == serialNumber else {
			return // reset or replaced since
		}
		self.tabBarTransition = nil
		Self.logger.debug("SceneCoordinator: tab bar transition ended, hiding: \(tabBarTransition.isHiding), cancelled: \(isCancelled)")
		if tabBarTransition.isHiding != isCancelled {
			// A completed push, or a cancelled pop: below the first screen. The bar is hidden for UIKit and its
			// view hidden at once, and only then put back in its place, so it is never seen there in between.
			setTabBarHidden(true, animated: false)
			router?.concealTabBarView()
			router?.resetTabBarAppearance()
		} else {
			// A completed pop, or a cancelled push: brings the bar back if UIKit and the screen are out of step.
			router?.resetTabBarAppearance()
			updateTabBarVisibility()
		}
		logTabBarDiagnostics("transition ended hiding=\(tabBarTransition.isHiding) cancelled=\(isCancelled)")
	}

	/// The experiment `SceneRouter.usesNativeTabBarHiding`: UIKit hides the tab bar for the screens pushed below a
	/// tab’s first screen in a collapsed split view. Collapsed, a column is pushed onto the stack as its own
	/// navigation controller, so the property is set on that and on its root. Properties only: no view is loaded.
	private func configureNativeTabBarHiding() {
		guard SceneRouter.usesNativeTabBarHiding else {
			return
		}
		articleViewController?.hidesBottomBarWhenPushed = true
		articleViewController?.navigationController?.hidesBottomBarWhenPushed = true
		if role.isFeeds {
			// The feeds list is the first screen; the timeline is pushed below it.
			mainTimelineViewController?.hidesBottomBarWhenPushed = true
			mainTimelineViewController?.navigationController?.hidesBottomBarWhenPushed = true
		}
	}

	/// Only the tab on screen changes the tab bar. Hiding is applied even when `isTabBarHidden` already says
	/// hidden: a navigation transition can bring the bar back without that flag changing.
	private func setTabBarHidden(_ hidden: Bool, animated: Bool) {
		guard isOnScreen, let tabBarController = router?.tabBarController else {
			return
		}
		let isChange = tabBarController.isTabBarHidden != hidden
		if !hidden && !isChange {
			// UIKit says the bar is shown. If it isn’t actually on screen, a transition left the two out of
			// step, and showing it again would do nothing: so it is hidden first, then shown.
			guard tabBarIsOffScreen(tabBarController) else {
				return
			}
			Self.logger.debug("SceneCoordinator: tab bar shown again after falling out of step")
			tabBarController.setTabBarHidden(true, animated: false)
			tabBarController.setTabBarHidden(false, animated: false)
			return
		}
		Self.logger.debug("SceneCoordinator: tab bar hidden: \(hidden)")
		tabBarController.setTabBarHidden(hidden, animated: animated && isChange)
	}

	/// True when the bottom tab bar of a compact, collapsed layout is not actually visible. Never true at
	/// regular width, where the tabs are at the top or in the sidebar and the bottom bar is not used.
	private func tabBarIsOffScreen(_ tabBarController: UITabBarController) -> Bool {
		guard rootSplitViewController.isCollapsed, tabBarController.traitCollection.horizontalSizeClass == .compact else {
			return false
		}
		let tabBar = tabBarController.tabBar
		if tabBar.isHidden || tabBar.alpha < 0.01 {
			return true
		}
		guard let containerView = tabBarController.viewIfLoaded else {
			return false
		}
		return tabBar.convert(tabBar.bounds, to: containerView).minY >= containerView.bounds.maxY
	}
}

// MARK: Private

private extension SceneCoordinator {

	// Reveal the destination column, then focus it. Works across collapsed (iPhone),
	// two-pane, and three-pane layouts, so arrow-key navigation isn’t limited to the
	// case where all columns are already visible.
	// <https://github.com/Ranchero-Software/NetNewsWire/issues/3138>
	func revealColumn(_ column: UISplitViewController.Column, thenFocus focus: @escaping @MainActor () -> Void) {
		if isRootSplitCollapsed {
			revealColumnInCollapsedMode(column, thenFocus: focus)
		} else {
			rootSplitViewController.showColumn(column, bypassDisplayModeRestriction: true)
			// Defer focus so becomeFirstResponder targets the revealed column, not the outgoing one.
			Task { @MainActor in
				focus()
			}
		}
	}

	func revealColumnInCollapsedMode(_ column: UISplitViewController.Column, thenFocus focus: @escaping @MainActor () -> Void) {
		// Wireloom: in a two-column split view the timeline is primary and its navigation controller holds the stack.
		let stackNavigationController = role.isFeeds ? mainFeedCollectionViewController.navigationController : mainTimelineViewController?.navigationController
		guard !isNavigationDisabled, let navController = stackNavigationController else {
			return
		}
		let targetViewController: UIViewController?
		switch column {
		case .primary:
			if role.isFeeds {
				targetViewController = mainFeedCollectionViewController
			} else {
				targetViewController = mainTimelineViewController
			}
		case .supplementary:
			targetViewController = mainTimelineViewController
		case .secondary:
			targetViewController = articleViewController
		default:
			targetViewController = nil
		}
		guard let targetViewController else {
			return
		}

		if navController.topViewController === targetViewController {
			// Already on the destination column — just move focus.
			Task { @MainActor in
				focus()
			}
		} else if navController.viewControllers.contains(targetViewController) {
			// Backward navigation. The pop fires navigationController(_:didShow:), which performs
			// the existing collapsed-mode cleanup. Don’t duplicate that here.
			navController.popToViewController(targetViewController, animated: true)
			focusWhenTransitionCompletes(in: navController, thenFocus: focus)
		} else {
			// Forward navigation — push the destination column onto the stack.
			rootSplitViewController.showColumn(column, bypassDisplayModeRestriction: true)
			focusWhenTransitionCompletes(in: navController, thenFocus: focus)
		}
	}

	/// Calls `handler` with the frontmost presented controller (such as Settings), so
	/// alerts can be presented over it. Waits for any presentation transition to finish.
	func withFrontmostController(_ handler: @escaping @MainActor (UIViewController) -> Void) {
		var controller: UIViewController = presentationBase
		while let presentedController = controller.presentedViewController, !presentedController.isBeingDismissed {
			controller = presentedController
		}

		if let transitionCoordinator = controller.transitionCoordinator {
			transitionCoordinator.animate(alongsideTransition: nil) { _ in
				handler(controller)
			}
		} else {
			handler(controller)
		}
	}

	// Focus once the navigation transition finishes, so becomeFirstResponder lands on the
	// revealed column rather than firing mid-animation. Falls back to the next runloop.
	func focusWhenTransitionCompletes(in navController: UINavigationController, thenFocus focus: @escaping @MainActor () -> Void) {
		if let transitionCoordinator = navController.transitionCoordinator {
			transitionCoordinator.animate(alongsideTransition: nil) { _ in
				focus()
			}
		} else {
			Task { @MainActor in
				focus()
			}
		}
	}

	func markArticlesWithUndo(_ articles: [Article], statusKey: ArticleStatus.Key, flag: Bool, completion: (() -> Void)? = nil, didMark: ((Bool) -> Void)? = nil) {
		guard let undoManager = undoManager,
			  let markReadCommand = MarkStatusCommand(initialArticles: articles, statusKey: statusKey, flag: flag, undoManager: undoManager, completion: completion, didMark: didMark) else {
			completion?()
			return
		}
		runCommand(markReadCommand)
	}

	func updateUnreadCount() {
		var count = 0
		for article in articles {
			if !article.status.read {
				count += 1
			}
		}
		if count != timelineUnreadCount {
			timelineUnreadCount = count
		}
	}

	func rebuildArticleDictionaries() {
		var idDictionary = [String: Article]()

		for article in articles {
			idDictionary[article.articleID] = article
		}

		_idToArticleDictionary = idDictionary
		articleDictionaryNeedsUpdate = false
	}

	func ensureFeedIsAvailableToSelect(_ sidebarItem: SidebarItem, completion: @escaping () -> Void) {
		Self.logger.debug("SceneCoordinator: ensureFeedIsAvailableToSelect")

		addToFilterExceptionsIfNecessary(sidebarItem)
		addVisibleSidebarItemsToFilterExceptions()

		rebuildBackingStores(completion: {
			self.treeControllerDelegate.resetFilterExceptions()
			completion()
		})
	}

	func addToFilterExceptionsIfNecessary(_ sidebarItem: SidebarItem?) {
		if isReadFeedsFiltered, let sidebarItemID = sidebarItem?.sidebarItemID {
			if sidebarItem is SmartFeed {
				treeControllerDelegate.addFilterException(sidebarItemID)
			} else if let folderFeed = sidebarItem as? Folder {
				if folderFeed.account?.existingFolder(withID: folderFeed.folderID) != nil {
					treeControllerDelegate.addFilterException(sidebarItemID)
				}
			} else if let feed = sidebarItem as? Feed {
				if feed.account?.existingFeed(withFeedID: feed.feedID) != nil {
					treeControllerDelegate.addFilterException(sidebarItemID)
					addParentFolderToFilterExceptions(feed)
				}
			}
		}
	}

	func addParentFolderToFilterExceptions(_ sidebarItem: SidebarItem) {
		guard let node = treeController.rootNode.descendantNodeRepresentingObject(sidebarItem as AnyObject),
			  let folder = node.parent?.representedObject as? Folder,
			  let folderSidebarItemID = folder.sidebarItemID else {
			return
		}

		treeControllerDelegate.addFilterException(folderSidebarItemID)
	}

	func addVisibleSidebarItemsToFilterExceptions() {
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		for sidebarItemNode in snapshot.itemIdentifiers {
			if let feed = sidebarItemNode.node.representedObject as? SidebarItem, let sidebarItemID = feed.sidebarItemID {
				treeControllerDelegate.addFilterException(sidebarItemID)
			}
		}
	}

	func queueRebuildBackingStores() {
		rebuildBackingStoresQueue.add(self, #selector(rebuildBackingStoresWithDefaults))
	}

	@objc func rebuildBackingStoresWithDefaults() {
		Self.logger.debug("SceneCoordinator: rebuildBackingStoresWithDefaults")

		rebuildBackingStores()
	}

	static var rebuildCount = 0

	func rebuildBackingStores(initialLoad: Bool = false, updateExpandedNodes: (() -> Void)? = nil, completion: (() -> Void)? = nil) {
#if DEBUG
		if initialLoad {
			Self.logger.debug("SceneCoordinator: rebuildBackingStores: #\(Self.rebuildCount) initialLoad == true")
		} else {
			Self.logger.debug("SceneCoordinator: rebuildBackingStores: #\(Self.rebuildCount)")
		}
		Self.rebuildCount += 1
#endif

		addToFilterExceptionsIfNecessary(timelineFeed)
		treeController.rebuild()
		treeControllerDelegate.resetFilterExceptions()

		updateExpandedNodes?()

		lastExpandedContainers = expandedContainers

		let snapshot = createSidebarSnapshot()
		mainFeedCollectionViewController.applySnapshot(snapshot, animatingDifferences: !initialLoad) { [weak self] in
			guard let self else {
				return
			}
			// The data source reflects the new snapshot only after the apply
			// completes — recomputing earlier would read the old layout.
			if self.currentFeedIndexPath != nil {
				self.currentFeedIndexPath = self.indexPathFor(self.timelineFeed as AnyObject)
			}
			completion?()
		}
	}

	private func createSidebarSnapshot() -> NSDiffableDataSourceSnapshot<String, SidebarItemNode> {
		var snapshot = NSDiffableDataSourceSnapshot<String, SidebarItemNode>()

		for i in 0..<treeController.rootNode.numberOfChildNodes {
			let sectionNode = treeController.rootNode.childAtIndex(i)!
			let sectionID = (sectionNode.representedObject as? Account)?.accountID ?? ""

			snapshot.appendSections([sectionID])

			if isExpanded(sectionNode) {
				var siNodes = [SidebarItemNode]()

				for node in sectionNode.childNodes {
					siNodes.append(SidebarItemNode(node))
					if isExpanded(node) {
						for child in node.childNodes {
							siNodes.append(SidebarItemNode(child))
						}
					}
				}

				snapshot.appendItems(siNodes, toSection: sectionID)
			}
		}

		return snapshot
	}

	func reconfigureSidebarItem(_ sidebarItem: SidebarItem) {
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot

		// Find all nodes that represent this sidebar item
		var nodesToReconfigure: [SidebarItemNode] = []
		for sidebarItemNode in snapshot.itemIdentifiers {
			if let nodeSidebarItem = sidebarItemNode.node.representedObject as? SidebarItem,
			   nodeSidebarItem.sidebarItemID == sidebarItem.sidebarItemID {
				nodesToReconfigure.append(sidebarItemNode)
			}
		}

		guard !nodesToReconfigure.isEmpty else {
			return
		}

		mainFeedCollectionViewController.reconfigureItems(nodesToReconfigure)
	}

	func sidebarContains(_ sidebarItem: SidebarItem) -> Bool {
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		for sidebarItemNode in snapshot.itemIdentifiers {
			if let nodeSidebarItem = sidebarItemNode.node.representedObject as? SidebarItem, nodeSidebarItem.sidebarItemID == sidebarItem.sidebarItemID {
				return true
			}
		}
		return false
	}

	func clearTimelineIfNoLongerAvailable() {
		if let feed = timelineFeed, !sidebarContains(feed) {
			selectFeed(nil, deselectArticle: true)
		}
	}

	func indexPathFor(_ object: AnyObject) -> IndexPath? {
		guard let node = treeController.rootNode.descendantNodeRepresentingObject(object) else {
			return nil
		}
		return indexPathFor(node)
	}

	func setTimelineFeed(_ sidebarItem: SidebarItem?, animated: Bool, completion: (() -> Void)? = nil) {
		timelineFeed = sidebarItem

		fetchAndReplaceArticlesAsync(animated: animated) {
			self.mainTimelineViewController?.reinitializeArticles(resetScroll: true)
			completion?()
		}
	}

	func updateShowNamesAndIcons() {
		let isStoryList = SmartFeedsController.shared.isStoryFeed(timelineFeed)
		if isStoryList { // Wireloom: Stories and Coverage Gaps rows name no source
			showFeedNames = .none
		} else if timelineFeed is Feed {
			showFeedNames = .byline
		} else {
			showFeedNames = .feed
		}

		// Wireloom: whether rows have the feed’s logo at their top left is decided by TimelineRowLayout, from the
		// settings, the kind of timeline, and what Automatic decides for this timeline.
		automaticShowsIcons = automaticSettingShowsIcons()
		showIcons = TimelineRowLayout.showsLogo(thumbnails: thumbnailsDisplayForLogo, feedIcons: AppDefaults.timelineFeedIconsDisplay, isStoryList: isStoryList, automaticShowsLogo: automaticShowsIcons)
	}

	/// What the Automatic setting decides for this timeline, before thumbnails are considered.
	func automaticSettingShowsIcons() -> Bool {
		if showFeedNames == .feed {
			return true
		}

		if showFeedNames == .none {
			return false
		}

		for article in articles {
			if let authors = article.authors {
				for author in authors {
					if author.avatarURL != nil {
						return true
					}
				}
			}
		}

		return false
	}

	func markExpanded(_ containerID: ContainerIdentifier) {
		expandedContainers.insert(containerID)
	}

	func markExpanded(_ containerIdentifiable: ContainerIdentifiable) {
		if let containerID = containerIdentifiable.containerID {
			markExpanded(containerID)
		}
	}

	func markExpanded(_ node: Node) {
		if let containerIdentifiable = node.representedObject as? ContainerIdentifiable {
			markExpanded(containerIdentifiable)
		}
	}

	func unmarkExpanded(_ containerID: ContainerIdentifier) {
		expandedContainers.remove(containerID)
	}

	func unmarkExpanded(_ containerIdentifiable: ContainerIdentifiable) {
		if let containerID = containerIdentifiable.containerID {
			unmarkExpanded(containerID)
		}
	}

	func unmarkExpanded(_ node: Node) {
		if let containerIdentifiable = node.representedObject as? ContainerIdentifiable {
			unmarkExpanded(containerIdentifiable)
		}
	}

	// MARK: Select Prev Unread

	@discardableResult
	func selectPrevUnreadArticleInTimeline() -> Bool {
		let startingRow: Int = {
			if let articleRow = currentArticleRow {
				return articleRow
			} else {
				return articles.count - 1
			}
		}()

		return selectPrevArticleInTimeline(startingRow: startingRow)
	}

	func selectPrevArticleInTimeline(startingRow: Int) -> Bool {

		guard startingRow >= 0 else {
			return false
		}

		for i in (0...startingRow).reversed() {
			let article = articles[i]
			if !article.status.read {
				selectArticle(article)
				return true
			}
		}

		return false

	}

	func selectPrevUnreadFeedFetcher() {

		let indexPath: IndexPath = {
			if currentFeedIndexPath == nil {
				return IndexPath(row: 0, section: 0)
			} else {
				return currentFeedIndexPath!
			}
		}()

		// Increment or wrap around the IndexPath
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		let numberOfSections = snapshot.numberOfSections
		let nextIndexPath: IndexPath = {
			if indexPath.row - 1 < 0 {
				if indexPath.section - 1 < 0 {
					let lastSection = numberOfSections - 1
					let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[lastSection])
					return IndexPath(row: count - 1, section: lastSection)
				} else {
					let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[indexPath.section - 1])
					return IndexPath(row: count - 1, section: indexPath.section - 1)
				}
			} else {
				return IndexPath(row: indexPath.row - 1, section: indexPath.section)
			}
		}()

		if selectPrevUnreadFeedFetcher(startingWith: nextIndexPath) {
			return
		}
		let lastSection = numberOfSections - 1
		let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[lastSection])
		let maxIndexPath = IndexPath(row: count - 1, section: lastSection)
		selectPrevUnreadFeedFetcher(startingWith: maxIndexPath)

	}

	@discardableResult
	func selectPrevUnreadFeedFetcher(startingWith indexPath: IndexPath) -> Bool {
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot

		for i in (0...indexPath.section).reversed() {

			let startingRow: Int = {
				if indexPath.section == i {
					return indexPath.row
				} else {
					let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[i])
					return count - 1
				}
			}()

			guard startingRow >= 0 else {
				continue
			}

			for j in (0...startingRow).reversed() {

				let prevIndexPath = IndexPath(row: j, section: i)
				guard let node = nodeFor(prevIndexPath), let unreadCountProvider = node.representedObject as? UnreadCountProvider else {
					assertionFailure()
					return true
				}

				if isExpanded(node) {
					continue
				}

				if unreadCountProvider.unreadCount > 0 {
					selectSidebarItem(indexPath: prevIndexPath, animations: [.scroll, .navigation])
					return true
				}

			}

		}

		return false

	}

	// MARK: Select Next Unread

	@discardableResult
	func selectFirstUnreadArticleInTimeline() -> Bool {
		return selectNextArticleInTimeline(startingRow: 0, animated: true)
	}

	@discardableResult
	func selectNextUnreadArticleInTimeline() -> Bool {
		let startingRow: Int = {
			if let articleRow = currentArticleRow {
				return articleRow + 1
			} else {
				return 0
			}
		}()

		return selectNextArticleInTimeline(startingRow: startingRow, animated: false)
	}

	func selectNextArticleInTimeline(startingRow: Int, animated: Bool) -> Bool {

		guard startingRow < articles.count else {
			return false
		}

		for i in startingRow..<articles.count {
			let article = articles[i]
			if !article.status.read {
				selectArticle(article, animations: [.scroll, .navigation])
				return true
			}
		}

		return false

	}

	func selectNextUnreadFeed(completion: @escaping () -> Void) {
		guard let indexPath = indexPathOfNextUnreadFeed() else {
			completion()
			return
		}
		selectSidebarItem(indexPath: indexPath, animations: [.scroll, .navigation], deselectArticle: false) {
			self.currentArticle = nil
			completion()
		}
	}

	/// Searches from the row after the current feed, then wraps around to the top.
	func indexPathOfNextUnreadFeed() -> IndexPath? {

		let indexPath: IndexPath = {
			if currentFeedIndexPath == nil {
				return IndexPath(row: -1, section: 0)
			} else {
				return currentFeedIndexPath!
			}
		}()

		// Increment or wrap around the IndexPath
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		let numberOfSections = snapshot.numberOfSections
		let nextIndexPath: IndexPath = {
			let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[indexPath.section])
			if indexPath.row + 1 >= count {
				if indexPath.section + 1 >= numberOfSections {
					return IndexPath(row: 0, section: 0)
				} else {
					return IndexPath(row: 0, section: indexPath.section + 1)
				}
			} else {
				return IndexPath(row: indexPath.row + 1, section: indexPath.section)
			}
		}()

		return indexPathOfUnreadFeed(startingWith: nextIndexPath) ?? indexPathOfUnreadFeed(startingWith: IndexPath(row: 0, section: 0))
	}

	func indexPathOfUnreadFeed(startingWith indexPath: IndexPath) -> IndexPath? {
		let snapshot = mainFeedCollectionViewController.currentSidebarSnapshot
		let numberOfSections = snapshot.numberOfSections

		for i in indexPath.section..<numberOfSections {

			let startingRow: Int = {
				if indexPath.section == i {
					return indexPath.row
				} else {
					return 0
				}
			}()

			let count = snapshot.numberOfItems(inSection: snapshot.sectionIdentifiers[i])
			for j in startingRow..<count {

				let nextIndexPath = IndexPath(row: j, section: i)
				guard let node = nodeFor(nextIndexPath), let unreadCountProvider = node.representedObject as? UnreadCountProvider else {
					assertionFailure()
					return nil
				}

				if isExpanded(node) {
					continue
				}

				if unreadCountProvider.unreadCount > 0 {
					return nextIndexPath
				}

			}

		}

		return nil

	}

	// MARK: Fetching Articles

	func emptyTheTimeline() {
		if !articles.isEmpty {
			replaceArticles(with: Set<Article>(), animated: false)
		}
	}

	func sortParametersDidChange() {
		replaceArticles(with: Set(articles), animated: true)
	}

	func replaceArticles(with unsortedArticles: Set<Article>, animated: Bool) {
		let sortedArticles = Array(unsortedArticles).sortedByDate(sortDirection, groupByFeed: groupByFeed)
		replaceArticles(with: sortedArticles, animated: animated)
	}

	// Always tells the timeline, even when the articles look unchanged — a matching model
	// doesn’t mean the displayed rows match.
	func replaceArticles(with sortedArticles: ArticleArray, animated: Bool) {
		articles = sortedArticles

		// Update currentArticle to the new instance if it’s still in the timeline.
		// If the article is no longer in the timeline, keep showing it anyway -
		// don’t blank the user’s screen just because the article filtered out.
		// Skip during state restoration so the restored article stays open.
		if !isRestoringState, let newArticle = sortedArticles.first(where: isCurrentArticle), newArticle !== currentArticle {
			currentArticle = newArticle
		}

		updateShowNamesAndIcons()
		if timelineRowsUseIcons {
			IconImageCache.shared.prefetchImagesForArticles(articles)
		}
		updateUnreadCount()
		mainTimelineViewController?.reloadArticles(animated: animated)
	}

	func queueFetchAndMergeArticles() {
		fetchAndMergeArticlesQueue.add(self, #selector(fetchAndMergeArticlesAsync))
	}

	@objc func fetchAndMergeArticlesAsync() {
		fetchAndMergeArticlesAsync(animated: true) {
			self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
			self.mainTimelineViewController?.restoreSelectionIfNecessary(adjustScroll: false)
		}
	}

	func fetchAndMergeArticlesAsync(animated: Bool = true, including additionalFetchers: [ArticleFetcher] = [], completion: (() -> Void)? = nil) {

		guard let timelineFeed = timelineFeed else {
			return
		}

		var fetchers: [Any] = [timelineFeed]
		fetchers += additionalFetchers as [Any]
		fetchUnsortedArticlesAsync(for: fetchers) { [weak self] (unsortedArticles) in
			// Keep current articles that the fetch didn’t return.
			guard let strongSelf = self else {
				return
			}
			let unsortedArticleKeys = unsortedArticles.articleIdentityKeys()
			var updatedArticles = unsortedArticles
			for article in strongSelf.articles {
				if !unsortedArticleKeys.contains(ArticleIdentityKey(article)) {
					updatedArticles.insert(article)
				}
				if article.account?.existingFeed(withFeedID: article.feedID) == nil {
					updatedArticles.remove(article)
				}
			}

			strongSelf.replaceArticles(with: updatedArticles, animated: animated)
			completion?()
		}

	}

	func cancelPendingAsyncFetches() {
		fetchSerialNumber += 1
		fetchRequestQueue.cancelAllRequests()
	}

	func fetchAndReplaceArticlesAsync(animated: Bool, emptyFirst: Bool = true, keepingCurrentArticle: Bool = false, completion: @escaping () -> Void) {
		// To be called when we need to do an entire fetch, but an async delay is okay.
		// Example: we have the Today feed selected, and the calendar day just changed.
		cancelPendingAsyncFetches()
		if emptyFirst {
			emptyTheTimeline()
		} else if keepingCurrentArticle, let article = currentArticle, let account = article.account {
			// The read filter would otherwise drop the article that’s showing.
			exceptionArticleFetcher = SingleArticleFetcher(account: account, articleID: article.articleID)
		}
		guard let timelineFeed = timelineFeed else {
			completion()
			return
		}

		var fetchers = [ArticleFetcher]()
		fetchers.append(timelineFeed)
		if exceptionArticleFetcher != nil {
			fetchers.append(exceptionArticleFetcher!)
			exceptionArticleFetcher = nil
		}

		fetchUnsortedArticlesAsync(for: fetchers) { [weak self] (articles) in
			self?.replaceArticles(with: articles, animated: animated)
			completion()
		}

	}

	func fetchUnsortedArticlesAsync(for representedObjects: [Any], completion: @escaping ArticleSetBlock) {
		// The callback will *not* be called if the fetch is no longer relevant — that is,
		// if it’s been superseded by a newer fetch, or the timeline was emptied, etc., it won’t get called.
		precondition(Thread.isMainThread)
		cancelPendingAsyncFetches()

		let fetchers = representedObjects.compactMap { $0 as? ArticleFetcher }
		let fetchOperation = FetchRequestOperation(id: fetchSerialNumber, hidingReadArticlesState: hidingReadArticlesState, fetchers: fetchers, findsThumbnailURLs: AppDefaults.timelineThumbnailsDisplay.thumbnailMode != nil) { [weak self] (articles, operation) in
			precondition(Thread.isMainThread)
			guard !operation.isCanceled, let strongSelf = self, operation.id == strongSelf.fetchSerialNumber else {
				return
			}
			completion(articles)
		}

		fetchRequestQueue.add(fetchOperation)
	}

	func timelineFetcherContainsAnyPseudoFeed() -> Bool {
		if timelineFeed is PseudoFeed {
			return true
		}
		return false
	}

	func timelineFetcherContainsAnyFolder() -> Bool {
		if timelineFeed is Folder {
			return true
		}
		return false
	}

	func timelineFetcherContainsAnyFeed(_ feeds: Set<Feed>) -> Bool {

		// Return true if there’s a match or if a folder contains (recursively) one of feeds

		if let feed = timelineFeed as? Feed {
			for oneFeed in feeds {
				if feed.feedID == oneFeed.feedID || feed.url == oneFeed.url {
					return true
				}
			}
		} else if let folder = timelineFeed as? Folder {
			for oneFeed in feeds {
				if folder.hasFeed(with: oneFeed.feedID) || folder.hasFeed(withURL: oneFeed.url) {
					return true
				}
			}
		}

		return false

	}

	// MARK: NSUserActivity

	func handleSelectFeed(_ userInfo: [AnyHashable: Any]?) {
		Self.logger.debug("SceneCoordinator: handleSelectFeed")

		guard let userInfo = userInfo,
			let sidebarItemIDUserInfo = userInfo[UserInfoKey.sidebarItemID] as? [String: String],
			let sidebarItemID = SidebarItemIdentifier(userInfo: sidebarItemIDUserInfo) else {
				return
		}

		treeControllerDelegate.addFilterException(sidebarItemID)

		switch sidebarItemID {

		case .smartFeed:
			guard let smartFeed = SmartFeedsController.shared.find(by: sidebarItemID) else { return }

			markExpanded(SmartFeedsController.shared)
			rebuildBackingStores(initialLoad: true, completion: {
				self.treeControllerDelegate.resetFilterExceptions()
				if let indexPath = self.indexPathFor(smartFeed) {
					self.selectSidebarItem(indexPath: indexPath) {
						self.mainFeedCollectionViewController.focus()
					}
				}
			})

		case .folder(let accountID, let folderName):
			guard let accountNode = self.findAccountNode(accountID: accountID),
				let account = accountNode.representedObject as? Account else {
				return
			}

			markExpanded(account)

			rebuildBackingStores(initialLoad: true, completion: {
				self.treeControllerDelegate.resetFilterExceptions()

				if let folderNode = self.findFolderNode(folderName: folderName, beginningAt: accountNode), let indexPath = self.indexPathFor(folderNode) {
					self.selectSidebarItem(indexPath: indexPath) {
						self.mainFeedCollectionViewController.focus()
					}
				}
			})

		case .feed(let accountID, let feedID):
			guard let accountNode = findAccountNode(accountID: accountID),
				let account = accountNode.representedObject as? Account,
				let feed = account.existingFeed(withFeedID: feedID) else {
				return
			}

			self.discloseFeed(feed, initialLoad: true) {
				self.mainFeedCollectionViewController.focus()
			}
		}
	}

	func handleReadArticle(_ userInfo: [AnyHashable: Any]?) {
		guard let userInfo = userInfo else {
			return
		}

		// Wireloom: an article in its feed, from a Stories, Coverage Gaps or Search tab, opens in the Feeds tab.
		if handOffToFeeds({ $0.handleReadArticle(userInfo) }) {
			return
		}

		// A deep link supersedes any in-flight state restoration.
		isRestoringState = false

		guard let articlePathUserInfo = userInfo[UserInfoKey.articlePath] as? [AnyHashable: Any],
			  let accountID = articlePathUserInfo[ArticlePathKey.accountID] as? String,
			  let accountName = articlePathUserInfo[ArticlePathKey.accountName] as? String,
			  let feedID = articlePathUserInfo[ArticlePathKey.feedID] as? String,
			  let articleID = articlePathUserInfo[ArticlePathKey.articleID] as? String,
			  let accountNode = findAccountNode(accountID: accountID, accountName: accountName),
			  let account = accountNode.representedObject as? Account else {
				  return
			  }

		exceptionArticleFetcher = SingleArticleFetcher(account: account, articleID: articleID)

		if restoreFeedSelection(userInfo, accountID: accountID, feedID: feedID, articleID: articleID) {
			return
		}

		guard let feed = account.existingFeed(withFeedID: feedID) else {
			return
		}

		discloseFeed(feed) {
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: {
				self.selectArticleInCurrentFeed(articleID, accountID: accountID)
			})
		}
	}

	func restoreFeedSelection(_ userInfo: [AnyHashable: Any], accountID: String, feedID: String, articleID: String) -> Bool {
		guard let sidebarItemIDUserInfo = userInfo[UserInfoKey.sidebarItemID] as? [String: String],
			  let sidebarItemID = SidebarItemIdentifier(userInfo: sidebarItemIDUserInfo) else {
			return false
		}

		// A handoff or deep link opens the article at the top — the persisted scroll
		// position belongs to launch state restoration, not to this article.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/5243>
		switch sidebarItemID {

		case .smartFeed, .folder:
			let found = selectSidebarItemAndArticle(sidebarItemID: sidebarItemID, accountID: accountID, articleID: articleID)
			if found {
				treeControllerDelegate.addFilterException(sidebarItemID)
			}
			return found

		case .feed:
			let found = selectSidebarItemAndArticle(sidebarItemID: sidebarItemID, accountID: accountID, articleID: articleID)
			if found {
				treeControllerDelegate.addFilterException(sidebarItemID)
				if let sidebarItemNode = nodeFor(sidebarItemID: sidebarItemID), let folder = sidebarItemNode.parent?.representedObject as? Folder, let folderSidebarItemID = folder.sidebarItemID {
					treeControllerDelegate.addFilterException(folderSidebarItemID)
				}
			}
			return found

		}
	}

	func findAccountNode(accountID: String, accountName: String? = nil) -> Node? {
		if let node = treeController.rootNode.descendantNode(where: { ($0.representedObject as? Account)?.accountID == accountID }) {
			return node
		}

		if let accountName = accountName, let node = treeController.rootNode.descendantNode(where: { ($0.representedObject as? Account)?.nameForDisplay == accountName }) {
			return node
		}

		return nil
	}

	func findFolderNode(folderName: String, beginningAt startingNode: Node) -> Node? {
		if let node = startingNode.descendantNode(where: { ($0.representedObject as? Folder)?.nameForDisplay == folderName }) {
			return node
		}
		return nil
	}

	func findSidebarItemNode(feedID: String, beginningAt startingNode: Node) -> Node? {
		if let node = startingNode.descendantNode(where: { ($0.representedObject as? Feed)?.feedID == feedID }) {
			return node
		}
		return nil
	}

	func selectSidebarItemAndArticle(sidebarItemID: SidebarItemIdentifier, accountID: String, articleID: String) -> Bool {
		guard let sidebarItemNode = nodeFor(sidebarItemID: sidebarItemID), let sidebarItemIndexPath = indexPathFor(sidebarItemNode) else {
			return false
		}

		selectSidebarItem(indexPath: sidebarItemIndexPath) {
			self.selectArticleInCurrentFeed(articleID, accountID: accountID)
		}

		return true
	}
}
