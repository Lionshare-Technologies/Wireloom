# iOS tab bar: how it is wired

Status: chosen approach, 14 December 2026, from a read-only study of the code. Nothing compiled. The look is in `PrePublishDesign.md` section 4; this file is the wiring. Deployment target iOS 18.0; built with Xcode 26 (iOS 26 SDK). Nothing iOS 27-only.

## Three facts that decide it

1. **The coordinator chooses timelines by sidebar row, not by feed** (`selectSidebarItem(indexPath:)`, `SceneCoordinator.swift` about line 1404). Collapse logic, Next Unread, `clearTimelineIfNoLongerAvailable` and restoration all read the selected row. A coordinator cannot show a smart feed that is not a row in its own feeds list.
2. **A split view's column style cannot change after creation.** One shared three-column split cannot become "list | article" for Stories, and collapsed on iPhone it would always start at the feeds list.
3. **The article screens use the concrete `SceneCoordinator`** in about 50 calls (`ArticleViewController`, `WebViewController`, `ArticleIconSchemeHandler`, the Summary and Coverage Gap panel presenters).

## Approach: one coordinator and one split view per article tab

Rejected: one shared split re-parented between tabs (fragile appearance calls, loses your place when switching tabs, ruled out by fact 2); small purpose-built list controllers (amounts to writing a second coordinator and a second timeline).

Each article tab owns a `RootSplitViewController` and a `SceneCoordinator` with a role:

- `.feeds`: today's storyboard split, unchanged.
- `.pinned(smartFeed)`: Stories or Coverage Gaps. Its feeds tree is reduced to that one smart feed, so every row-based code path keeps working with the timeline always at row (0,0). It drives a two-column split built in code (`RootSplitViewController(style: .doubleColumn)`: timeline primary, article secondary) and keeps a feeds-list controller that is never shown, only so its row data exists.
- `.search`: the Search tab, same two-column shape.

## Hierarchy

`MainTabBarController` (`UITabBarController` subclass), tabs via `UITab`:

| Tab | Content |
|---|---|
| Stories | two-column split, `.pinned(storiesFeed)` |
| Coverage Gaps | two-column split, `.pinned(coverageGapsFeed)` |
| Feeds | storyboard `RootSplitViewController`, `.feeds` |
| Subscriptions | `UINavigationController` > `UIHostingController` (SwiftUI) |
| Search (`UISearchTab`) | two-column split, `.search` |

iPad: the same, with `mode = .tabSidebar`. Tabs are created the first time they are needed.

## Behaviour

- Opens on Stories. **Never drive a coordinator whose split is not on screen**: the router selects the tab, then acts on the next run-loop turn.
- Restoration: Feeds restores as today, the first time its tab appears. Stories and Coverage Gaps restore the list only.
- Hiding the tab bar in the article on iPhone: in the coordinator's navigation-controller delegate `willShow`, call `tabBarController?.setTabBarHidden(_:animated:)` alongside the transition; re-assert in the completion when a back swipe is cancelled. Do not rely on `hidesBottomBarWhenPushed`.
- Deep links: notifications, Unread/Today/Starred widgets, "first unread" shortcut go to Feeds; Top Stories widget to Stories; Handoff or Spotlight carrying the Stories or Coverage Gaps feed ID to that tab, anything else to Feeds; "show search" to Search; `feed:` and `wireloom://theme` as today.
- Keyboard: the responder chain reaches the visible tab's split. Go to Today/All Unread/Starred, Add Folder, previous/next feed and Go to Feed, when invoked in a pinned coordinator, hand off to the router, which switches to Feeds. ⌘1 to ⌘5 select tabs.
- Next Unread: unchanged in Feeds; elsewhere it stays in that list.
- The introduction presents from `window.rootViewController`: no change.
- The per-timeline search ("Here" / "All Articles") goes away in tab mode.
- Toolbars: the gear, Current Activity and + are today in the Feeds *bottom* toolbar (`Main.storyboard` about lines 369 to 376). In tab mode they move to the navigation bar; the timeline's bottom toolbar is hidden on iPhone and Mark All as Read moves to the navigation bar, so two bars never stack above the tab bar.

## APIs

| API | Minimum | Confidence |
|---|---|---|
| `UITab(title:image:identifier:viewControllerProvider:)`, `UITabBarController.tabs` / `selectedTab` / `mode` / `sidebar` | iOS 18 | high |
| `tabBarController(_:didSelectTab:previousTab:)` | iOS 18 | high |
| `setTabBarHidden(_:animated:)` | iOS 18 | high |
| `UISearchTab(viewControllerProvider:)` | iOS 18 | high |
| `UISearchTab.automaticallyActivatesSearch` | iOS 26 | medium |
| `tabBarMinimizeBehavior = .onScrollDown` | iOS 26 | medium to high |
| `UISplitViewController(style:)` | iOS 14 | high |

