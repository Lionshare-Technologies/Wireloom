# iOS navigation: one stack per tab

Status: stages 1 to 3 built on 16 December 2026 (build 16), not compiled or run when written; stages 4 to 6 not started. What was built is in "As built" at the end. The decision and its reasons are in `PrePublishDesign.md` section 7. Where `iOSTabBarWiring.md` describes split views, the classic layout or tab bar hiding and motion, it no longer describes the app; its sections on the Feeds tab's health, the iPad sidebar's Feeds group, badges and deep links still hold.

Built with Xcode 26.2 against the iOS 26 SDK, deployment target iOS 18.0. Nothing that exists only in the iOS 27 SDK.

## Target

- `MainTabBarController` is the window's root, made in code. `UISceneStoryboardFile` comes out of `iOS/Resources/Info.plist`; `SceneDelegate` makes the window. `Main.storyboard` stays only as a source of view controllers by identifier.
- Each tab holds one `TabNavigationController` (new, `iOS/Tabs/TabNavigationController.swift`). No `UISplitViewController` anywhere on iOS.
  - Feeds: feeds list, then the timeline pushed, then the article.
  - Stories, Coverage Gaps, Search: timeline as root, then the article.
- `SceneRouter` stays as the scene-level object: tabs, badges, the sidebar's Feeds group, deep links, Handoff, notifications, quick actions, one place that presents sheets, and per-tab restoration. No split views, no tab bar motion, no polling for "on screen": a navigation stack can be set up off screen.
- `SceneCoordinator` stays, one per tab, as the timeline-and-article model (fetching, read and unread with undo, paging, coverage-source switching, summaries, activities, hide-read, search). Its split view is replaced by its tab's navigation controller and four stack operations in `iOS/SceneCoordinator+Stack.swift`: `showTimeline(animated:)`, `showArticle(animated:)`, `popToTimeline()`, `popToRoot()`. Each push checks "already in the stack" and waits for a transition in flight.
- `TabNavigationController` takes over the responder-chain actions that `RootSplitViewController` had (`nextUnread:`, `markRead:` and the rest), so the selectors in `KeyboardManager` and the shortcut plists keep working, forwards the undo manager, and does first-appearance work in `viewDidAppear`.
- A timeline is identified by its `SidebarItem`, not by a row in a feeds list. `selectFeed(_:)` is the entry point; `selectSidebarItem(indexPath:)` becomes a thin wrapper in the feeds list; `currentFeedIndexPath` is computed, Feeds tab only. The hidden feeds list of the Stories, Coverage Gaps and Search tabs goes, with `onlySmartFeed`, `isTreeEmpty` and `startTabRoleIfNeeded`.
- One timeline controller and one article controller per tab, reused, as on the iPhone today.

## Housekeeping that used to hang on delegates

The navigation controller delegate's `didShow` and the split view delegate did cleanup. On a device those calls did not arrive inside split views. The cleanup moves to view-controller appearance callbacks, which fire per controller and not on a cancelled back swipe:

- Timeline closed (`viewDidDisappear` with `isMovingFromParent`): clear activities and the feed selection. `coordinator.timelineWasClosed()`.
- Article closed (same): clear the current article, the row selection and the reading activity; restore bars. `coordinator.articleWasClosed()`.

With a navigation controller directly in a tab the delegate calls should arrive again. They are logged once to confirm, and not relied on.

## iPad

- The tab sidebar's Feeds group rows own no view controller. Choosing one selects the Feeds tab and sets its stack to the feeds list with that item's timeline pushed, so Back leads to the list. An account row pops to the list and reveals the account. The sidebar's highlight stays on Feeds.
- Lists sit in a centred column on wide screens: section insets of `max(standard, (width − 700) / 2)` from one shared helper, computed in each list's compositional layout section provider (not `readableContent`, which changes with text size).
- Nothing structural changes with size class.
- Arrow keys: right opens the selected row (push), left goes back (pop).

## The article's actions

- First implementation, iOS 18 and 26: the article's existing toolbar items in its navigation stack's toolbar, above the tab bar. On iOS 26 the article gives the tab bar its web view's scroll view (`setContentScrollView(_:for: .bottom)`) so the tab bar minimises as the article scrolls; to be confirmed on a device, including what the toolbar does when the tab bar minimises.
- Second, an experiment on iOS 26 iPhone only: the tab bar's bottom accessory (`UITabBarController.bottomAccessory`, `UITabAccessory(contentView:)`, iOS 26.0), which moves inline with the minimised tab bar. It belongs to the tab bar controller, not a tab, so it must be set and cleared as the article comes and goes, and the inline width holds about three or four buttons. Apple's guidelines describe the accessory for persistent content, not per-screen actions.

