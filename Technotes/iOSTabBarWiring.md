# iOS tab bar: how it is wired

Status: built, 14 December 2026 (workstream E), tabs revised to design section 5.3. Not yet compiled or run by the owner. The look is in `PrePublishDesign.md` section 4; this file is the wiring. Deployment target iOS 18.0; built with Xcode 26 (iOS 26 SDK). Nothing iOS 27-only.

## The kill switch

The tab layout is the default. The classic layout (one split view, Stories and Coverage Gaps in the feeds list) comes back with the user default `WireloomClassicLayout` = YES. In Xcode: Product > Scheme > Edit Scheme > Run > Arguments > Arguments Passed On Launch, add `-WireloomClassicLayout YES`. It is read once at launch (`SceneRouter.isClassicLayout`). With it on, `SceneDelegate` runs the code it ran before the tab layout, `SceneRouter` is never created, and every change below is behind `router != nil`, `SceneRouter.isTabLayout` or a role other than `.feeds`.

## Three facts that decide it

1. **The coordinator chooses timelines by sidebar row, not by feed** (`SceneCoordinator.selectSidebarItem(indexPath:)`). Collapse logic, Next Unread, `clearTimelineIfNoLongerAvailable` and restoration all read the selected row. A coordinator cannot show a smart feed that is not a row in its own feeds list.
2. **A split view's column style cannot change after creation.** One shared three-column split cannot become "list | article" for Stories.
3. **The article screens use the concrete `SceneCoordinator`** in about 50 calls (`ArticleViewController`, `WebViewController`, `ArticleIconSchemeHandler`, the Summary and Coverage Gap panel presenters).

## Approach: one coordinator and one split view per article tab

Each article tab owns a `RootSplitViewController` and a `SceneCoordinator` with a `CoordinatorRole` (`iOS/Tabs/CoordinatorRole.swift`):

- `.feeds`: the storyboard's three-column split, as in the classic layout. The only role that restores and saves state.
- `.pinned(smartFeed)`: Stories or Coverage Gaps. Its feeds tree is that one smart feed (`SidebarTreeControllerDelegate.onlySmartFeed`), so every row-based code path works with the timeline at row (0,0). It drives a two-column split from `TimelineSplitFactory` (timeline primary, article secondary, list 375 pt) and keeps a storyboard `MainFeedCollectionViewController` that is never shown, only so its row data exists.
- `.search`: the Search tab, same two-column shape, empty tree (`SidebarTreeControllerDelegate.isTreeEmpty`).

In the tab layout the Feeds tab's tree leaves out Stories and Coverage Gaps (`SidebarTreeControllerDelegate.excludedSmartFeedIDs`); Starred, and Today and All Unread when switched on, stay. Mac uses none of these options.

## Hierarchy

`MainTabBarController` (`iOS/Tabs/MainTabBarController.swift`) is the window's root; `SceneRouter` (`iOS/Tabs/SceneRouter.swift`) owns it and the coordinators. Tabs via `UITab`, in this order:

