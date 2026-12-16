//
//  SceneRouter.swift
//  Wireloom
//
//  The tabs (Technotes/iOSNavigation.md). The router owns the tab bar
//  controller and a SceneCoordinator for each article tab, each with its
//  tab’s navigation controller, creates tabs the first time they are needed,
//  and sends URLs, shortcuts, notifications and Handoff to the right tab.
//
//  It acts on a tab once that tab’s navigation controller is in the window, or
//  under that tab’s article cover. Switching tabs closes another tab’s cover first.
//

import UIKit
import UserNotifications
import Account

@MainActor final class SceneRouter: NSObject {

	/// In tab order.
	enum Tab: String {
		case stories
		case coverageGaps
		case feeds
		case search
	}

	let tabBarController = MainTabBarController()
	private var isHandlingReselection = false

	/// The Feeds tab’s coordinator, created at launch.
	/// It is the only coordinator that restores and saves state.
	let feedsCoordinator: SceneCoordinator

	private var tabs = [Tab: UITab]()

	/// iPad: the Feeds group under the tabs in the tab sidebar (`FeedsSidebarGroup`). Nil on iPhone.
	private var feedsSidebarGroup: FeedsSidebarGroup?

	/// Stories, Coverage Gaps and Search: created the first time their tab is needed.
	private var articleTabCoordinators = [Tab: SceneCoordinator]()

	/// One for every coordinator. Only the Feeds coordinator restores and saves it.
	private let hidingReadArticlesState: HidingReadArticlesState

	/// The saved selection, restored the first time the Feeds tab is on screen (iPad only).
	private var pendingFeedsRestorationInfo: StateRestorationInfo?

	private struct PendingAction {
		let tab: Tab
		let action: (SceneCoordinator) -> Void
		var attemptsLeft: Int
	}
	private var pendingActions = [PendingAction]()
	private var isPendingActionRunScheduled = false
	private static let pendingActionAttempts = 50
	private static let pendingActionRetryInterval: TimeInterval = 0.1

