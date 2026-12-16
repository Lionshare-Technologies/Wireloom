# iOS navigation: one stack per tab

Status: plan, 16 December 2026, from a read-only study of the code. Nothing here is built yet. The decision and its reasons are in `PrePublishDesign.md` section 7. This file replaces `iOSTabBarWiring.md` when the work lands; until then that file describes what is in the app.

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
- The existing full-screen article mode hides the navigation bar and toolbar but would leave the tab bar.
- Whether the app opens on Stories or on the tab last used.
