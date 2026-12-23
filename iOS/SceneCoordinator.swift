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
		return navigationController.undoManager
	}

	private var activityManager = ActivityManager()

	/// Wireloom: the scene’s router, which owns the tabs.
	weak var router: SceneRouter?

	/// Wireloom: which tab this coordinator is for.
	let role: CoordinatorRole

	/// Wireloom: the tab’s one navigation stack (SceneCoordinator+Stack.swift).
	let navigationController: TabNavigationController

	/// Wireloom: a change waiting for a push, pop, presentation or dismissal in flight to end (SceneCoordinator+Stack.swift).
	var pendingNavigationChange: PendingNavigationChange?

	/// Wireloom: the article cover, presented full screen over the tab bar controller (SceneCoordinator+Stack.swift).
	let articleNavigationController: ArticleNavigationController

	/// Wireloom: while a link to an article is followed, the cover stays up (`holdArticleCoverForLink`).
	var isArticleCoverHeld = false
	var articleCoverHoldSerialNumber = 0

	/// Wireloom: the cover’s presentation was asked for and may be waiting for a sheet’s transition to end.
	var isArticleCoverPresentationRequested = false

	/// Wireloom: the Feeds tab’s feeds list. Nil in the other tabs, whose first screen is their timeline.
	private var mainFeedCollectionViewController: MainFeedCollectionViewController?
	private(set) var mainTimelineViewController: MainTimelineViewController?
	private(set) var articleViewController: ArticleViewController?

	private let fetchAndMergeArticlesQueue = CoalescingQueue(name: "Fetch and Merge Articles", interval: 0.5)
	private let rebuildBackingStoresQueue = CoalescingQueue(name: "Rebuild The Backing Stores", interval: 0.5)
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

	/// Wireloom: the timeline’s feed and the article when their screens started to leave the stack, so a close clears
	/// only what still belongs to the screen that closed (`timelineWasClosed`, `articleWasClosed`).
	private var closingTimelineFeed: AnyObject?
	private var closingArticle: Article?
	/// What the reader last closed, so the arrow keys carry on from its row, which is no longer selected.
	private var lastClosedArticle: Article?
	private weak var lastClosedFeed: AnyObject?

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

	private let treeControllerDelegate = SidebarTreeControllerDelegate()
	private let treeController: TreeController

	var isNavigationDisabled = false

	// The article view is in the window only while its cover is presented.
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

	/// Wireloom: the feeds list’s row for the timeline’s feed, when the list shows it. Feeds tab only.
	/// The timeline is identified by its `SidebarItem` (`timelineFeed`), not by a row.
	var currentFeedIndexPath: IndexPath? {
		guard role.isFeeds, let timelineFeed else {
			return nil
		}
		return indexPathFor(timelineFeed as AnyObject)
	}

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

	/// Wireloom: the feeds list’s rows, in the order shown. Empty outside the Feeds tab.
	private var feedsListNodes: [Node] {
		guard let mainFeedCollectionViewController else {
			return []
		}
		return mainFeedCollectionViewController.currentSidebarSnapshot.itemIdentifiers.map { $0.node }
	}

	/// Wireloom: where the timeline’s feed is in `feedsListNodes`, when the list shows it.
	private func feedsListIndexOfTimelineFeed(in nodes: [Node]) -> Int? {
		guard let timelineFeed else {
			return nil
		}
		return nodes.firstIndex { $0.representedObject === timelineFeed as AnyObject }
	}

	/// The row above the timeline’s feed in the feeds list, without going round.
	var prevFeedsListItem: SidebarItem? {
		let nodes = feedsListNodes
		guard let index = feedsListIndexOfTimelineFeed(in: nodes), index > 0 else {
			return nil
		}
		return nodes[index - 1].representedObject as? SidebarItem
	}

	/// The row below the timeline’s feed in the feeds list, without going round.
	var nextFeedsListItem: SidebarItem? {
		let nodes = feedsListNodes
		guard let index = feedsListIndexOfTimelineFeed(in: nodes), index + 1 < nodes.count else {
			return nil
		}
		return nodes[index + 1].representedObject as? SidebarItem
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

	var timelineUnreadCount: Int = 0 {
		didSet {
			updateNavigationBarSubtitles(nil)
		}
	}

	/// Wireloom: never in Stories and Coverage Gaps, which show no unread count.
	private var isTimelineUnreadCountSubtitleShown: Bool {
		timelineFeed != nil && timelineUnreadCount > 0 && AppDefaults.unreadCountDisplay == .count && !SmartFeedsController.shared.isStoryFeed(timelineFeed)
	}

	/// Wireloom: one coordinator per tab. It makes its tab’s screens from the storyboard and its navigation
	/// controller, and sets itself as each one’s coordinator before any of their views can load.
	init(role: CoordinatorRole, hidingReadArticlesState: HidingReadArticlesState) {
		self.role = role
		self.hidingReadArticlesState = hidingReadArticlesState

		let storyboard = UIStoryboard.main
		let feedsList: MainFeedCollectionViewController? = role.isFeeds ? storyboard.instantiateController(ofType: MainFeedCollectionViewController.self) : nil
		let timeline = storyboard.instantiateController(ofType: MainTimelineViewController.self)
		let article = storyboard.instantiateController(ofType: ArticleViewController.self)
		// The Feeds tab starts on the feeds list; the others on their timeline. No view is loaded here.
		let rootViewController: UIViewController = feedsList ?? timeline
		self.navigationController = TabNavigationController(rootViewController: rootViewController)
		// The article is never in the tab’s stack: it is the root of its own navigation controller, presented over the tabs.
		self.articleNavigationController = ArticleNavigationController(rootViewController: article)

		// Wireloom: the Feeds tab’s list leaves out Stories and Coverage Gaps, which have their own tabs.
		// The tree is built when the tree controller is created. Only the Feeds tab shows it.
		if role.isFeeds {
			let smartFeeds = SmartFeedsController.shared
			treeControllerDelegate.excludedSmartFeedIDs = Set([smartFeeds.storiesFeed.sidebarItemID, smartFeeds.coverageGapsFeed.sidebarItemID].compactMap { $0 })
		}

		self.treeController = TreeController(delegate: treeControllerDelegate)

		super.init()

		feedsList?.coordinator = self
		timeline.coordinator = self
		article.coordinator = self
		self.mainFeedCollectionViewController = feedsList
		self.mainTimelineViewController = timeline
		self.articleViewController = article
		navigationController.coordinator = self
		articleNavigationController.coordinator = self
		configureArticleCover()
		updateNavigationBarSubtitles(nil)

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
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoriesListFilterDidChange(_:)), name: .StoriesListFilterDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTopicsDidChange(_:)), name: .TopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleTopicsDidChange(_:)), name: .StoryTopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSavedStoriesDidChange(_:)), name: .SavedStoriesDidChange, object: nil)

		NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
			Task { @MainActor in
				self?.userDefaultsDidChange()
			}
		}

		// Wireloom: Stories and Coverage Gaps list their smart feed from the start.
		if let pinnedSmartFeed = role.pinnedSmartFeed {
			selectFeed(pinnedSmartFeed)
		}
	}

	/// Wireloom: the Feeds tab’s list as it was left: expanded folders, the hide-read state and the read-feeds
	/// filter, and the list built from them. Called once at launch. Nothing reopens the feed or article that
	/// was showing: a launch starts every tab on its first screen.
	func loadSavedFeedsListState() {
		Self.logger.debug("SceneCoordinator: loadSavedFeedsListState")

		let stateInfo = StateRestorationInfo()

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
		_ = mainFeedCollectionViewController?.view

		rebuildBackingStores(initialLoad: true)

		// You can’t assign the Feeds Read Filter until we’ve built the backing stores at least once or there is nothing
		// for the filter to work with while we are waiting for the unread counts to initialize.
		treeControllerDelegate.isReadFiltered = stateInfo.hideReadFeeds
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

		if activityType == .readArticle {
			// Wireloom: an open article cover stays up while the activity finds its article.
			holdArticleCoverForLink()
		}

		selectFeed(nil) {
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

	/// Wireloom: true in Stories and Coverage Gaps, where a source chosen for the article in the article
	/// view is shown there in place. The article view has its source menu only then.
	var showsCoverageSourcesInPlace: Bool {
		SmartFeedsController.shared.isStoryFeed(timelineFeed)
	}

	/// Wireloom: shows the article of a source chosen in the article view’s Coverage section or source menu.
	/// In Stories and Coverage Gaps only the article view changes: the timeline and its selected row stay as they are.
	func showCoverageSource(_ sourceArticle: Article) {
		switch StorySourceChoice.choice(isStoryList: showsCoverageSourcesInPlace, rowArticle: currentArticle, sourceArticle: sourceArticle) {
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

	/// Opens Settings on one of its screens: AI Summaries from the AI Summary panel, Coverage Gaps from the Coverage Gap panel.
	func showStoriesSettings(_ initialScreen: SettingsView.InitialScreen = .aiSummaries) {
		// Wireloom: the coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showStoriesSettings(initialScreen)
			return
		}
		presentSettings(initialScreen: initialScreen)
	}

	// MARK: Coverage Gaps (Wireloom)

	/// True when the article in the article view is shown from the Coverage Gaps list: it then
	/// shows a closed gap too in its Coverage section (Coverage Gaps design 8.1). Search results are another list.
	var isArticleShownFromCoverageGaps: Bool {
		!isSearching && SmartFeedsController.shared.isCoverageGapsFeed(timelineFeed)
	}

	/// Show Details in the article’s Coverage section: the panel, anchored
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
		present(hostingController)
	}

	/// Label Feeds…: Feed Lean Labels in a sheet (tall on iPad), showing only the feeds with no label when there are any (design 4.3).
	func showFeedLeanLabels() {
		let showsOnlyUnlabelled = CoverageGapModel.shared.feedMix.unlabelledCount > 0
		let labelsView = CoverageGapLabelFeedsSheet(showsOnlyUnlabelled: showsOnlyUnlabelled)
		// A tall sheet on iPad: the list is long.
		let hostingController = TallSheet.hostingController(rootView: labelsView, presenter: frontmostPresenter, phoneContentSize: UIViewController.formSheetSize)
		present(hostingController)
	}

	/// Search for This Story: the search field, searching every article for `searchText` (decision 12).
	func searchAllArticles(for searchText: String) {
		// Wireloom: searching is the Search tab’s.
		router?.showSearch(for: searchText)
	}

	/// Wireloom: where the search for the frontmost controller starts: the tab bar controller, so a sheet can
	/// go over any tab, even when this coordinator’s tab isn’t on screen.
	private var presentationBase: UIViewController {
		router?.tabBarController ?? navigationController
	}

	/// Wireloom: the topmost presented controller that isn’t being dismissed, from the tab bar controller up:
	/// the presenter of every sheet, alert and the article cover.
	var frontmostPresenter: UIViewController {
		var controller: UIViewController = presentationBase
		while let presentedController = controller.presentedViewController, !presentedController.isBeingDismissed {
			controller = presentedController
		}
		return controller
	}

	/// Wireloom: the article cover’s presentation (PrePublishDesign.md 7.1): full screen over everything, zooming
	/// out of the current article’s row and back into it, or the system’s default transition when the row isn’t on
	/// screen. Anything presented with `.currentContext` from the cover (the image viewer) covers the cover.
	private func configureArticleCover() {
		articleNavigationController.modalPresentationStyle = .fullScreen
		articleNavigationController.definesPresentationContext = true
		articleNavigationController.preferredTransition = .zoom { [weak self] _ in
			MainActor.assumeIsolated {
				self?.articleCoverZoomSourceView()
			}
		}
	}

	/// Wireloom: false while another tab is selected. A coordinator that isn’t on screen doesn’t navigate.
	/// Its stack leaves the window while its article cover is up, so the cover counts too.
	var isTabOnScreen: Bool {
		navigationController.viewIfLoaded?.window != nil || articleNavigationController.viewIfLoaded?.window != nil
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

	/// Wireloom: focuses the article when its cover is up, else the screen on top of the tab’s stack.
	func resetFocus() {
		let topViewController = navigationController.topViewController
		if let articleViewController, isArticleCoverUp {
			articleViewController.focus()
		} else if let mainFeedCollectionViewController, topViewController === mainFeedCollectionViewController {
			mainFeedCollectionViewController.focus()
		} else {
			mainTimelineViewController?.focus()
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
		// Wireloom: searching is the Search tab’s.
		router?.showSearch(for: nil)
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

		// Wireloom: only the Feeds tab discloses, and only while it’s on screen.
		guard role.isFeeds && isTabOnScreen else {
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
			self.selectFeed(nil)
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
		guard role.writesSavedState else {
			return
		}
		hidingReadArticlesState.save()
		saveExpandedContainers()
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
		fetchAndMergeArticlesAsync(animated: true, including: [articleFetcher]) {
			self.mainTimelineViewController?.reinitializeArticles(resetScroll: false)
			// Wireloom: the article isn’t reopened: in a navigation stack that would push it over the timeline.
			self.mainTimelineViewController?.restoreSelectionIfNecessary(adjustScroll: false)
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

	/// When the article view is showing, or its cover is wanted, the article stays open, and in the timeline.
	/// During navigation, deselecting would collide with the change that’s underway.
	private var keepsCurrentArticleInTimeline: Bool {
		if isNavigationDisabled {
			return true
		}
		return isArticleViewControllerShowing || wantsArticleCover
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

	/// The feeds list’s row’s node. Feeds tab only.
	func nodeFor(_ indexPath: IndexPath) -> Node? {
		mainFeedCollectionViewController?.sidebarItemNode(for: indexPath)?.node
	}

	/// The feeds list’s row for a node, when the list shows it. Feeds tab only.
	func indexPathFor(_ node: Node) -> IndexPath? {
		guard let mainFeedCollectionViewController else {
			return nil
		}
		return mainFeedCollectionViewController.indexPath(for: SidebarItemNode(node))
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
		// Wireloom: Stories and Coverage Gaps show no unread count.
		if SmartFeedsController.shared.isStoryFeed(node.representedObject) {
			return 0
		}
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

	/// Wireloom: the feeds list changed between its full and filtered forms (design 5.3), so the
	/// current feed’s row moved, or is no longer in the list.
	func feedsListLayoutDidChange() {
		mainFeedCollectionViewController?.updateFeedSelection(animations: [])
	}

	/// Wireloom: the Feeds tab’s health filter rebuilds the feeds list. `rebuildBackingStores` is file-private.
	func rebuildFeedsList(completion: (() -> Void)? = nil) {
		rebuildBackingStores(completion: completion)
	}

	/// The entry point for choosing a timeline: a feed, folder or smart feed, or nil for none. In the Feeds tab
	/// its timeline is pushed over the feeds list (nil pops back to the list); a row of the list is chosen through
	/// `MainFeedCollectionViewController.selectSidebarItem(indexPath:animations:)`.
	func selectFeed(_ sidebarItem: SidebarItem?, animations: Animations = [], deselectArticle: Bool = true, completion: (() -> Void)? = nil) {
		Self.logger.debug("SceneCoordinator: selectFeed")

		// Wireloom: a feed the Feeds tab’s health filter leaves out is shown by removing the filter first.
		if let sidebarItem, let mainFeedCollectionViewController, mainFeedCollectionViewController.isHealthFilterActive, indexPathFor(sidebarItem as AnyObject) == nil {
			mainFeedCollectionViewController.setHealthFilter(nil) { [weak self] in
				self?.selectFeed(sidebarItem, animations: animations, deselectArticle: deselectArticle, completion: completion)
			}
			return
		}

		// Compared by identity: the same feed just makes sure its timeline is showing.
		guard sidebarItem.map({ $0 as AnyObject }) !== timelineFeed.map({ $0 as AnyObject }) else {
			if sidebarItem != nil {
				showTimeline(animated: true)
			}
			completion?()
			return
		}

		if deselectArticle {
			selectArticle(nil)
		}

		if let sidebarItem {
			activityManager.selecting(sidebarItem: sidebarItem)
			showTimeline(animated: true)
			setTimelineFeed(sidebarItem, animated: false) {
				if self.isReadFeedsFiltered {
					self.rebuildBackingStores()
				}
				completion?()
			}
		} else {
			setTimelineFeed(nil, animated: false) {
				if self.isReadFeedsFiltered {
					self.rebuildBackingStores()
				}
				self.activityManager.invalidateSelecting()
				self.popToRoot()
				completion?()
			}
		}
		// After `setTimelineFeed` has set the timeline’s feed, from which the row is found.
		mainFeedCollectionViewController?.updateFeedSelection(animations: animations)
		updateNavigationBarSubtitles(nil)
	}

	func selectPrevFeed() {
		if handOffToFeeds({ $0.selectPrevFeed() }) {
			return
		}
		if isFeedsListOnTop {
			// Wireloom: on the feeds list the keyboard moves its selection; Right Arrow or Return opens it.
			moveFeedsListSelection(by: -1)
			return
		}
		if let sidebarItem = prevFeedsListItem {
			selectFeed(sidebarItem, animations: [.navigation, .scroll])
		}
	}

	func selectNextFeed() {
		if handOffToFeeds({ $0.selectNextFeed() }) {
			return
		}
		if isFeedsListOnTop {
			moveFeedsListSelection(by: 1)
			return
		}
		if let sidebarItem = nextFeedsListItem {
			selectFeed(sidebarItem, animations: [.navigation, .scroll])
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

	/// Wireloom: a row of the feeds sections in the iPad tab sidebar (`FeedsSidebarGroup`), sent by the router
	/// once the Feeds tab is selected. A smart feed or folder is selected as a tap in the feeds list selects
	/// it, so its timeline is pushed over the feeds list; an account, which has no timeline on iOS, pops to
	/// the feeds list and is expanded and scrolled to.
	func openFromTabSidebar(_ target: FeedsSidebarTarget) {
		guard role.isFeeds else {
			return
		}
		if isSearching {
			mainTimelineViewController?.hideSearch()
		}
		switch target {
		case .smartFeed(let sidebarItemID):
			guard let smartFeed = SmartFeedsController.shared.find(by: sidebarItemID) else {
				return
			}
			selectSmartFeed(smartFeed, completion: nil)
		case .folder(let accountID, let folderID):
			guard let account = AccountManager.shared.existingAccount(accountID: accountID),
				  let folder = account.existingFolder(withID: folderID) else {
				return
			}
			markExpanded(account)
			ensureFeedIsAvailableToSelect(folder) {
				self.selectFeed(folder, animations: [.navigation, .scroll])
			}
		case .account(let accountID):
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				return
			}
			let revealAccount = { [weak self] in
				guard let self else {
					return
				}
				self.popToRoot()
				self.mainFeedCollectionViewController?.expandAndRevealAccount(account)
			}
			if let mainFeedCollectionViewController, mainFeedCollectionViewController.isHealthFilterActive {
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

	func selectArticle(_ article: Article?, animations: Animations = [], markingRead: Bool = true, changingColumns: Bool = true) {
		guard article != currentArticle || isReselectingHiddenArticle(article) else {
			showCurrentArticleInArticleView() // Wireloom: selecting the same row again while another source is shown
			if article != nil && !wantsArticleCover {
				// Wireloom: the row of the current article always shows it, also while its cover is leaving
				// or when it was never presented.
				showArticle(animated: true)
			}
			return
		}
		if article == currentArticle {
			reportReselectedHiddenArticle(article)
		}

		currentArticle = article
		activityManager.reading(feed: timelineFeed, article: article)

		if article == nil {
			// Wireloom: while a link is followed the cover stays up, showing its article until the next one.
			if !isArticleCoverHeld {
				articleViewController?.article = nil
			}
			if changingColumns {
				popToTimeline()
			}
			mainTimelineViewController?.updateArticleSelection(animations: animations)
			return
		}

		showArticle(animated: true)

		// Mark article as read before navigating to it, so the read status does not flash unread/read on display
		// Wireloom: in Stories and Coverage Gaps opening a row marks every source’s article in its story, whatever
		// the Mark as Read setting: opening is the only thing that marks a story read there.
		if markingRead, AppDefaults.markReadBehavior != .manual || isArticleShownFromStoryList, let article {
			markArticles(Set(StoryReadMarking.articlesForMarkingListRead([article], isStoryFeed: isArticleShownFromStoryList)), statusKey: .read, flag: true)
		}

		mainTimelineViewController?.updateArticleSelection(animations: animations)
		articleViewController?.article = article
	}

	/// Selecting the current article while the article view isn’t showing should show it again.
	/// <https://github.com/Ranchero-Software/NetNewsWire/issues/5516>
	private func isReselectingHiddenArticle(_ article: Article?) -> Bool {
		article != nil && !isArticleViewControllerShowing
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
		Article cover wanted: \(wantsArticleCover)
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
		if !wantsArticleCover {
			// Wireloom: in the list the keyboard moves its selection; Right Arrow or Return opens the article.
			moveTimelineSelection(by: -1)
			return
		}
		if let article = prevArticle {
			selectArticle(article, animations: [.navigation, .scroll])
		}
	}

	func selectNextArticle() {
		if !wantsArticleCover {
			moveTimelineSelection(by: 1)
			return
		}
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

		selectPrevUnreadFeed()
		selectPrevUnreadArticleInTimeline()
	}

	/// The feed or folder that Next Unread would select after the current timeline, without selecting it.
	func nextSidebarItemWithUnreadArticles() -> SidebarItem? {
		// Wireloom: no next feed or folder outside the Feeds role.
		guard role.isFeeds else {
			return nil
		}
		return nextUnreadFeedsListItem()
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

		// Wireloom: an open article cover stays up across the hop, also when the next feed is selected later
		// (a feed the health filter hides); showing the next article ends the hold.
		holdArticleCoverForLink()

		selectNextUnreadFeed {
			// The timeline’s push from selectFeed may still be animating when
			// this completion fires — the async data fetch can outrun the push animation
			// in compact mode. Wait for the in-flight transition before pushing the
			// article view controller, or UIKit aborts with NSInternalInconsistencyException
			// from -[UINavigationController pushViewController:transition:forceImmediate:].
			// Wireloom: from the top of the new timeline. The article on screen stays the current article until
			// another is selected, so with no unread article loaded it stays shown and its commands still act on it.
			if let coordinator = self.navigationController.transitionCoordinator {
				coordinator.animate(alongsideTransition: nil) { _ in
					self.selectNextArticleAfterUnreadFeedHop()
				}
			} else {
				self.selectNextArticleAfterUnreadFeedHop()
			}
		}
	}

	/// Wireloom: the first article of the feed Next Unread moved to. With none, the cover’s hold ends and the article
	/// on screen stays.
	private func selectNextArticleAfterUnreadFeedHop() {
		if !selectNextArticleInTimeline(startingRow: 0, animated: false) {
			endArticleCoverHold()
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
		// Wireloom: Mark All as Read does nothing in Stories and Coverage Gaps.
		guard canMarkAllAsReadInTimeline else {
			return
		}
		// Wireloom: only the Feeds tab has a feeds list to go back to.
		guard role.isFeeds else {
			markAllAsReadInTimeline(articlesToMark, completion: completion)
			return
		}
		markAllAsReadInTimeline(articlesToMark) {
			self.popToRoot()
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
				if self.navigationController.traitCollection.horizontalSizeClass == .compact {
					DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: ensureAndSelect)
				} else {
					ensureAndSelect()
				}
			}
		})
	}

	func showSettings() {
		// Wireloom: the coordinator of the tab on screen presents it.
		if let router, router.presentingCoordinator !== self {
			router.presentingCoordinator.showSettings()
			return
		}
		presentSettings(initialScreen: nil)
	}

	func showCurrentActivity() {
		let hostingController = UIHostingController(rootView: NavigationStack { CurrentActivityView() })
		if let sheet = hostingController.sheetPresentationController {
			sheet.detents = [.medium(), .large()]
			sheet.prefersGrabberVisible = true
		}
		present(hostingController)
	}

	func showAccountInspector(for account: Account) {
		let hostingController = UIHostingController(rootView: NavigationStack { AccountInspectorView(account: account, isModal: true) })
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize
		present(hostingController)
	}

	func showNotificationInspector(for account: Account) {
		let hostingController = UIHostingController(rootView: AccountNotificationInspectorView(account: account))
		hostingController.modalPresentationStyle = .formSheet
		present(hostingController)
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
		present(feedInspectorNavController)
	}

	func showAddFeed(initialFeed: String? = nil, initialFeedName: String? = nil, initialMode: AddFeedMode? = nil) {

		// The sheet appears over the current screen, so the feed and article selection stay as they are.
		// <https://github.com/Ranchero-Software/NetNewsWire/issues/4352>

		let addFeedView = AddFeedView(initialFeed: initialFeed, initialFeedName: initialFeedName, initialMode: initialMode)
		// A tall sheet on iPad, so the list of sources has room.
		let hostingController = TallSheet.hostingController(rootView: addFeedView, presenter: frontmostPresenter, phoneContentSize: UIViewController.formSheetSize)

		// Presenting over an active nav-bar-hosted search bar crashes inside UIKit.
		guard let mainTimelineViewController else {
			present(hostingController)
			return
		}
		mainTimelineViewController.hideSearch {
			self.present(hostingController)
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
		present(hostingController)
	}

	func showFullScreenImage(image: UIImage, imageTitle: String?, transition: ImageTransition) {
		let imageVC = UIStoryboard.main.instantiateController(ofType: ImageViewController.self)
		imageVC.image = image
		imageVC.imageTitle = imageTitle
		imageVC.transition = transition
		let navController = UINavigationController(rootViewController: imageVC)
		navController.modalPresentationStyle = .currentContext
		navController.transitioningDelegate = transition
		present(navController)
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
		} else {
			mainFeedCollectionViewController?.openInAppBrowser() // Wireloom: only the Feeds tab has a feeds list
		}
	}

	func beganBrowsing(url: URL) {
		activityManager.browsing(url: url)
	}

	func endedBrowsing() {
		activityManager.invalidateBrowsing()
	}

	/// Wireloom: the reader chose, in the tab bar, the tab that is already showing. Below the tab’s first screen
	/// UIKit pops the stack to it. On the first screen this scrolls its list to the top.
	func scrollRootListToTopIfShown() {
		guard navigationController.viewControllers.count == 1 else {
			return
		}
		let listView: UIScrollView?
		if let mainFeedCollectionViewController {
			listView = mainFeedCollectionViewController.isViewLoaded ? mainFeedCollectionViewController.collectionView : nil
		} else if let mainTimelineViewController, mainTimelineViewController.isViewLoaded {
			listView = mainTimelineViewController.collectionView
		} else {
			listView = nil
		}
		guard let listView else {
			return
		}
		let topOffset = CGPoint(x: listView.contentOffset.x, y: -listView.adjustedContentInset.top)
		listView.setContentOffset(topOffset, animated: true)
	}

	// Widget deep links have no account ID, so a nil accountID matches any account.
	func selectArticleInCurrentFeed(_ articleID: String, accountID: String?) {
		if let article = self.articles.first(where: { $0.articleID == articleID && (accountID == nil || $0.accountID == accountID) }) {
			self.selectArticle(article)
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
		// Wireloom: sheets are presented from the frontmost controller (`present`), which is the article cover
		// while it is up, so the one looked at is the frontmost. Something under another sheet stays.
		let presentedController = frontmostPresenter
		guard presentedController.presentingViewController != nil else {
			return
		}
		guard presentedController.isKind(of: SFSafariViewController.self) || presentedController is UIHostingController<SettingsView> else {
			return
		}
		presentedController.dismiss(animated: true, completion: nil)
	}

}

// MARK: Keyboard (Wireloom)

/// A hardware keyboard on iPhone and iPad (Technotes/iOSNavigation.md, "Keyboard"). In a list, Up and Down Arrow
/// move the list’s selection without opening it, and Right Arrow and Return open the selected row: the feeds list
/// pushes the feed’s articles, an article list presents the article cover. In a feed’s articles in the Feeds tab,
/// Left Arrow goes back to the feeds list. In the cover, Left Arrow and Escape close it (`closeArticle()`).
/// Each command is offered only where it does something (`canNavigateTo…`, ListKeyboardValidation.swift), and
/// focus goes to the screen then on top.
extension SceneCoordinator {

	/// Left Arrow in a timeline: only a feed’s articles in the Feeds tab have a screen to go back to.
	var canNavigateToFeeds: Bool {
		role.isFeeds && !isNavigationDisabled && wantsInStack(mainTimelineViewController) && !wantsArticleCover
	}

	/// Right Arrow, Return and Tab in the feeds list: it is on top and has rows.
	var canNavigateToTimeline: Bool {
		!isNavigationDisabled && isFeedsListOnTop && !feedsListNodes.isEmpty
	}

	/// Right Arrow and Return in a timeline: it has articles.
	var canNavigateToDetail: Bool {
		!isNavigationDisabled && !articles.isEmpty
	}

	/// Left Arrow in a feed’s articles: back to the feeds list, then focus it.
	func navigateToFeeds() {
		guard canNavigateToFeeds else {
			return
		}
		popToRoot()
		focusWhenTransitionCompletes { [weak self] in
			self?.mainFeedCollectionViewController?.focus()
		}
	}

	/// Right Arrow, Return and Tab in the feeds list: pushes the selected row’s articles (the first row’s when none
	/// is selected), then focuses them.
	func navigateToTimeline() {
		guard canNavigateToTimeline, let mainFeedCollectionViewController, mainFeedCollectionViewController.isViewLoaded else {
			return
		}
		let collectionView = mainFeedCollectionViewController.collectionView
		let indexPath = collectionView?.indexPathsForSelectedItems?.first ?? feedsListNodes.first.flatMap { indexPathFor($0) }
		guard let indexPath, let sidebarItem = nodeFor(indexPath)?.representedObject as? SidebarItem else {
			return
		}
		selectFeed(sidebarItem, animations: [.navigation, .scroll])
		focusWhenTransitionCompletes { [weak self] in
			self?.mainTimelineViewController?.focus()
		}
	}

	/// Right Arrow and Return in a timeline: presents the cover with the selected row’s article (the current
	/// article’s, else the first row’s, when none is selected). The cover focuses the article when it appears.
	func navigateToDetail() {
		guard canNavigateToDetail else {
			return
		}
		let selectedRow = mainTimelineViewController?.collectionView?.indexPathsForSelectedItems?.first?.item
		let row = selectedRow.flatMap { $0 < articles.count ? $0 : nil } ?? currentArticleRow ?? 0
		selectArticle(articles[row], animations: [.scroll, .select, .navigation])
	}
}

private extension SceneCoordinator {

	/// The Feeds tab with its feeds list on top: no feed’s articles pushed or about to be.
	var isFeedsListOnTop: Bool {
		role.isFeeds && !wantsInStack(mainTimelineViewController)
	}

	/// Up and Down Arrow on the feeds list: the row above or below the selected one, or the first or last row
	/// when none is selected. Only the list’s selection moves.
	func moveFeedsListSelection(by offset: Int) {
		guard let mainFeedCollectionViewController, mainFeedCollectionViewController.isViewLoaded, let collectionView = mainFeedCollectionViewController.collectionView else {
			return
		}
		let nodes = feedsListNodes
		guard !nodes.isEmpty else {
			return
		}
		let selectedIndex = collectionView.indexPathsForSelectedItems?.first.flatMap { nodeFor($0) }.flatMap { selectedNode in
			nodes.firstIndex { $0 === selectedNode }
		}
		let index: Int
		if let selectedIndex {
			index = min(max(selectedIndex + offset, 0), nodes.count - 1)
		} else if let lastClosedFeed, let closedIndex = nodes.firstIndex(where: { $0.representedObject === lastClosedFeed }) {
			index = min(max(closedIndex + offset, 0), nodes.count - 1)
		} else {
			index = offset > 0 ? 0 : nodes.count - 1
		}
		guard let indexPath = indexPathFor(nodes[index]) else {
			return
		}
		collectionView.selectItemAndScrollIfNotVisible(at: indexPath, animations: [.scroll])
	}

	/// Up and Down Arrow in a timeline while its article cover is down: the row above or below the selected one,
	/// or the first or last row when none is selected. Only the list’s selection moves; nothing is marked read.
	func moveTimelineSelection(by offset: Int) {
		guard let mainTimelineViewController, mainTimelineViewController.isViewLoaded, let collectionView = mainTimelineViewController.collectionView, !articles.isEmpty else {
			return
		}
		let row: Int
		if let selectedRow = collectionView.indexPathsForSelectedItems?.first?.item {
			row = min(max(selectedRow + offset, 0), articles.count - 1)
		} else if let lastClosedArticle, let closedRow = articles.firstIndex(where: { $0.articleID == lastClosedArticle.articleID && $0.accountID == lastClosedArticle.accountID }) {
			row = min(max(closedRow + offset, 0), articles.count - 1)
		} else {
			row = offset > 0 ? 0 : articles.count - 1
		}
		collectionView.selectItemAndScrollIfNotVisible(at: IndexPath(item: row, section: 0), animations: [.scroll])
	}
}

// MARK: Closing Screens (Wireloom)

extension SceneCoordinator {

	/// The timeline left the Feeds tab’s stack (MainTimelineViewController.viewDidDisappear, or the article’s when
	/// both went at once). Only when the coordinator no longer wants the timeline on its stack (`wantsInStack`) did
	/// the reader go back: then the feed selection and its activities are cleared. When it is wanted (in the stack
	/// again, or a waiting change will push it), a newer selection replaced it, and that selection stays.
	/// The other tabs’ timeline is their first screen and never leaves.
	func timelineWasClosed() {
		let isWanted = wantsInStack(mainTimelineViewController)
		let isSameFeed = closingTimelineFeed === timelineFeed.map({ $0 as AnyObject })
		closingTimelineFeed = nil
		guard role.isFeeds, !isWanted, isSameFeed else {
			return
		}
		activityManager.invalidateCurrentActivities()
		lastClosedFeed = timelineFeed.map { $0 as AnyObject }
		selectFeed(nil, animations: [.scroll, .select, .navigation])
	}

	/// The article cover was dismissed (ArticleNavigationController.viewDidDisappear), once per real close, by the
	/// close button, Escape, the system’s gestures or the coordinator. Only when the coordinator no longer wants the
	/// cover did the reader close it: then the current article, its row’s selection and the reading activity are
	/// cleared. When it is wanted (a waiting change will present it again), a newer article replaced it, and that
	/// article stays.
	func articleWasClosed() {
		// Whatever happens below, the record of what closed is used up.
		defer {
			closingArticle = nil
		}
		guard !wantsArticleCover else {
			return
		}
		if role.isFeeds && !navigationController.viewControllers.contains(where: { $0 === mainTimelineViewController }) {
			// The stack went straight to the feeds list under the cover: the timeline went too, without appearing.
			timelineWasClosed()
		}

		// A newer article chosen while this one was leaving stays.
		let isSameArticle = closingArticle.map { isCurrentArticle($0) } ?? (currentArticle == nil)
		guard isSameArticle else {
			return
		}
		lastClosedArticle = closingArticle ?? currentArticle
		currentArticle = nil
		mainTimelineViewController?.updateArticleSelection(animations: [.scroll, .select, .navigation])
		activityManager.invalidateReading()
	}

	/// The timeline starts to leave the stack (MainTimelineViewController.viewWillDisappear with
	/// `isMovingFromParent`): the feed it shows, for `timelineWasClosed`.
	func timelineWillClose() {
		closingTimelineFeed = timelineFeed.map { $0 as AnyObject }
	}

	/// The article cover starts to be dismissed (ArticleNavigationController.viewWillDisappear): the article it shows,
	/// and the timeline’s feed when the timeline has left the stack under it, for `articleWasClosed`.
	func articleWillClose() {
		closingArticle = currentArticle
		if !navigationController.viewControllers.contains(where: { $0 === mainTimelineViewController }) {
			closingTimelineFeed = timelineFeed.map { $0 as AnyObject }
		}
	}

	/// The reader let go of an interactive dismissal of the article cover: it stays, and so does its article.
	func articleCloseWasCancelled() {
		closingArticle = nil
		closingTimelineFeed = nil
	}

	/// The close button, Escape and the left arrow key: the article cover goes, and the list under it shows.
	func closeArticle() {
		guard !isNavigationDisabled else {
			return
		}
		// The reader’s close wins over a link holding the cover.
		endArticleCoverHold()
		popToTimeline()
	}

	/// The timeline’s Mark All as Read button, for the keyboard command’s confirmation to point at.
	var timelineMarkAllAsReadButton: UIBarButtonItem? {
		mainTimelineViewController?.markAllAsReadButton
	}
}

// MARK: Tab Layout (Wireloom)

extension SceneCoordinator {

	/// The Search tab: back to the results and into the search field, searching every article for `searchText`
	/// when given. Without text, a search the user left is left as it is.
	func activateSearch(for searchText: String?) {
		guard role.isSearch else {
			return
		}
		if searchText == nil && isSearching {
			return
		}
		popToRoot()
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
		if articleUserInfo != nil {
			// An open article cover stays up while the list finds the article.
			holdArticleCoverForLink()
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

	/// In a Stories, Coverage Gaps or Search tab, commands about feeds and folders go to the Feeds tab:
	/// the router selects it, then runs `action` on its coordinator. True when handed off.
	private func handOffToFeeds(_ action: @escaping @MainActor (SceneCoordinator) -> Void) -> Bool {
		guard !role.isFeeds, let router else {
			return false
		}
		router.show(.feeds, then: action)
		return true
	}

	/// The one coordinator that handles theme downloads: the one on screen.
	private var isPresentingCoordinator: Bool {
		guard let router else {
			return true
		}
		return router.presentingCoordinator === self
	}

	/// The one way the coordinator presents a sheet, an alert or the article cover: from the topmost presented
	/// controller that isn’t being dismissed, starting at the tab bar controller, once any presentation in flight
	/// has ended. While the article cover is up, that is the cover, or what it presented.
	/// `isStillWanted`, when given, is asked at the moment of presenting, after any wait.
	func present(_ viewController: UIViewController, animated: Bool = true, isStillWanted: (@MainActor () -> Bool)? = nil) {
		withFrontmostController { presenter in
			if let isStillWanted, !isStillWanted() {
				return
			}
			// Never present a controller twice: UIKit raises an exception.
			guard viewController.presentingViewController == nil else {
				return
			}
			presenter.present(viewController, animated: animated)
		}
	}

	/// Settings, with its Done button, as a sheet. What Settings hands off to is presented from the same presenter.
	private func presentSettings(initialScreen: SettingsView.InitialScreen?) {
		withFrontmostController { [weak self] presenter in
			let settingsView = SettingsView(presentingParentController: presenter, coordinator: self, initialScreen: initialScreen)
			// A tall sheet on iPad, for Settings and the long lists it opens (Feed Lean Labels).
			let hostingController = TallSheet.hostingController(rootView: settingsView, presenter: presenter, phoneContentSize: nil)
			presenter.present(hostingController, animated: true)
		}
	}
}

// MARK: Private

private extension SceneCoordinator {

	/// Calls `handler` with the frontmost presented controller (such as Settings), so
	/// alerts can be presented over it. Waits for any presentation transition to finish.
	func withFrontmostController(_ handler: @escaping @MainActor (UIViewController) -> Void) {
		let controller = frontmostPresenter
		// Wireloom: nothing is presented over the first-run introduction. What was asked for meanwhile (a link's
		// sheet, Settings) waits until it has gone, and then looks for the frontmost controller again.
		if StoryIntroductionPresenter.shared.isIntroduction(orOver: controller) {
			StoryIntroductionPresenter.shared.performAfterIntroduction { [weak self] in
				self?.withFrontmostController(handler)
			}
			return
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
	// revealed screen rather than firing mid-animation. Falls back to the next runloop.
	func focusWhenTransitionCompletes(_ focus: @escaping @MainActor () -> Void) {
		if let transitionCoordinator = navigationTransitionCoordinator {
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
		guard let snapshot = mainFeedCollectionViewController?.currentSidebarSnapshot else {
			return
		}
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
		// Wireloom: only the Feeds tab has a feeds list to rebuild.
		guard let mainFeedCollectionViewController else {
			completion?()
			return
		}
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
		mainFeedCollectionViewController.applySnapshot(snapshot, animatingDifferences: !initialLoad) {
			// The data source reflects the new snapshot only after the apply completes.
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
		guard let mainFeedCollectionViewController else {
			return
		}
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
		guard let snapshot = mainFeedCollectionViewController?.currentSidebarSnapshot else {
			return false
		}
		for sidebarItemNode in snapshot.itemIdentifiers {
			if let nodeSidebarItem = sidebarItemNode.node.representedObject as? SidebarItem, nodeSidebarItem.sidebarItemID == sidebarItem.sidebarItemID {
				return true
			}
		}
		return false
	}

	func clearTimelineIfNoLongerAvailable() {
		// Wireloom: only the Feeds tab’s timeline comes from its feeds list.
		if role.isFeeds, let feed = timelineFeed, !sidebarContains(feed) {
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

	/// Wireloom: walks the feeds list up from the timeline’s feed, going round from the bottom, to the first row
	/// with unread articles that isn’t an expanded folder, and selects it. Feeds tab only.
	func selectPrevUnreadFeed() {
		let nodes = feedsListNodes
		guard !nodes.isEmpty else {
			return
		}
		let startIndex = (feedsListIndexOfTimelineFeed(in: nodes) ?? 0) - 1
		for offset in 0..<nodes.count {
			let index = ((startIndex - offset) % nodes.count + nodes.count) % nodes.count
			if let sidebarItem = unreadSidebarItem(nodes[index]) {
				selectFeed(sidebarItem, animations: [.scroll, .navigation])
				return
			}
		}
	}

	/// Wireloom: the row’s feed, folder or smart feed when it has unread articles and isn’t an expanded folder,
	/// whose feeds are the rows below it.
	func unreadSidebarItem(_ node: Node) -> SidebarItem? {
		guard !isExpanded(node), let sidebarItem = node.representedObject as? SidebarItem, let unreadCountProvider = node.representedObject as? UnreadCountProvider, unreadCountProvider.unreadCount > 0 else {
			return nil
		}
		return sidebarItem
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
		guard let sidebarItem = nextUnreadFeedsListItem() else {
			completion()
			return
		}
		selectFeed(sidebarItem, animations: [.scroll, .navigation], deselectArticle: false) {
			completion()
		}
	}

	/// Wireloom: walks the feeds list down from the row after the timeline’s feed, going round to the top, to the
	/// first row with unread articles that isn’t an expanded folder. Feeds tab only.
	func nextUnreadFeedsListItem() -> SidebarItem? {
		let nodes = feedsListNodes
		guard !nodes.isEmpty else {
			return nil
		}
		let startIndex = (feedsListIndexOfTimelineFeed(in: nodes) ?? -1) + 1
		for offset in 0..<nodes.count {
			if let sidebarItem = unreadSidebarItem(nodes[(startIndex + offset) % nodes.count]) {
				return sidebarItem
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
		if let newArticle = sortedArticles.first(where: isCurrentArticle), newArticle !== currentArticle {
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
				self.selectFeed(smartFeed) {
					self.mainFeedCollectionViewController?.focus()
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

				if let folder = self.findFolderNode(folderName: folderName, beginningAt: accountNode)?.representedObject as? Folder {
					self.selectFeed(folder) {
						self.mainFeedCollectionViewController?.focus()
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
				self.mainFeedCollectionViewController?.focus()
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

		// Wireloom: an open article cover stays up while the link finds its article, which then replaces it.
		holdArticleCoverForLink()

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
		guard let sidebarItem = nodeFor(sidebarItemID: sidebarItemID)?.representedObject as? SidebarItem else {
			return false
		}

		selectFeed(sidebarItem) {
			self.selectArticleInCurrentFeed(articleID, accountID: accountID)
		}

		return true
	}
}