	override init() {
		let sharedHidingReadArticlesState = HidingReadArticlesState()
		self.hidingReadArticlesState = sharedHidingReadArticlesState
		self.feedsCoordinator = SceneCoordinator(role: .feeds, hidingReadArticlesState: sharedHidingReadArticlesState)
		super.init()

		feedsCoordinator.router = self

		tabBarController.router = self
		makeTabs()
		tabBarController.tabs = visibleTabs()
		// The app opens on Stories, or the first shown of Coverage Gaps and Feeds.
		tabBarController.selectedTab = tabBarController.tabs.first

		NotificationCenter.default.addObserver(self, selector: #selector(sidebarSmartFeedsVisibilityDidChange(_:)), name: .sidebarSmartFeedsVisibilityDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDidChange(_:)), name: .UnreadCountDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDisplaySettingDidChange(_:)), name: .unreadCountDisplaySettingDidChange, object: nil)
		updateBadges()
	}

	/// Restores the Feeds tab’s window state and puts the tab bar controller in the window.
	/// On iPhone the Feeds tab opens on the feeds list. On iPad it restores its selection the
	/// first time it is on screen, unless an external action is about to navigate.
	func start(in window: UIWindow, restoresFeedsSelection: Bool) {
		feedsCoordinator.restoreWindowState(restoreSelection: false)
		if restoresFeedsSelection && UIDevice.current.userInterfaceIdiom == .pad {
			pendingFeedsRestorationInfo = StateRestorationInfo()
		}
		window.rootViewController = tabBarController
	}

	// MARK: - Scene Lifecycle

	var stateRestorationActivity: NSUserActivity {
		presentingCoordinator.stateRestorationActivity
	}

	func didEnterBackground() {
		for coordinator in allCoordinators {
			coordinator.didEnterBackground()
		}
	}

	func resetFocus() {
		visibleCoordinator?.resetFocus()
	}

	func suspend() {
		for coordinator in allCoordinators {
			coordinator.suspend()
		}
	}

	func cleanUp(conditional: Bool) {
		for coordinator in allCoordinators {
			coordinator.cleanUp(conditional: conditional)
		}
	}

	/// Every tab’s coordinator made so far.
	var allCoordinators: [SceneCoordinator] {
		[feedsCoordinator] + articleTabCoordinators.values
	}

	/// The coordinator for sheets and alerts that aren’t about a tab: the one on screen, else Feeds’.
	var presentingCoordinator: SceneCoordinator {
		visibleCoordinator ?? feedsCoordinator
	}

	// MARK: - Tabs

	/// The reader chose the tab that is already showing. Below its first screen UIKit pops the tab’s navigation
	/// controller to it; on the first screen the list scrolls to the top. UIKit can report this twice for one tap
	/// (before and after the pop), so the second is ignored: one tap never both pops and scrolls.
	func userDidReselect(_ uiTab: UITab) {
		guard !isHandlingReselection, let tab = tab(for: uiTab), let coordinator = onScreenCoordinator(for: tab) else {
			return
		}
		isHandlingReselection = true
		DispatchQueue.main.async { [weak self] in
			self?.isHandlingReselection = false
		}
		NavigationLog.log("tab reselected: \(tab.rawValue), depth \(coordinator.navigationController.viewControllers.count)")
		coordinator.scrollRootListToTopIfShown()
	}

	func userDidSelect(_ uiTab: UITab) {
		guard let tab = tab(for: uiTab) else {
			return
		}
		NavigationLog.log("tab selected: \(tab.rawValue)")
		switch tab {
		case .search:
			// The search field is ready to type in, unless the tab still shows the last search.
			whenOnScreen(tab) { coordinator in
				coordinator.activateSearch(for: nil)
			}
		case .stories, .coverageGaps, .feeds:
			whenOnScreen(tab) { _ in }
		}
	}

	/// False for the Feeds group in the iPad tab sidebar and its rows, which own no view controllers:
	/// the row’s smart feed, folder or account opens in the Feeds tab instead.
	func shouldSelect(_ uiTab: UITab) -> Bool {
		if uiTab === tabBarController.selectedTab {
			userDidReselect(uiTab)
			return true
		}
		guard let feedsSidebarGroup, feedsSidebarGroup.contains(uiTab) else {
			return true
		}
		let target = feedsSidebarGroup.target(for: uiTab)
		// After the sidebar’s own selection handling has finished.
		DispatchQueue.main.async { [weak self] in
			self?.show(.feeds) { coordinator in
				if let target {
					coordinator.openFromTabSidebar(target)
				}
			}
		}
		return false
	}

	/// A tab’s navigation controller is on screen (`TabNavigationController.viewDidAppear`). A tab’s first
	/// appearance doesn’t depend on a pending action running in time, however long launch takes.
	func tabDidAppear(_ coordinator: SceneCoordinator) {
		prepareForFirstAppearance(coordinator)
	}

	/// The Search tab, searching every article for `searchText` when given.
	func showSearch(for searchText: String?) {
		show(.search) { coordinator in
			coordinator.activateSearch(for: searchText)
		}
	}

	/// Selects the tab, then runs `action` once the tab’s navigation controller is on screen. An article cover open
	/// in another tab is closed first; the tab’s own cover stays, and `action` runs under it (its stack counts as
	/// on screen). A hidden Stories or Coverage Gaps tab gives way to Feeds; callers that care check `isVisible` first.
	func show(_ requestedTab: Tab, then action: @escaping (SceneCoordinator) -> Void) {
		let tab = isVisible(requestedTab) ? requestedTab : .feeds
		if tab == .feeds {
			// An external action navigates, so the saved selection isn’t restored as well.
			pendingFeedsRestorationInfo = nil
		}
		closeArticleCovers(except: tab) { [weak self] in
			self?.select(tab)
		}
		whenOnScreen(tab, action)
	}

	/// ⌘1, ⌘2 and ⌘6 (MainTabBarController). An article cover open in another tab is closed first.
	func userDidSelectFromKeyboard(_ uiTab: UITab) {
		guard let tab = tab(for: uiTab), uiTab !== tabBarController.selectedTab else {
			return
		}
		closeArticleCovers(except: tab) { [weak self] in
			guard let self else {
				return
			}
			self.select(tab)
			self.userDidSelect(uiTab)
		}
	}

	// MARK: - External Actions

	func handle(_ response: UNNotificationResponse) {
		show(.feeds) { coordinator in
			coordinator.handle(response)
		}
	}

	/// Handoff and Spotlight: the Stories or Coverage Gaps tab when the activity names that smart feed, else Feeds.
	func handle(_ activity: NSUserActivity) {
		if let tab = pinnedTab(for: activity) {
			let articleUserInfo = activity.activityType == ActivityType.readArticle.rawValue ? activity.userInfo : nil
			show(tab) { coordinator in
				coordinator.showPinnedList(articleUserInfo: articleUserInfo)
			}
			return
		}
		show(.feeds) { coordinator in
			coordinator.handle(activity)
		}
	}

	func handle(_ shortcutItem: UIApplicationShortcutItem) {
		switch shortcutItem.type {
		case "com.ranchero.NetNewsWire.FirstUnread":
			show(.feeds) { coordinator in
				coordinator.selectFirstUnreadInAllUnread()
			}
		case "com.ranchero.NetNewsWire.ShowSearch":
			showSearch(for: nil)
		case "com.ranchero.NetNewsWire.ShowAdd":
			show(.feeds) { coordinator in
				coordinator.showAddFeed()
			}
		default:
			break
		}
	}

	/// Links opened in the app, each sent to its tab.
	func open(_ urlContexts: Set<UIOpenURLContext>) {
		guard let url = urlContexts.first?.url else {
			return
		}

		// Theme URLs leave Settings open so the install prompt can appear over it.
		let filename = url.standardizedFileURL.path
		if filename.hasSuffix(ArticleTheme.nnwThemeSuffix) {
			DispatchQueue.main.async { [weak self] in
				self?.presentingCoordinator.importTheme(filename: filename)
			}
			return
		}

		// Handle theme URLs: wireloom://theme/add?url={url}
		if let urlComponents = URLComponents(url: url, resolvingAgainstBaseURL: false), urlComponents.scheme?.lowercased() == "wireloom", urlComponents.host == "theme" {
			if let providedThemeURL = urlComponents.queryItems?.first(where: { $0.name == "url" })?.value, let themeURL = URL(string: providedThemeURL) {
				ArticleThemeDownloader.shared.downloadTheme(from: themeURL)
			}
			return
		}

		DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
			self?.presentingCoordinator.dismissIfLaunchingFromExternalAction()
		}

		let urlString = url.absoluteString

		// Handle the feed: and feeds: schemes
		if urlString.starts(with: "feed:") || urlString.starts(with: "feeds:") {
			let normalizedURLString = urlString.normalizedURL
			if normalizedURLString.mayBeURL {
				show(.feeds) { coordinator in
					coordinator.showAddFeed(initialFeed: normalizedURLString, initialFeedName: nil)
				}
			}
			return
		}

		// Wireloom: the Top Stories widget, in the Stories tab. With that tab hidden, the Feeds tab
		// opens the article in its own feed.
		if urlString.contains(WidgetDeepLink.stories.url.absoluteString) {
			show(isVisible(.stories) ? .stories : .feeds) { coordinator in
				coordinator.handleTopStoriesWidgetLink(url)
			}
			return
		}

		if urlString.contains(WidgetDeepLink.unread.url.absoluteString) {
			openWidgetLink(urlString, smartFeed: SmartFeedsController.shared.unreadFeed, opensHiddenFeedsArticleInItsFeed: true) { coordinator, completion in
				coordinator.selectAllUnreadFeed(completion: completion)
			}
			return
		}

		if urlString.contains(WidgetDeepLink.today.url.absoluteString) {
			openWidgetLink(urlString, smartFeed: SmartFeedsController.shared.todayFeed, opensHiddenFeedsArticleInItsFeed: true) { coordinator, completion in
				coordinator.selectTodayFeed(completion: completion)
			}
			return
		}

		if urlString.contains(WidgetDeepLink.starred.url.absoluteString) {
			openWidgetLink(urlString, smartFeed: SmartFeedsController.shared.starredFeed, opensHiddenFeedsArticleInItsFeed: false) { coordinator, completion in
				coordinator.selectStarredFeed(completion: completion)
			}
			return
		}
	}
}

