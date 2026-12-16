//
//  SceneRouter.swift
//  Wireloom
//
//  The tab layout (Technotes/iOSTabBarWiring.md). The router owns the tab bar
//  controller and a SceneCoordinator for each article tab, creates tabs the
//  first time they are needed, and sends URLs, shortcuts, notifications and
//  Handoff to the right tab.
//
//  It never drives a coordinator whose split view isn’t on screen: it selects
//  the tab, then acts once that tab’s split view is in the window.
//
//  The kill switch: the user default `WireloomClassicLayout` (or the scheme
//  launch argument `-WireloomClassicLayout YES`) runs the classic layout, one
//  split view with Stories and Coverage Gaps in the feeds list, and no router.
//

import UIKit
import UserNotifications
import Account

@MainActor final class SceneRouter: NSObject {

	/// Read once, at launch, so the layout never changes while the app runs.
	static let isClassicLayout = UserDefaults.standard.bool(forKey: "WireloomClassicLayout")

	static var isTabLayout: Bool {
		!isClassicLayout
	}

	/// An experiment, read once at launch (`-WireloomNativeTabBarHiding YES`): in the tab layout the tab bar is
	/// hidden below a tab’s first screen by UIKit’s `hidesBottomBarWhenPushed`, and none of the coordinators’
	/// own hiding, showing or animation runs (Technotes/iOSTabBarWiring.md).
	static let usesNativeTabBarHiding = isTabLayout && UserDefaults.standard.bool(forKey: "WireloomNativeTabBarHiding")

	/// In the tab layout at compact width (iPhone, iPad Slide Over or a narrow split) the timeline’s bottom
	/// toolbar is hidden, so two bars never stack above the tab bar; Mark All as Read and the filter are in
	/// the navigation bar. The Stories, Coverage Gaps and Search lists (two columns) have them there at every
	/// width, as in design frame 4g. The Feeds tab’s timeline keeps its toolbar at regular width. Pass the
	/// split view the timeline is in: it has the scene’s size class, which its columns don’t.
	static func hidesTimelineToolbar(in splitViewController: UISplitViewController?) -> Bool {
		guard isTabLayout, let splitViewController else {
			return false
		}
		return splitViewController.style == .doubleColumn || splitViewController.traitCollection.horizontalSizeClass == .compact
	}

	/// In tab order.
	enum Tab: String {
		case stories
		case coverageGaps
		case feeds
		case search
	}

	let tabBarController = MainTabBarController()
	private var isHandlingReselection = false

	/// True from `moveTabBarAway(by:)` until `resetTabBarAppearance()`.
	private var isTabBarMovedAway = false

	/// The Feeds tab’s coordinator: the storyboard’s split view, as in the classic layout.
	/// It is the only coordinator that restores and saves state.
	let feedsCoordinator: SceneCoordinator

	private let feedsSplitViewController: RootSplitViewController
	private var tabs = [Tab: UITab]()

	/// iPad: the Feeds group under the tabs in the tab sidebar (`FeedsSidebarGroup`). Nil on iPhone.
	private var feedsSidebarGroup: FeedsSidebarGroup?

	/// Stories, Coverage Gaps and Search: created the first time their tab is needed.
	private struct ArticleTab {
		let splitViewController: RootSplitViewController
		let coordinator: SceneCoordinator
	}
	private var articleTabs = [Tab: ArticleTab]()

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

