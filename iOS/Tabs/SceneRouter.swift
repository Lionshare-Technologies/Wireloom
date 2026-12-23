//
//  SceneRouter.swift
//  Wireloom
//
//  The tabs (Technotes/iOSNavigation.md). The router owns the tab bar
//  controller and a SceneCoordinator for each article tab, each with its
//  tab’s navigation controller, creates tabs the first time they are needed,
//  and sends URLs, shortcuts, notifications and Handoff to the right tab.
//
//  A tab’s navigation stack can be set up while the tab is off screen, so a
//  routed action selects the tab and then acts on its coordinator directly.
//  Switching tabs closes another tab’s cover first.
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
	/// It is the only coordinator that loads and saves the feeds list’s state (expanded folders, filters).
	let feedsCoordinator: SceneCoordinator

	private var tabs = [Tab: UITab]()

	/// iPad: the feeds sections under the tabs in the tab sidebar (`FeedsSidebarGroup`). Nil on iPhone.
	private var feedsSidebarGroup: FeedsSidebarGroup?

	/// Stories, Coverage Gaps and Search: created the first time their tab is needed.
	private var articleTabCoordinators = [Tab: SceneCoordinator]()

	/// One for every coordinator. Only the Feeds coordinator loads and saves it.
	private let hidingReadArticlesState: HidingReadArticlesState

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
		NotificationCenter.default.addObserver(self, selector: #selector(storyListVisitsDidChange(_:)), name: .StoryListVisitsDidChange, object: nil)
		updateBadges()
	}

	/// Loads the feeds list’s saved state (expanded folders, filters) and puts the tab bar controller in the
	/// window. A launch opens on the first shown tab with every tab on its first screen: nothing reopens where
	/// the reader was (PrePublishDesign.md 7).
	func start(in window: UIWindow) {
		feedsCoordinator.loadSavedFeedsListState()
		window.rootViewController = tabBarController
		// Wireloom: a notification of several stories opens the Notifications list (SceneCoordinator+Notifications).
		installNotificationsListOpener()
	}

	// MARK: - Scene Lifecycle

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
		coordinator.scrollRootListToTopIfShown()
	}

	func userDidSelect(_ uiTab: UITab) {
		// A row of the sidebar's feeds sections should never become the selected tab (`shouldSelect`
		// refuses it). If UIKit selects one anyway, it is opened in the Feeds tab all the same.
		if let feedsSidebarGroup, feedsSidebarGroup.contains(uiTab) {
			openSidebarRow(uiTab, in: feedsSidebarGroup)
			return
		}
		guard let tab = tab(for: uiTab) else {
			return
		}
		guard tab == .search else {
			return
		}
		// The search field is ready to type in, unless the tab still shows the last search.
		act(on: makeCoordinatorIfNeeded(for: tab)) { coordinator in
			coordinator.activateSearch(for: nil)
		}
	}

	/// False for the feeds sections in the iPad tab sidebar and their rows, which own no view controllers:
	/// the row’s smart feed, folder or account opens in the Feeds tab instead.
	func shouldSelect(_ uiTab: UITab) -> Bool {
		if uiTab === tabBarController.selectedTab {
			userDidReselect(uiTab)
			return true
		}
		guard let feedsSidebarGroup, feedsSidebarGroup.contains(uiTab) else {
			return true
		}
		openSidebarRow(uiTab, in: feedsSidebarGroup)
		return false
	}

	/// Opens a row of the sidebar's feeds sections in the Feeds tab, after the sidebar's own selection
	/// handling has finished. The Feeds section's header opens nothing.
	private func openSidebarRow(_ uiTab: UITab, in feedsSidebarGroup: FeedsSidebarGroup) {
		guard let target = feedsSidebarGroup.target(for: uiTab) else {
			return
		}
		DispatchQueue.main.async { [weak self] in
			self?.show(.feeds) { coordinator in
				coordinator.openFromTabSidebar(target)
			}
		}
	}

	/// The Search tab, searching every article for `searchText` when given.
	func showSearch(for searchText: String?) {
		show(.search) { coordinator in
			coordinator.activateSearch(for: searchText)
		}
	}

	/// Selects the tab, then runs `action` on its coordinator. An article cover open in another tab is closed
	/// first, and the tab is selected once that dismissal has ended; the tab’s own cover stays, and `action` runs
	/// under it. A hidden Stories or Coverage Gaps tab gives way to Feeds; callers that care check `isVisible` first.
	func show(_ requestedTab: Tab, then action: @escaping @MainActor (SceneCoordinator) -> Void) {
		let tab = isVisible(requestedTab) ? requestedTab : .feeds
		closeArticleCovers(except: tab) { [weak self] in
			guard let self else {
				return
			}
			self.select(tab)
			self.act(on: self.makeCoordinatorIfNeeded(for: tab), action)
		}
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
		// Wireloom: a story notification opens its story, or the Notifications list (SceneRouter+StoryNotifications).
		if let target = StoryNotificationCenter.shared.target(for: response) {
			open(target)
			return
		}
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
			return self.articleTab(.stories)
		}
		let coverageGapsTab = UITab(title: smartFeeds.coverageGapsFeed.nameForDisplay, image: UIImage(systemName: "circle.lefthalf.filled"), identifier: Tab.coverageGaps.rawValue) { [weak self] _ in
			guard let self else {
				return UIViewController()
			}
			return self.articleTab(.coverageGaps)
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
			return self.articleTab(.search)
		})
		tabs = [.stories: storiesTab, .coverageGaps: coverageGapsTab, .feeds: feedsTab, .search: searchTab]
		if UIDevice.current.userInterfaceIdiom == .pad {
			let feedsSidebarGroup = FeedsSidebarGroup()
			// An account was added, removed, turned on or off, or renamed into another place in the order.
			feedsSidebarGroup.groupsDidChange = { [weak self] in
				self?.updateVisibleTabs()
			}
			self.feedsSidebarGroup = feedsSidebarGroup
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

	/// The shown tabs, in tab order, then on iPad the feeds sections (sidebar only).
	func visibleTabs() -> [UITab] {
		let order: [Tab] = [.stories, .coverageGaps, .feeds, .search]
		var shownTabs = order.filter { isVisible($0) }.compactMap { tabs[$0] }
		if let feedsSidebarGroup {
			shownTabs.append(contentsOf: feedsSidebarGroup.groups)
		}
		return shownTabs
	}

	/// A Stories or Coverage Gaps tab that is hidden keeps its coordinator and navigation controller, so nothing
	/// is torn down while it might be mid-navigation; it is simply off screen until shown again.
	@objc func sidebarSmartFeedsVisibilityDidChange(_ note: Notification) {
		updateVisibleTabs()
	}

	/// Sets the tab bar controller's tabs when the shown tabs or the sidebar's feeds sections have changed.
	/// The tabs themselves are the same objects as before, and the selected tab stays selected.
	func updateVisibleTabs() {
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

	/// A Stories, Coverage Gaps or Search tab’s navigation controller, for its `UITab`.
	func articleTab(_ tab: Tab) -> TabNavigationController {
		makeCoordinatorIfNeeded(for: tab).navigationController
	}

	/// A tab’s coordinator. Stories, Coverage Gaps and Search make theirs, with its navigation controller, the first
	/// time it is needed: when the reader first selects the tab, or when a link is routed to it first. Everything a
	/// coordinator needs before it is acted on is done in its `init` (Stories and Coverage Gaps select their smart
	/// feed there); the Feeds coordinator also loads the feeds list’s saved state at launch (`start(in:)`).
	func makeCoordinatorIfNeeded(for tab: Tab) -> SceneCoordinator {
		if let existingCoordinator = coordinator(for: tab) {
			return existingCoordinator
		}
		let smartFeeds = SmartFeedsController.shared
		let role: CoordinatorRole
		switch tab {
		case .feeds:
			return feedsCoordinator
		case .stories:
			role = .pinned(smartFeeds.storiesFeed)
		case .coverageGaps:
			role = .pinned(smartFeeds.coverageGapsFeed)
		case .search:
			role = .search
		}
		let coordinator = SceneCoordinator(role: role, hidingReadArticlesState: hidingReadArticlesState)
		coordinator.router = self
		articleTabCoordinators[tab] = coordinator
		return coordinator
	}

	/// Runs `action` on a tab just selected: at once when its stack is in the window (or under its article cover),
	/// else on the next turn of the run loop, by which the tab bar controller has put the selected tab in the window.
	/// A stack can be changed off screen too; only presenting the article cover needs the tab in the window.
	func act(on coordinator: SceneCoordinator, _ action: @escaping @MainActor (SceneCoordinator) -> Void) {
		if coordinator.isTabOnScreen {
			action(coordinator)
			return
		}
		DispatchQueue.main.async {
			action(coordinator)
		}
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

	@objc func storyListVisitsDidChange(_ note: Notification) {
		updateBadges()
	}

	/// Wireloom 1.2: Stories and Coverage Gaps show no unread count. Their tabs, which are also their rows in
	/// the iPad sidebar, show a dot and no number while their lists have new stories
	/// (`StoryListVisits.hasNewStories(in:)`, posted as `StoryListVisitsDidChange`). The dot is a badge with
	/// no text: UIKit draws an empty badge as a plain red dot. A badge holding "•" showed that character
	/// inside the red circle.
	func updateBadges() {
		let visits = StoryListVisits.shared
		let dot = ""
		setBadgeValue(visits.hasNewStories(in: .stories) ? dot : nil, of: tabs[.stories])
		setBadgeValue(visits.hasNewStories(in: .coverageGaps) ? dot : nil, of: tabs[.coverageGaps])
	}

	func setBadgeValue(_ badgeValue: String?, of tab: UITab?) {
		guard let tab, tab.badgeValue != badgeValue else {
			return
		}
		tab.badgeValue = badgeValue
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
			coordinator.popToTimeline()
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