// MARK: - Private

private extension SceneRouter {

	/// Makes every tab once. Hiding a tab only takes it out of `tabBarController.tabs`.
	func makeTabs() {
		let smartFeeds = SmartFeedsController.shared
		// The same symbols as the smart feeds’ icons (StoryFeedIcons).
		let storiesTab = UITab(title: smartFeeds.storiesFeed.nameForDisplay, image: UIImage(systemName: "square.stack.3d.up.fill"), identifier: Tab.stories.rawValue) { [weak self] _ in
			guard let self else {
				return UIViewController()
			}
			return self.articleTab(.stories, role: .pinned(smartFeeds.storiesFeed))
		}
		let coverageGapsTab = UITab(title: smartFeeds.coverageGapsFeed.nameForDisplay, image: UIImage(systemName: "circle.lefthalf.filled"), identifier: Tab.coverageGaps.rawValue) { [weak self] _ in
			guard let self else {
				return UIViewController()
			}
			return self.articleTab(.coverageGaps, role: .pinned(smartFeeds.coverageGapsFeed))
		}
		let feedsTab = UITab(title: NSLocalizedString("Feeds", comment: "Feeds"), image: UIImage(systemName: "list.bullet"), identifier: Tab.feeds.rawValue) { [weak self] _ in
			guard let self else {
				return UIViewController()
			}
			return self.feedsCoordinator.navigationController
		}
		let searchTab = UISearchTab(viewControllerProvider: { [weak self] _ in
			guard let self else {
				return UIViewController()
			}
			return self.articleTab(.search, role: .search)
		})
		tabs = [.stories: storiesTab, .coverageGaps: coverageGapsTab, .feeds: feedsTab, .search: searchTab]
		if UIDevice.current.userInterfaceIdiom == .pad {
			feedsSidebarGroup = FeedsSidebarGroup()
		}
	}