	init(feedsSplitViewController: RootSplitViewController) {
		let sharedHidingReadArticlesState = HidingReadArticlesState()
		self.hidingReadArticlesState = sharedHidingReadArticlesState
		self.feedsSplitViewController = feedsSplitViewController
		self.feedsCoordinator = SceneCoordinator(rootSplitViewController: feedsSplitViewController, role: .feeds, hidingReadArticlesState: sharedHidingReadArticlesState)
		super.init()

		feedsSplitViewController.coordinator = feedsCoordinator
		feedsSplitViewController.delegate = feedsCoordinator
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

	/// The coordinator for sheets and alerts that aren’t about a tab: the one on screen, else Feeds’.
	var presentingCoordinator: SceneCoordinator {
		visibleCoordinator ?? feedsCoordinator
	}

	// MARK: - Tabs

	/// The reader chose the tab that is already showing: back to its first screen, or, already there, to the
	/// top of its list. UIKit can report this twice for one tap (before and after), so the second is ignored.
	func userDidReselect(_ uiTab: UITab) {
		guard !isHandlingReselection, let tab = tab(for: uiTab), let coordinator = onScreenCoordinator(for: tab) else {
			return
		}
		isHandlingReselection = true
		DispatchQueue.main.async { [weak self] in
			self?.isHandlingReselection = false
		}
		coordinator.returnToFirstScreenOrScrollToTop()
	}

	func userDidSelect(_ uiTab: UITab) {
		guard let tab = tab(for: uiTab) else {
			return
		}
		setTabBarHidden(for: tab)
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

	/// A tab’s split view is on screen. A tab’s first appearance doesn’t depend on a pending action
	/// running in time, however long launch takes.
	func splitViewControllerDidAppear(_ coordinator: SceneCoordinator) {
		prepareForFirstAppearance(coordinator)
		coordinator.updateTabBarVisibility()
	}

	/// Fades the tab bar’s view out and moves it down by `offset` (none with Reduce Motion), for a coordinator
	/// moving the bar along with a push or pop (`SceneCoordinator.moveTabBar`). UIKit’s own hidden state is
	/// not changed. Inside an animation this animates; otherwise it applies at once.
	func moveTabBarAway(by offset: CGFloat) {
		isTabBarMovedAway = true
		let tabBar = tabBarController.tabBar
		tabBar.alpha = 0
		// The bar’s contents are moved by shifting its bounds, not with a transform: UIKit sets the bar’s frame
		// again during a push, and a frame set on a transformed view moves it the other way first (seen on a
		// device as the bar jumping up by its own height before sliding down).
		tabBar.bounds.origin.y = -offset
	}

	/// After UIKit has been told the bar is shown again: makes its view visible now. On a device UIKit left the
	/// view hidden until later (the console showed `isHidden` still true after the un-hide), so a bar animated
	/// in with a pop could not be seen until the pop had ended.
	func revealTabBarView() {
		UIView.performWithoutAnimation {
			tabBarController.viewIfLoaded?.layoutIfNeeded()
			tabBarController.tabBar.isHidden = false
		}
	}

	/// After UIKit has been told the bar is hidden: hides its view now, so it is not seen for a moment in its
	/// place when `resetTabBarAppearance` puts it back there.
	func concealTabBarView() {
		UIView.performWithoutAnimation {
			tabBarController.tabBar.isHidden = true
		}
	}

	/// The same, back to where the bar belongs, as part of an animation. `resetTabBarAppearance` still follows
	/// when the animation ends.
	func moveTabBarBack() {
		let tabBar = tabBarController.tabBar
		tabBar.alpha = 1
		tabBar.bounds.origin.y = 0
	}

	/// The tab bar’s view as it is at rest: opaque and in its place. The one place that undoes
	/// `moveTabBarAway(by:)`, called from every way a push or pop that moved the bar can end. Does nothing
	/// when the bar wasn’t moved, so it never touches a bar that UIKit has hidden.
	func resetTabBarAppearance() {
		guard isTabBarMovedAway else {
			return
		}
		isTabBarMovedAway = false
		let tabBar = tabBarController.tabBar
		tabBar.layer.removeAllAnimations() // what is left of the fade and the move
		UIView.performWithoutAnimation {
			tabBar.alpha = 1
			tabBar.bounds.origin.y = 0
		}
		// In case the bar was laid out while it was moved.
		tabBarController.viewIfLoaded?.setNeedsLayout()
	}

	/// The Search tab, searching every article for `searchText` when given.
	func showSearch(for searchText: String?) {
		show(.search) { coordinator in
			coordinator.activateSearch(for: searchText)
		}
	}

	/// Selects the tab, then runs `action` once the tab’s split view is on screen.
	/// A hidden Stories or Coverage Gaps tab gives way to Feeds; callers that care check `isVisible` first.
	func show(_ requestedTab: Tab, then action: @escaping (SceneCoordinator) -> Void) {
		let tab = isVisible(requestedTab) ? requestedTab : .feeds
		if tab == .feeds {
			// An external action navigates, so the saved selection isn’t restored as well.
			pendingFeedsRestorationInfo = nil
		}
		select(tab)
		whenOnScreen(tab, action)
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

	/// The same links as the classic layout’s `SceneDelegate.scene(_:openURLContexts:)`, each sent to its tab.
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
		// opens the article in its own feed, as the classic layout does when Stories is hidden.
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
			return self.feedsSplitViewController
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

	/// A Stories or Coverage Gaps tab that is hidden keeps its coordinator and split view, so nothing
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
		tabBarController.setTabBarHidden(false, animated: false)
		userDidSelect(firstTab)
	}

	/// A Stories, Coverage Gaps or Search tab’s split view, made the first time it’s asked for.
	/// Its coordinator starts once the split view is on screen (`prepareForFirstAppearance`).
	func articleTab(_ tab: Tab, role: CoordinatorRole) -> RootSplitViewController {
		if let existingTab = articleTabs[tab] {
			return existingTab.splitViewController
		}
		let (splitViewController, hiddenFeedsList) = TimelineSplitFactory.makeSplitViewController()
		let coordinator = SceneCoordinator(rootSplitViewController: splitViewController, role: role, hiddenFeedsList: hiddenFeedsList, hidingReadArticlesState: hidingReadArticlesState)
		coordinator.router = self
		splitViewController.coordinator = coordinator
		splitViewController.delegate = coordinator
		articleTabs[tab] = ArticleTab(splitViewController: splitViewController, coordinator: coordinator)
		whenOnScreen(tab) { _ in }
		return splitViewController
	}

	/// The tab for an activity that names the Stories or Coverage Gaps smart feed.
	func pinnedTab(for activity: NSUserActivity) -> Tab? {
		guard let sidebarItemIDUserInfo = activity.userInfo?[UserInfoKey.sidebarItemID] as? [String: String],
			  let sidebarItemID = SidebarItemIdentifier(userInfo: sidebarItemIDUserInfo) else {
			return nil
		}
		let smartFeeds = SmartFeedsController.shared
		// A hidden tab’s activity goes to Feeds, which handles it as the classic layout would.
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
		setTabBarHidden(for: tab)
	}

	/// Design 6.5: shown on a tab’s first screen, hidden below it at compact width, as the tab’s coordinator
	/// prefers. A tab not yet made opens on its first screen.
	func setTabBarHidden(for tab: Tab) {
		guard !Self.usesNativeTabBarHiding else {
			return
		}
		// A push or pop still moving the bar, in this tab or the one just left, ends here.
		for coordinator in allCoordinators {
			coordinator.abandonTabBarTransition()
		}
		resetTabBarAppearance()
		let hidden = splitViewController(for: tab)?.coordinator?.prefersTabBarHidden ?? false
		tabBarController.setTabBarHidden(hidden, animated: false)
	}

	var allCoordinators: [SceneCoordinator] {
		[feedsCoordinator] + articleTabs.values.map { $0.coordinator }
	}

	func splitViewController(for tab: Tab) -> RootSplitViewController? {
		switch tab {
		case .feeds:
			return feedsSplitViewController
		case .stories, .coverageGaps, .search:
			return articleTabs[tab]?.splitViewController
		}
	}

	/// The coordinator of the selected tab, when its split view is on screen.
	var visibleCoordinator: SceneCoordinator? {
		guard let selectedTab else {
			return nil
		}
		return onScreenCoordinator(for: selectedTab)
	}

	func onScreenCoordinator(for tab: Tab) -> SceneCoordinator? {
		guard let splitViewController = splitViewController(for: tab), splitViewController.viewIfLoaded?.window != nil else {
			return nil
		}
		return splitViewController.coordinator
	}

	/// The first time a tab is on screen. Also called by every later action, so it does its work once.
	func prepareForFirstAppearance(_ coordinator: SceneCoordinator) {
		if coordinator === feedsCoordinator, let stateInfo = pendingFeedsRestorationInfo {
			pendingFeedsRestorationInfo = nil
			coordinator.restoreSelection(stateInfo)
		}
		coordinator.startTabRoleIfNeeded()
	}

	// MARK: Pending Actions

	/// Runs `action` once the tab’s split view is in the window. Selecting a tab adds its view
	/// controller, but a split view decides whether it is collapsed only once it is in the window.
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
				coordinator.updateTabBarVisibility()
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
	/// the link names one. As in the classic layout, Today’s and All Unread’s article opens in its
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