Unknown: whether the search field moves into the tab bar on iOS 26 when the Search tab's content is a split view. If not, it shows in the timeline's navigation bar.

## Stages (each leaves the app working)

0. A router and a kill switch: with the launch argument or user default `WireloomClassicLayout` = YES, `SceneDelegate` runs today's code exactly and Stories and Coverage Gaps are back in the feeds list.
1. Tab shell with Feeds and Subscriptions; tab bar hiding; toolbar items moved to the navigation bar.
2. Coordinator roles, tree configuration, Stories and Coverage Gaps tabs, deep-link routing.
3. Search tab.
4. iPad sidebar polish, ⌘1 to ⌘5.

## Risks

1. **The hidden feeds-list controller.** Assumes a diffable data source's `apply` completion runs when its view is not in a window. If it does not, pinned tabs stay empty. Load its view explicitly; route its `sidebarDidLayout`, `becomeFirstResponder` and presentation calls through role checks.
2. **Shared saved state.** Coordinators would overwrite each other's `selectedArticle`, `selectedSidebarItem`, column widths, display mode, expanded folders, the scroll and reader-view state written by `WebViewController` (lines 64 to 85) and hide-read state. Only the Feeds role saves these; one shared `HidingReadArticlesState` is passed to every coordinator.
3. **Two-column collapse.** `topColumnForCollapsing` must never return `.supplementary` for a two-column split; `showColumn` maps `.supplementary` to `.primary`.
4. **Timeline set up too early.** `MainTimelineViewController.viewDidLoad` returns before installing its title view when it has no navigation controller (about lines 263 to 266): install it in the split before its view loads.
5. iPad Feeds tab may be crowded (tab sidebar plus three columns).
6. Memory: up to four article web views; lazy tabs limit this.

## Touch points

| File | Where | Change |
|---|---|---|
| `iOS/SceneDelegate.swift` | 20–74, 76–115, 119–217, 222–233 | Classic or tab root; lifecycle calls to all coordinators; URL, shortcut and activity handling to the router; restoration activity from the selected tab |
| `iOS/SceneCoordinator.swift` | 63–93, 397–460 | `role`, weak `router`, shared hide-read state; columns and widths by role |
| | 302–313, 1436/1448, 1063–1111, 2164–2175 | Only the Feeds role writes saved state |
| | 351–359, 1651–1724 | Next Unread limited to the current list outside Feeds |
| | 462–512 | Pinned role selects row (0,0) |
| | 574–588, 676–683, 740–747, 1468–1494, 1872–1918, 3049–3082 | Hand off to the router |
| | 940–947, 1778–1784, 2064–2068 | Skipped in the pinned role |
| | 2004, 2052, 2121–2133 | Present from the split, not the feeds list |
| | 2141–2162, 2191–2225, 2249–2283 | Two-column collapse; tab bar hiding in `willShow`; navigation controller by role |
| `iOS/RootSplitViewController.swift` | `showColumn` 56–82 | Column mapping for two columns |
| `iOS/Stories/SceneCoordinator+TopStoriesWidget.swift` | 21–44 | Go to the Stories tab |
| `Shared/Tree/SidebarTreeControllerDelegate.swift` | 43–63 | Optional excluded / only-this smart feeds (Mac unaffected by default) |
| `iOS/MainTimeline/MainTimelineViewController.swift` | 287–308, 956–978, 1222–1297 | Search controller only in the Search role; toolbar hidden in tab mode |
| `iOS/MainFeed/MainFeedCollectionViewController.swift` | 117–151, 802–826 | Gear, Activity and + to the navigation bar in tab mode |
| `iOS/Article/WebViewController.swift` | 64–85 | Save scroll and reader state only in the Feeds role |
| `iOS/Base.lproj/Main.storyboard` | about line 103 | `storyboardIdentifier="MainTimelineViewController"` |
| new `iOS/Tabs/MainTabBarController.swift` | | Tabs, delegate, status bar forwarding, ⌘1–5 |
| new `iOS/Tabs/SceneRouter.swift` | | Owns coordinators, builds tabs lazily, routing |
| new `iOS/Tabs/CoordinatorRole.swift`, `TimelineSplitFactory.swift` | | Role enum; two-column split builder |

Line numbers are from `wireloom` on 14 December 2026, before the sidebar-order work merged; recheck them.