	/// The Show Stories and Show Coverage Gaps settings hide those tabs.
	func isVisible(_ tab: Tab) -> Bool {
		switch tab {
		case .stories:
			return StorySettings.showStoriesFeed
		case .coverageGaps:
			return StorySettings.showCoverageGapsFeed
		case .feeds, .search:
			return true
		}
	}

	/// The shown tabs, in tab order, then on iPad the Feeds group (sidebar only).
	func visibleTabs() -> [UITab] {
		let order: [Tab] = [.stories, .coverageGaps, .feeds, .search]
		var shownTabs = order.filter { isVisible($0) }.compactMap { tabs[$0] }
		if let feedsSidebarGroup {
			shownTabs.append(feedsSidebarGroup.group)
		}
		return shownTabs
	}

	/// A Stories or Coverage Gaps tab that is hidden keeps its coordinator and navigation controller, so nothing
	/// is torn down while it might be mid-navigation; it is simply off screen until shown again.
	@objc func sidebarSmartFeedsVisibilityDidChange(_ note: Notification) {
		let shownTabs = visibleTabs()
		guard shownTabs.map({ $0.identifier }) != tabBarController.tabs.map({ $0.identifier }) else {
			return
		}
		let previouslySelectedTab = tabBarController.selectedTab
		tabBarController.tabs = shownTabs
		if let previouslySelectedTab, shownTabs.contains(where: { $0 === previouslySelectedTab }) {
			if tabBarController.selectedTab !== previouslySelectedTab {
				tabBarController.selectedTab = previouslySelectedTab
			}
			return
		}
		// The selected tab was hidden: Stories if shown, else Coverage Gaps, else Feeds.
		guard let firstTab = shownTabs.first else {
			return
		}
		tabBarController.selectedTab = firstTab
		userDidSelect(firstTab)
	}