## Stages (each compiles, launches and is usable)

1. Delete the classic layout, its switch, and the manual tab bar hiding and motion. Split views still in place.
2. Swap the hierarchy: `TabNavigationController`, the stack operations, window made in code, `RootSplitViewController` deleted. The hidden feeds lists stay for this stage only.
3. Remove the row-index dependence: selection by item; hidden feeds lists and tree options gone.
4. iPad: the sidebar driving the Feeds stack, keyboard, and the centred column.
5. The article's action bar and tab bar minimising.
6. Restoration per tab, deep links without polling, this file brought up to date, diagnostics removed.

## Crash classes already seen on a device, and the rule for each

- A controller used before its view was loaded: never touch outlets or a collection view from a coordinator without `isViewLoaded`; set the coordinator before any view loads.
- Presenting over a sheet: one `present` helper that finds the topmost presenter that is not being dismissed, after any transition in flight.
- Restoration before views exist: restore by setting model state and `setViewControllers`, not by selecting rows.

## Diagnostics in the first device build

`Logger` category "Navigation": tab selected or reselected; each push and pop with stack depth and top controller; delegate `willShow` / `didShow` arriving; closes detected by `isMovingFromParent`; each deferred push; each presentation with its presenter; each restoration step with `isViewLoaded`. Removed in stage 6.

## Open points