| Tab | Symbol | Content |
|---|---|---|
| Stories | `square.stack.3d.up.fill` | two-column split, `.pinned(storiesFeed)`; badge |
| Coverage Gaps | `circle.lefthalf.filled` | two-column split, `.pinned(coverageGapsFeed)`; badge |
| Feeds | `list.bullet` | the storyboard split (the window's original root), `.feeds` |
| Settings | `gearshape` | `UIHostingController(SettingsView)` as the root, no Done button (`SceneRouter.makeSettingsView`, `SettingsTabHost`) |
| Search (`UISearchTab`) | system | two-column split, `.search` |

There is no Subscriptions tab on iOS (design 5.3); the Mac keeps its Subscriptions view. The Show Stories and Show Coverage Gaps settings hide those tabs (`SceneRouter.isVisible`, `visibleTabs`, `sidebarSmartFeedsVisibilityDidChange`); a hidden tab keeps its coordinator and split view, and links or Handoff for it go to Feeds. The app opens on the first shown of Stories, Coverage Gaps and Feeds. Stories, Coverage Gaps and Search are created the first time their tab is needed (`SceneRouter.articleTab(_:role:)`). The Feeds coordinator is created at launch, like the classic one. Badges are `UnreadCountDisplay.text(for:)` of each smart feed's unread count (a number, a dot, or nothing), updated on `.UnreadCountDidChange` from those smart feeds and on `.unreadCountDisplaySettingDidChange`. iPad: `mode = .tabSidebar`. iOS 26: `tabBarMinimizeBehavior = .onScrollDown`.

## Behaviour

- **Never drive a coordinator whose split is not on screen.** `SceneRouter.show(_:then:)` selects the tab, then `whenOnScreen` queues the action until that tab's split view is in the window (retried every 0.1 s, up to 50 times). A tab's first appearance runs `prepareForFirstAppearance` from `RootSplitViewController.viewDidAppear` (via `SceneRouter.splitViewControllerDidAppear`) and before every queued action, so it never depends on a queued action running in time.
- **Launch and restoration.** `SceneRouter.start(in:restoresFeedsSelection:)` runs the Feeds coordinator's `restoreWindowState(restoreSelection: false)` at launch (expanded folders, hide-read state, read-feeds filter, the feeds list built off screen exactly as the classic layout does). On iPad the saved selection is restored the first time the Feeds tab is on screen (`SceneCoordinator.restoreSelection(_:)`), unless an external action is navigating. On iPhone the Feeds tab opens on the feeds list. The Feeds tab never falls back to Stories (`restoreSelectedSidebarItemAndArticle` skips `selectDefaultSmartFeedDuringRestoration` when there is a router). Stories and Coverage Gaps restore only their list (`SceneCoordinator.startTabRoleIfNeeded`).
- **Saved state** (risk 2). Only the Feeds role writes `selectedArticle`, `selectedSidebarItem`, the column widths, the display mode, the expanded containers, the hide-read state, and (in `WebViewController`) the article's scroll position and Reader View state. Every role checks `role.writesSavedState`. One `HidingReadArticlesState` is shared by every coordinator.
- **Tab bar in the article** (iPhone, and any collapsed split). `SceneCoordinator.navigationController(_:willShow:animated:)` calls `setTabBarHidden` alongside the push or pop, and again in the transition's completion when a back swipe is cancelled; `didShow`, collapse, expand and every router action re-assert it (`updateTabBarVisibility`). Only the coordinator on screen changes it. `hidesBottomBarWhenPushed` is not used.
- **Toolbars.** In the tab layout the feeds list's toolbar is hidden (`MainFeedCollectionViewController.configureNavigationBarForTabLayout`): Current Activity is leading in its navigation bar (a button on iOS 18 too; kept because it is the only way to see what a refresh is doing and its errors), and Add is trailing, a menu of Browse Sources, Add Feed by Address and Add Folder (`configureAddMenuForTabLayout`; Browse Sources calls `SceneCoordinator.showBrowseSources`), with the health filter to its left (see "Feeds tab: health" below). The read-feeds filter is not in the bar. There is no gear: Settings is a tab. The refresh text is the feeds list's navigation subtitle on iOS 26 (`updateNavigationBarSubtitles`, as before); on iOS 18 it is not shown in the tab layout, since the feeds list has no section footer to put it in. The timeline's toolbar is hidden (`SceneRouter.hidesTimelineToolbar(in:)`) at compact width (iPhone, iPad Slide Over or narrow split) and, in the two-column tabs (Stories, Coverage Gaps, Search), at every width, as in frame 4g: the read filter and then Mark All as Read sit trailing in the navigation bar (`MainTimelineViewController.updateToolbarPlacement`, re-run on size-class change and collapse or expand); Next Unread stays in the article's toolbar and on the keyboard. The Feeds tab's timeline keeps its toolbar at regular width. In the tab layout the read filter is a standard bar button item: its filled symbol in the accent colour when on (`resetUI`).
- **Titles.** Stories, Coverage Gaps and Search have the system's large title, from `navigationItem.title`, which collapses on scrolling (`MainTimelineViewController.usesLargeTitle`, `configureLargeTitle`); they have no title label and no subtitle. The Search tab's title is "Search" while there is no search. The Feeds tab's timeline keeps its small title label. The article sets `largeTitleDisplayMode = .never`, so pushed over those lists it keeps a small bar. The feeds list has its large title on iPad too.
- **Settings.** In the tab layout `showSettings` and `showStoriesSettings` (⌘,, the AI Summary and Coverage Gap panels' settings action) select the Settings tab (`SceneRouter.showSettings(opensStories:)`); Stories Settings goes to the Stories screen through `SettingsView.storiesRequestCount`. From the tab, Add Account and theme import anchor to the tab's hosting controller, a dinosaur's feed opens in the Feeds tab, and Add NetNewsWire News Feed presents over the tab. Every list refreshes with pull-to-refresh; there is no Refresh menu.
- **Next Unread** is unchanged in Feeds. Elsewhere it stays in the list and goes round to the top (`selectNextUnread`, `selectPrevUnread`, `isNextUnreadAvailable`); the timeline's "Next: feed" footer is hidden (`nextSidebarItemWithUnreadArticles` returns nil).
- **Hand-offs to Feeds** (`SceneCoordinator.handOffToFeeds`). In the other roles these go to the Feeds tab: Go to Today, All Unread and Starred (`selectSmartFeed`), previous and next feed (`selectPrevFeed`, `selectNextFeed`), Go to Feed (`discloseFeed`), and an article opened in its own feed (`handleReadArticle`, used by the Coverage section and the widgets' fallback). Add Folder presents its sheet over the current tab instead. Toggle Read Feeds Filter does nothing outside Feeds.
- **Deep links** (`SceneRouter`): notifications, the Unread, Today and Starred widgets, the First Unread shortcut, `feed:` URLs and the Add shortcut go to Feeds; the Top Stories widget to Stories; Handoff or Spotlight naming the Stories or Coverage Gaps feed to that tab (`SceneCoordinator.showPinnedList(articleUserInfo:)`), anything else to Feeds; Show Search, Article Search (⌥⌘F) and Search for This Story to Search; theme files and `wireloom://theme` as before, presented over whatever is on screen (`SceneRouter.presentingCoordinator`; `SceneCoordinator.presentationBase` starts at the tab bar controller). Theme download notifications are handled only by the presenting coordinator.
- **Search.** The per-timeline search ("Here" / "All Articles") is installed only in the classic layout and the Search role (`MainTimelineViewController.configureSearchController`). The Search tab always searches every article and hides the scope bar. Selecting the tab puts the cursor in the search field unless a search is still showing (`SceneCoordinator.activateSearch(for:)`).
- **Keyboard.** ⌘1 to ⌘5 select the tabs (`MainTabBarController.keyCommands`). In the tab layout Go To Today, All Unread and Starred move from ⌘1, ⌘2, ⌘3 to ⌘6, ⌘7, ⌘8 (`KeyboardManager.globalAuxilaryKeyCommands`).
- The introduction presents from `window.rootViewController`: no change.

## Feeds tab: health (design 5.3)

Built 14 December 2026, not yet compiled or run by the owner. All of it is behind `MainFeedCollectionViewController.usesFeedsTabDesign` (tab layout and the Feeds role) or `SceneRouter.isTabLayout`.

- **Lookup.** `FeedHealthStore` (`iOS/MainFeed/FeedHealthStore.swift`) owns one `SubscriptionsViewModel`, with its filter left on All, and turns its rows into dictionaries: by feed, by health level (sorted by name), and the worst level per folder. Cells only look up; nothing is measured per cell. Screens that show health call `addClient()` and `removeClient()` (the feeds list from `viewDidAppear` to `viewDidDisappear`, the feed inspector likewise). The view model observes only while there is a client; changes in between set a flag, and the next client brings one refresh. Each new result posts `.feedHealthDidChange`.
- **Rows.** `FeedHealthSymbolView` is added in code to the two storyboard cells, between the title and the unread count, in place of the storyboard's constraint between those two (found at run time; without it the symbol is left out). `configure(_:sidebarItemNode:)` sets `healthLevel`; a folder shows its symbol only while collapsed. On `.feedHealthDidChange` only the visible items are reconfigured.
- **Filter.** `healthFilter` (nil is All Feeds; not saved). The button and its menu: `makeHealthFilterButton`, `updateHealthFilterButton`. The filtered list uses the list's own data source: `applySnapshot` passes every snapshot through `feedsTabSnapshot(replacing:)`, which, while a filter is on, returns one section (`FeedsListSection.filtered(level)`) holding the matching feeds' own tree nodes in name order. So a tap on a filtered row is the same `selectSidebarItem(indexPath:)` as any row's, and the context menu, the swipes and Next Unread work by row as before. The rows are `UICollectionViewListCell`s with a SwiftUI row (`FeedHealthRowView`) and the info accessory; the section's header is the line with Show All. Going between the full and a filtered list reloads the list rather than diffing it (`applyNextSidebarUpdateIfPossible`), since the same feed changes its kind of cell; afterwards `SceneCoordinator.feedsListLayoutDidChange` finds the current feed's row again. `SceneCoordinator.selectFeed` removes the filter first when asked for a feed the filter leaves out (Go to Feed from another tab, a notification, a new feed). Dragging is off while filtered.
- **Empty states.** With no feeds in any active account the snapshot is one empty section and the view controller's `contentUnavailableConfiguration` shows No Feeds Yet and Browse Sources (`updateNoFeedsMessage`). A filter that matches nothing shows its sentence as the collection view's background view.
- **Feed inspector.** The inspector's table has static cells, so the Health section is not a table section: it is SwiftUI (`FeedInspectorHealthHeader`) in the first section's header, under the icon (`FeedInspectorViewController+Health.swift`), with a spinner until the first measurement is in.
- **Not built:** the iOS 18 refresh line as the list's footer (the list would need a footer in every section).

## Risks and how each is handled

1. **The hidden feeds list.** `startTabRoleIfNeeded` loads its view, builds the snapshot, and selects row (0,0) both straight after the apply and in its completion, so it works whether or not the completion runs off screen. Its `viewDidLoad` doesn't become first responder outside Feeds; `resetFocus`, `navigateToFeeds`, `showInAppBrowser`, `showAddFolder` and `dismissIfLaunchingFromExternalAction` don't use it outside Feeds; `saveSidebarWidth` is Feeds-only.
2. **Shared saved state.** See Behaviour.
3. **Two-column collapse.** `topColumnForCollapsing` returns `.secondary` (with an article) or `.primary` outside Feeds. `RootSplitViewController.showColumn` maps `.supplementary` to `.primary` in a two-column split (`timelineColumn`); `revealColumnInCollapsedMode` uses the timeline's navigation controller.
4. **Timeline set up too early.** `TimelineSplitFactory` calls `setViewController(_:for:)` before anything loads the timeline's view, so `viewDidLoad` has its navigation controller. The storyboard scene has `storyboardIdentifier="MainTimelineViewController"`.
5. iPad Feeds tab may be crowded (tab sidebar plus three columns).
6. Memory: up to four article web views; lazy tabs limit this.

## Not built

The iPad sidebar's **Feeds group** (design 4.2: accounts and folders under the tabs). It would take a `UITabGroup` for Feeds whose children are `UITab`s built from `AccountManager.shared.sortedActiveAccounts` and their folders, rebuilt on `.ChildrenDidChange`, `.DisplayNameDidChange`, `.UserDidAddAccount` and `.UserDidDeleteAccount`; each child's selection routed to the Feeds coordinator (`show(.feeds) { $0.discloseFeed(...) }` for a feed, a new folder-selecting call for a folder), every child showing the same Feeds split, and sidebar delegate handling so the children appear only in sidebar form. About a day's work, mostly keeping the group in step with the accounts.

## Touch points (by function)

| File | Function | Change |
|---|---|---|
| `iOS/SceneDelegate.swift` | `scene(_:willConnectTo:options:)`, `connectTabLayout`, and each lifecycle and routing method | Tab layout through `SceneRouter`; classic path unchanged |
| `iOS/SceneCoordinator.swift` | `init`, `restoreSelection`, `restoreSelectedSidebarItemAndArticle`, `currentArticle`, `isNextUnreadAvailable`, `didEnterBackground`, `saveTimelineWidth`, `saveSidebarWidth`, `saveExpandedContainers`, `selectSidebarItem`, `splitViewController(_:willChangeTo:)` | Roles; saved state only from Feeds |
| | `selectNextUnread`, `selectPrevUnread`, `nextSidebarItemWithUnreadArticles` | Next Unread stays in the list outside Feeds |
| | `selectPrevFeed`, `selectNextFeed`, `selectSmartFeed`, `discloseFeed`, `handleReadArticle`, `showSearch`, `searchAllArticles` | Hand off to the router |
| | `resetFocus`, `navigateToFeeds`, `showInAppBrowser`, `showAddFolder`, `dismissIfLaunchingFromExternalAction`, `toggleReadFeedsFilter`, `markAsReadAndShowSidebar`, `handleSidebarSmartFeedsVisibilityDidChange`, `userDidAddFeed`, `importDownloadedTheme`, `themeDownloadDidFail` | Role checks |
| | `topColumnForCollapsing`, `splitViewControllerDidCollapse`/`DidExpand`, `navigationController(_:willShow:)`/`didShow`, `revealColumnInCollapsedMode`, `withFrontmostController`, `topPresentingViewController` | Two columns; tab bar; presentation |
| | new: `startTabRoleIfNeeded`, `showPinnedList`, `activateSearch`, `updateTabBarVisibility`, `handOffToFeeds`, `feedsListLayoutDidChange`; `selectFeed` | Tab layout; health filter |
| `iOS/RootSplitViewController.swift` | `showColumn`, `timelineColumn`, `viewDidAppear`, `markAllAsReadAndGoToNextUnread` | Two-column mapping; first appearance |
| `iOS/Stories/SceneCoordinator+TopStoriesWidget.swift` | `handleTopStoriesWidgetLink` | The Stories tab always has its list |
| `Shared/Tree/SidebarTreeControllerDelegate.swift` | `childNodesForRootNode`, `smartFeedsInTree` | Excluded / only-this smart feeds / empty tree |
| `iOS/MainTimeline/MainTimelineViewController.swift` | `viewDidLoad`, `viewWillAppear`, `configureToolbar`, `resetUI`, `rebuildToolbarItems`, `configureSearchController`, `willPresentSearchController`, `updateToolbarPlacement`, `updateNavigationBarTitle` | Toolbar, search, large titles |
| `iOS/MainFeed/MainFeedCollectionViewController.swift` | `viewDidLoad`, `configureCurrentActivityButton`, `configureNavigationBarForTabLayout`, `configureContextMenu`, `configureAddMenuForTabLayout`, `viewWillAppear`, `viewDidAppear`, `viewDidDisappear`, `configureToolbarWithProgressView`, `configureDiffableDataSource`, `applySnapshot`, `applyNextSidebarUpdateIfPossible`, both `configure(_:sidebarItemNode:)`, `handleFeedIconImageDidChange` | Navigation bar items, Add menu, health |
| `iOS/MainFeed/Collection View Cells/MainFeedCollectionViewCell.swift`, `MainFeedCollectionViewFolderCell.swift` | `healthLevel`, `awakeFromNib`, `accessibilityLabel`, `updateConfiguration`, `setDisclosure` | Health symbol |
| `iOS/Inspector/FeedInspectorViewController.swift` | `viewDidLoad`, `viewDidAppear`, `viewDidDisappear`, `viewLayoutMarginsDidChange`, `heightForHeaderInSection`, `viewForHeaderInSection` | Health section |
| `iOS/Article/ArticleViewController.swift` | `viewDidLoad` | Small bar over a large-title list |
| `iOS/Article/WebViewController.swift` | `isShowingExtractedArticle`, `windowScrollY` | Saved only by Feeds |
| `iOS/KeyboardManager.swift` | `globalAuxilaryKeyCommands` | ⌘6–⌘8 in the tab layout |
| `iOS/Base.lproj/Main.storyboard` | Timeline scene | `storyboardIdentifier="MainTimelineViewController"` |
| `iOS/Settings/SettingsView.swift` | `body`, `destinationView`, `addNetNewsWireNewsFeed` | Settings as a tab root |
| `iOS/Tabs/*` | new | Router, tab bar controller, role, split factory, Settings tab host |