	/// A Stories, Coverage Gaps or Search tab’s navigation controller, made the first time it’s asked for.
	/// Its coordinator starts once the navigation controller is on screen (`prepareForFirstAppearance`).
	func articleTab(_ tab: Tab, role: CoordinatorRole) -> TabNavigationController {
		if let existingCoordinator = articleTabCoordinators[tab] {
			return existingCoordinator.navigationController
		}
		let coordinator = SceneCoordinator(role: role, hidingReadArticlesState: hidingReadArticlesState)
		coordinator.router = self
		articleTabCoordinators[tab] = coordinator
		whenOnScreen(tab) { _ in }
		return coordinator.navigationController
	}

	/// The tab for an activity that names the Stories or Coverage Gaps smart feed.
	func pinnedTab(for activity: NSUserActivity) -> Tab? {
		guard let sidebarItemIDUserInfo = activity.userInfo?[UserInfoKey.sidebarItemID] as? [String: String],
			  let sidebarItemID = SidebarItemIdentifier(userInfo: sidebarItemIDUserInfo) else {
			return nil
		}
		let smartFeeds = SmartFeedsController.shared
		// A hidden tab’s activity goes to Feeds.
		if sidebarItemID == smartFeeds.storiesFeed.sidebarItemID {
			return isVisible(.stories) ? .stories : nil
		}
		if sidebarItemID == smartFeeds.coverageGapsFeed.sidebarItemID {
			return isVisible(.coverageGaps) ? .coverageGaps : nil
		}
		return nil
	}

	// MARK: Badges

	@objc func unreadCountDidChange(_ note: Notification) {
		guard SmartFeedsController.shared.isStoryFeed(note.object) else {
			return
		}
		updateBadges()
	}

	@objc func unreadCountDisplaySettingDidChange(_ note: Notification) {
		updateBadges()
	}

	/// Stories and Coverage Gaps show their unread counts as the sidebar does: a number, a dot, or nothing.
	func updateBadges() {
		let unreadCountDisplay = AppDefaults.unreadCountDisplay
		let smartFeeds = SmartFeedsController.shared
		tabs[.stories]?.badgeValue = unreadCountDisplay.text(for: smartFeeds.storiesFeed.unreadCount)
		tabs[.coverageGaps]?.badgeValue = unreadCountDisplay.text(for: smartFeeds.coverageGapsFeed.unreadCount)
	}

	func tab(for uiTab: UITab) -> Tab? {
		if uiTab === tabs[.search] {
			return .search // The system names the search tab.
		}
		return Tab(rawValue: uiTab.identifier)
	}

	var selectedTab: Tab? {
		guard let uiTab = tabBarController.selectedTab else {
			return nil
		}
		return tab(for: uiTab)
	}

	func select(_ tab: Tab) {
		guard let uiTab = tabs[tab], tabBarController.tabs.contains(where: { $0 === uiTab }) else {
			return
		}
		if tabBarController.selectedTab !== uiTab {
			tabBarController.selectedTab = uiTab
		}
	}

	func coordinator(for tab: Tab) -> SceneCoordinator? {
		switch tab {
		case .feeds:
			return feedsCoordinator
		case .stories, .coverageGaps, .search:
			return articleTabCoordinators[tab]
		}
	}

	/// The coordinator of the selected tab, when its navigation controller is on screen.
	var visibleCoordinator: SceneCoordinator? {
		guard let selectedTab else {
			return nil
		}
		return onScreenCoordinator(for: selectedTab)
	}

	/// A tab’s stack leaves the window while its article cover is up; it counts as on screen then too.
	func onScreenCoordinator(for tab: Tab) -> SceneCoordinator? {
		guard let coordinator = coordinator(for: tab), coordinator.isTabOnScreen else {
			return nil
		}
		return coordinator
	}