- One row at the bottom of a scrolled article (tab button, actions, Search) is only possible with the iOS 26 accessory. With a toolbar there are two rows; on iOS 18 always two.
- Tab bar minimising is documented for iPhone only.
- Resolved: the full-screen article mode (Settings > Articles > Full Screen Articles) was removed on 16 December 2026 (the owner's decision: without split views the article is always full screen).
- Whether the app opens on Stories or on the tab last used.

## As built (stages 1 to 3, build 16)

Not compiled or run when written. Diagnostics: the console lines that begin with `NAV`.

### Stage 1: deleted

- The classic layout: `SceneRouter.isClassicLayout`, `isTabLayout` and every branch that served them, in `SceneDelegate` (the whole classic launch and URL path), `SceneCoordinator`, `MainTimelineViewController`, `MainFeedCollectionViewController` (the classic toolbar, its progress view, `configureToolbarWithProgressView`, the classic Add menu), the feed cells, `FeedInspectorViewController+Health.swift` (`showsHealthSection`), `KeyboardManager` (the classic Go To block and `hiddenGoToActions`), and `RootSplitViewController`'s `goToStories`, `goToCoverageGaps`, `goToToday`, `goToAllUnread`, `goToStarred`; `SceneCoordinator.selectCoverageGapsFeed` and `selectDefaultSmartFeedDuringRestoration`.
- The native-hiding experiment (`usesNativeTabBarHiding`, `configureNativeTabBarHiding`) and all manual tab bar hiding and motion (`moveTabBar`, `tabBarTransition`, `screenWillAppear` and its three callers, `shouldHideTabBar`, `prefersTabBarHidden`, `updateTabBarVisibility`, `settleTabBar`, `abandonTabBarTransition`, `setTabBarHidden`, `tabBarIsOffScreen`, `SceneRouter.moveTabBarAway`, `moveTabBarBack`, `revealTabBarView`, `concealTabBarView`, `resetTabBarAppearance`, `setTabBarHidden(for:)`). The tab bar is always shown and minimises on scroll down on iOS 26 (`MainTabBarController.viewDidLoad`).

### Stage 2: the hierarchy

- **Window.** `UISceneStoryboardFile` is gone from `iOS/Resources/Info.plist`. `SceneDelegate.scene(_:willConnectTo:options:)` makes the `UIWindow`, `connectTabs(in:connectionOptions:)` makes the `SceneRouter`, `SceneRouter.start(in:restoresFeedsSelection:)` sets the tab bar controller as root, then `makeKeyAndVisible()`. `Main.storyboard` is unchanged: its split view scene is never instantiated; the feeds list, timeline and article are made by identifier.
- **`TabNavigationController`** (`iOS/Tabs/TabNavigationController.swift`): each tab's navigation controller. It has `RootSplitViewController`'s responder actions (the selectors in `KeyboardManager` and the shortcut plists), and in `viewDidAppear` the first-appearance work (`SceneRouter.tabDidAppear`, then `resetFocus`, which focuses the screen on top of the stack). The undo manager is the responder chain's, as before (the window's).
- **`SceneCoordinator`**: `init(role:hidingReadArticlesState:)` makes its screens from `Main.storyboard`, its `navigationController` with the feeds list (Feeds) or the timeline (others) as root, and sets every `coordinator` before any view can load. One timeline and one article controller per tab, reused. `ArticleViewController.updateUI` does nothing until its view is loaded, since the article can now be set before it is pushed.
- **Stack** (`iOS/SceneCoordinator+Stack.swift`): `showTimeline(animated:)`, `showArticle(animated:)`, `popToTimeline()` (pops only), `popToRoot()`. Each works out the wanted stack and pops, pushes or sets only the difference (`setStack`), so a screen already in the stack is never pushed again. A change asked for during a push or pop is kept in `pendingStackChange` (`PendingStackChange`: its name, animation and wanted-stack function) and runs on the run loop turn after the transition ends, or 0.6 s later if the transition's completion never comes (`pendingStackChangeFallbackDelay`; whichever comes first runs it, the other finds nothing or waits again); only the last one runs. `wantsInStack(_:)`: whether a screen is in the waiting change's stack, or else in the stack as it is. Nothing changes while `isNavigationDisabled`. Every former `showColumn` call is one of these four; animation is off during restoration.
- **Closing screens**: `viewWillDisappear` with `isMovingFromParent` records what the leaving screen shows (`timelineWillClose`, `articleWillClose`: `closingTimelineFeed`, `closingArticle`); `viewDidDisappear` with `isMovingFromParent` calls `timelineWasClosed()` or `articleWasClosed()` (which calls `timelineWasClosed` when a pop to the feeds list took both). A close is the reader going back only when the coordinator no longer wants that screen (`wantsInStack`); then it clears only what still belongs to it: the feed selection and activities if the timeline's feed is still `closingTimelineFeed`, the current article, its row's selection and the reading activity if the current article is still `closingArticle` (the bars are shown again either way). A newer feed or article chosen while the old screen was leaving stays. `isTimelineViewControllerPending`, `isArticleViewControllerPending` and the feeds list's delayed `deselectIfNeccessary` are gone. The navigation controller delegate's `willShow` and `didShow` only log.
- **Restoration end**: `restorationFetchSerialNumber` is the fetch the restored feed's selection waits for; `restoreSelectedArticle` ends restoration, and so does `cancelPendingAsyncFetches` when a newer fetch supersedes it, so `isRestoringState` never stays on.
- **Next Unread to another feed** no longer sets `currentArticle` to nil: it looks from the top of the new timeline (`selectNextArticleInTimeline(startingRow: 0, animated:)`), and with nothing unread loaded the article on screen stays the current article, as it stayed on screen before the restructure.
- **During a push or pop** (including a back swipe) the timeline counts no rows as shown for Mark as Read and checks again when the transition ends; on an interactive back swipe from the article it hides the toolbar only when the swipe completes.
- **Presenting**: `SceneCoordinator.present(_:)` and `presentSettings(opensStories:)`, through `withFrontmostController` (topmost presented controller not being dismissed, from the tab bar controller, after any transition). `SettingsView.presentingParentController` is a `UIViewController` (the presenter), and `SettingsView.coordinator` shows a dinosaur's feed.
- **Router**: `SceneRouter()` makes the Feeds coordinator; `articleTab(_:role:)` makes the others' coordinators (`articleTabCoordinators`), returning their navigation controllers to `UITab`. `allCoordinators` is public; `AppDelegate.manualRefresh` gathers open feeds from every coordinator (`SceneDelegate.coordinators`). Reselecting a tab: UIKit pops its navigation controller to the root; at depth 1 `SceneCoordinator.scrollRootListToTopIfShown()` scrolls the list up. The router's pending actions (`whenOnScreen`) stay until stage 6.
- **Bars**: the timeline has no bottom toolbar at any width (Mark All as Read, then the filter, trailing in the navigation bar; `MainTimelineViewController.configureToolbar`, `updateToolbarPlacement`). The feeds list keeps the gear, Current Activity, the filter and +. The article's toolbar items, as before, in the navigation controller's toolbar above the tab bar (shown in `ArticleViewController.viewWillAppear`, hidden by the lists and by `articleWasClosed`).
- **Full Screen Articles removed** (16 December 2026): the setting, `AppDefaults.articleFullscreenAvailable`, `articleFullscreenEnabled`, `logicalArticleFullscreenEnabled` and `.articleFullscreenAvailableDidChange`; the article's title tap zone and the web view's top and bottom tap zones; `WebViewController.showBars`, `hideBars`, `restoreBars` and its full-screen safe area and scroll edge changes; the long-press article menu that replaced the hidden bars (and `ContextMenuPreviewViewController.swift`; its storyboard scene is left, never instantiated); status bar hiding (`SceneCoordinator.prefersStatusBarHidden`, `showStatusBar`, `hideStatusBar`, the status bar overrides in `TabNavigationController` and `MainTabBarController`); the timeline's navigation bar fade-in. The article's pop-gesture delegate stays: it lets the edge swipe back win over the page view controller's swipe between articles.
- **Tab bar minimising on iOS 26**: `ArticleViewController.updateContentScrollView()` is the one call of `setContentScrollView(_:for: .bottom)` (iOS 15 API, checked against Apple's documentation), with the current page's web view scroll view (`WebViewController.scrollView`). Called from `viewDidAppear`, after each page change, after a swipe, and when a page installs a new web view (`WebViewControllerDelegate.webViewControllerDidInstallWebView`). Stage 5 starts here.
- **Pop gesture**: the article sets its `PoppableGestureRecognizerDelegate` on its own navigation controller's `interactivePopGestureRecognizer`.
- **Deleted**: `iOS/RootSplitViewController.swift`, `iOS/Tabs/TimelineSplitFactory.swift`, the split view delegate, column widths (`saveTimelineWidth`, `saveSidebarWidth`, `timelineDidLayout`, `sidebarDidLayout`), `isRootSplitCollapsed`, `revealColumn`, `splitViewStateDidChange`, the timeline's toolbar progress view and `preserveScrollPosition`, `returnToFirstScreenOrScrollToTop`. `AppDefaults.splitViewPreferredDisplayMode`, `timelineWidth` and `sidebarWidth` are no longer read.
- **Diagnostics**: `NavigationLog.log` (`iOS/Tabs/NavigationLog.swift`), Logger category "Navigation" at notice level and a `print` of the same line with the prefix `NAV`: tab selected and reselected, each stack change with depth and top controller, waits for a transition and deferred runs, `willShow`/`didShow`, closes, presentations with their presenter, restoration steps with `isViewLoaded`.

### Stage 3: selection by item

- `SceneCoordinator.selectFeed(_:animations:deselectArticle:completion:)` is the entry point. `MainFeedCollectionViewController.selectSidebarItem(indexPath:animations:)` turns a row into its item. `currentFeedIndexPath` is computed from `timelineFeed` (Feeds tab only).
- Previous and next feed (`prevFeedsListItem`, `nextFeedsListItem`) and Next Unread across feeds (`nextUnreadFeedsListItem`, `selectPrevUnreadFeed`) walk the feeds list's visible rows in order (`feedsListNodes`, from the list's current snapshot), from the timeline's item.
- Only the Feeds coordinator has a feeds list (`mainFeedCollectionViewController` is nil elsewhere; `rebuildBackingStores` and the other list work do nothing there). `onlySmartFeed` and `isTreeEmpty` are gone from `SidebarTreeControllerDelegate` (the Mac never set them); `startTabRoleIfNeeded` and `selectPinnedSmartFeedIfNeeded` are gone. Stories and Coverage Gaps select their smart feed at the end of `SceneCoordinator.init`. Search sets its timeline from its search feed delegate as before (`searchArticles`).

## Change of 16 December 2026: the article is a full-screen cover

The owner chose the cover after trying the pushed article (`PrePublishDesign.md` 7.1). The article is no longer part of a tab's stack: `showArticle` presents it, in its own navigation controller, full screen from the tab bar controller with the zoom transition, and closing it is a dismissal. Stage 5 above is dropped. The rest of this file stands until the "As built" section is brought up to date.