	/// Switching tabs closes the article first (PrePublishDesign.md 7.1): any other tab’s article cover is
	/// dismissed, and `completion` runs once the dismissal has ended.
	func closeArticleCovers(except tab: Tab, then completion: @escaping @MainActor () -> Void) {
		let keptCoordinator = coordinator(for: tab)
		let coveredCoordinators = allCoordinators.filter { $0 !== keptCoordinator && $0.isArticleCoverUp }
		guard !coveredCoordinators.isEmpty else {
			completion()
			return
		}
		for coordinator in coveredCoordinators {
			coordinator.popToTimeline("switching to \(tab.rawValue)")
		}
		let transitionCoordinator = coveredCoordinators.lazy.compactMap { $0.articleNavigationController.transitionCoordinator }.first
		guard let transitionCoordinator else {
			// Dismissed without animation, or the dismissal waits for a transition: select on the next turn.
			Task { @MainActor in
				completion()
			}
			return
		}
		transitionCoordinator.animate(alongsideTransition: nil) { _ in
			Task { @MainActor in
				completion()
			}
		}
	}

	/// The first time the Feeds tab is on screen, its saved selection (iPad). Also called by every later action,
	/// so it does its work once. Stories and Coverage Gaps list their smart feed from their coordinator’s start.
	func prepareForFirstAppearance(_ coordinator: SceneCoordinator) {
		if coordinator === feedsCoordinator, let stateInfo = pendingFeedsRestorationInfo {
			pendingFeedsRestorationInfo = nil
			NavigationLog.log("restoring the Feeds tab’s selection, feeds list loaded \(coordinator.navigationController.viewControllers.first?.isViewLoaded ?? false)")
			coordinator.restoreSelection(stateInfo)
		}
	}

	// MARK: Pending Actions

	/// Runs `action` once the tab’s navigation controller is in the window. Selecting a tab adds its view
	/// controller to the window only after this turn of the run loop.
	func whenOnScreen(_ tab: Tab, _ action: @escaping (SceneCoordinator) -> Void) {
		pendingActions.append(PendingAction(tab: tab, action: action, attemptsLeft: Self.pendingActionAttempts))
		schedulePendingActions(after: 0)
	}

	func schedulePendingActions(after delay: TimeInterval) {
		guard !isPendingActionRunScheduled else {
			return
		}
		isPendingActionRunScheduled = true
		DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
			self?.runPendingActions()
		}
	}

	func runPendingActions() {
		isPendingActionRunScheduled = false
		let actions = pendingActions
		pendingActions.removeAll()
		var stillWaiting = [PendingAction]()
		for var pendingAction in actions {
			if let coordinator = onScreenCoordinator(for: pendingAction.tab) {
				prepareForFirstAppearance(coordinator)
				pendingAction.action(coordinator)
			} else if pendingAction.attemptsLeft > 0 {
				pendingAction.attemptsLeft -= 1
				stillWaiting.append(pendingAction)
			}
		}
		// Actions added while these ran come after the ones still waiting.
		pendingActions = stillWaiting + pendingActions
		if !pendingActions.isEmpty {
			schedulePendingActions(after: Self.pendingActionRetryInterval)
		}
	}

	// MARK: Widgets

	/// The Unread, Today and Starred widgets: their smart feed in the Feeds tab, and the article when
	/// the link names one. Today’s and All Unread’s article opens in its
	/// own feed when that smart feed is hidden.
	func openWidgetLink(_ urlString: String, smartFeed: SidebarItem, opensHiddenFeedsArticleInItsFeed: Bool, selectSmartFeed: @escaping (SceneCoordinator, (() -> Void)?) -> Void) {
		let articleID = URLComponents(string: urlString)?.queryItems?.first(where: { $0.name == "id" })?.value
		if articleID != nil, AccountManager.shared.isSuspended {
			AccountManager.shared.resumeAll()
		}
		show(.feeds) { coordinator in
			guard let articleID else {
				selectSmartFeed(coordinator, nil)
				return
			}
			// An open article cover stays up while the smart feed finds the article, which then replaces it.
			coordinator.holdArticleCoverForLink()
			if opensHiddenFeedsArticleInItsFeed && !SmartFeedsController.shared.isShown(smartFeed) {
				coordinator.showWidgetArticleInItsFeed(articleID: articleID, accountID: nil)
				return
			}
			selectSmartFeed(coordinator, {
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
					coordinator.selectArticleInCurrentFeed(articleID, accountID: nil)
				}
			})
		}
	}
}
