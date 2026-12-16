# iOS navigation

How the iOS app is put together: one navigation stack per tab, on iPhone and iPad, and an article that opens as a full-screen cover. No split views anywhere on iOS. The decisions and their reasons are in `PrePublishDesign.md` sections 7 and 7.1.

Status, 16 December 2026: the tabs, the stacks and the cover were tested on an iPhone and are good. Launch without restoration, routing without polling, the keyboard and the removal of the diagnostics were written afterwards, the same day, and were not compiled or run when written.

Built with Xcode 26.2 against the iOS 26 SDK, deployment target iOS 18.0. Nothing that exists only in the iOS 27 SDK.

## Structure

- **Window.** `SceneDelegate.scene(_:willConnectTo:options:)` makes the `UIWindow` (there is no `UISceneStoryboardFile` in `iOS/Resources/Info.plist`), makes the `SceneRouter`, and `SceneRouter.start(in:)` sets its `MainTabBarController` as the root. `Main.storyboard` is only a source of view controllers by identifier: the feeds list, the timeline and the article. Its split view scenes are never instantiated.
- **Tabs.** `SceneRouter.makeTabs` makes four `UITab`s once: Stories, Coverage Gaps, Feeds and Search (`UISearchTab`). Show Stories and Show Coverage Gaps in Settings only take a tab out of `tabBarController.tabs`; its coordinator and stack stay. If the selected tab is hidden, the first shown tab is selected. Stories and Coverage Gaps show their unread counts as badges (`UnreadCountDisplay.text(for:)`: a number, a dot or nothing). On iOS 26 the tab bar minimises when a list scrolls down (`tabBarMinimizeBehavior = .onScrollDown`); nothing hides or moves it by hand.
- **One coordinator per tab.** `SceneCoordinator` is the timeline-and-article model of one tab (fetching, read and unread with undo, paging, Next Unread, summaries, Coverage, activities, hide-read, search). Its `role` (`CoordinatorRole`) is `.feeds`, `.pinned(SmartFeed)` (Stories, Coverage Gaps) or `.search`. `init(role:hidingReadArticlesState:)` makes its screens from the storyboard, its `TabNavigationController` (root: the feeds list in Feeds, the timeline elsewhere) and its `ArticleNavigationController` (the cover), and sets every `coordinator` before any view can load. Stories and Coverage Gaps select their smart feed at the end of `init`. The Feeds coordinator is made with the router; the others the first time their tab is needed, by the reader or by a link (`SceneRouter.makeCoordinatorIfNeeded(for:)`, also used by the tabs' view controller providers). One `HidingReadArticlesState` is shared by all; only the Feeds role saves it and the expanded folders (`CoordinatorRole.writesSavedState`).
- **Only the Feeds tab has a feeds list.** Its timeline is pushed over the list. A timeline is identified by its `SidebarItem` (`timelineFeed`), not by a row: `SceneCoordinator.selectFeed(_:animations:deselectArticle:completion:)` is the entry point, and `MainFeedCollectionViewController.selectSidebarItem(indexPath:animations:)` turns a tapped row into its item. `currentFeedIndexPath` is worked out from `timelineFeed`. Previous and next feed, and Next Unread across feeds, walk the list's visible rows (`feedsListNodes`). The Feeds list leaves out Stories and Coverage Gaps, which are tabs.
- **Reselecting a tab.** UIKit pops a tab's stack to its first screen. On the first screen `SceneCoordinator.scrollRootListToTopIfShown()` scrolls the list to the top (`SceneRouter.userDidReselect`, which ignores the second report UIKit can send for one tap).
- **Bars.** The tab stacks have no toolbar. The feeds list has Settings (the gear) and Current Activity leading, and the health filter and Add trailing. A timeline has Mark All as Read and the read filter trailing in its navigation bar; the Coverage Gaps list has Your Feeds by Side leading. Stories, Coverage Gaps and Search have large titles; the Feeds tab's timeline a small one.

## The stack and the article cover

`iOS/SceneCoordinator+Stack.swift`. The article is never in a tab's stack.

- **The cover.** `ArticleNavigationController`: the coordinator's one article view controller as the root of its own navigation controller, presented full screen over the whole window (tab bar and iPad sidebar too) with `preferredTransition = .zoom` (`configureArticleCover`). The zoom's source is `MainTimelineViewController.rowView(for:)` for the current article: the cell's content view when the list is loaded, on top of its stack in the selected tab, and the row is in the visible part of the list; else nil and the system's default transition. The provider runs at presentation and dismissal, so after Next or Previous the cover shrinks into the row of the article now showing. `definesPresentationContext` is true, so the image viewer (`.currentContext`) covers the cover. Its own navigation bar has the close button (`UIBarButtonItem(systemItem: .close)`) leading and the article arrows trailing; its own toolbar has the article's items (see The article's bars).
- **One model.** `NavigationState` is the stack and whether the cover is up. `showTimeline(animated:)` wants the timeline stack, cover down; `showArticle(animated:)` the timeline stack, cover up; `popToTimeline()` the stack as it is, cover down; `popToRoot()` the first screen, cover down. `applyNavigationChange` is the one function that makes the screen match: cover going down, the stack is set under it without animation and then the cover is dismissed from its presenter (whatever it presented goes with it); cover coming up, the stack is set first and the cover is presented once a push or pop has ended. A stack change pops or pushes only the difference (`setStack`), so a screen already in the stack is never pushed again. A cover already up stays up and its article changes in place.
- **Waiting.** A change asked for while a push, pop, presentation or dismissal is in flight (`navigationTransitionCoordinator`: the tab's stack, the cover, or the frontmost presenter) waits in `pendingNavigationChange` and runs on the run loop turn after the transition ends, or 0.6 s later if the transition's completion never comes (`pendingNavigationChangeFallbackDelay`). Only the last one asked for runs. `wantedNavigationState`, `wantsInStack(_:)` and `wantsArticleCover` read the waiting change's state, else the state as it is. Nothing changes while `isNavigationDisabled` (Next Unread moving to another feed).
- **Presenting.** A coordinator whose tab isn't in the window doesn't present the cover. Every sheet, alert and the cover go through `SceneCoordinator.present(_:animated:isStillWanted:)` (and `presentSettings`), which presents from the topmost presented controller that isn't being dismissed, starting at the tab bar controller, after any presentation in flight (`withFrontmostController`, `frontmostPresenter`). A cover presentation that waited for a sheet is asked again when it runs (`isArticleCoverPresentationRequested`) and is skipped if a close came meanwhile.
- **Closing.** The close button, Escape and Left Arrow call `closeArticle()`; the system's zoom gestures (drag down, edge swipe) dismiss directly. `ArticleNavigationController.viewWillDisappear` while being dismissed records what closes (`articleWillClose`); `viewDidDisappear` calls `articleWasClosed()` once per close; a drag let go reaches `viewDidAppear` instead (`articleCloseWasCancelled`). A pop of the Feeds tab's timeline does the same through `timelineWillClose` and `timelineWasClosed` (from `MainTimelineViewController`'s appearance callbacks with `isMovingFromParent`). A close is the reader's only when the coordinator no longer wants that screen; then it clears only what still belongs to it (the feed selection and activities, or the current article, its row's selection and the reading activity). A newer feed or article chosen while the old screen was leaving stays. A cover dismissed from under its own full-screen presentation (Safari, an image) reports its close from the dismissal's completion.
- **Links while a cover is up.** `holdArticleCoverForLink()` (notifications and Handoff, the Coverage section's other article, the widgets, `showPinnedList`, Next Unread across feeds) keeps the cover up while the link deselects and selects its list, so the article changes in place. The hold ends when an article is shown, when Next Unread finds none, when the reader closes the cover, or after 10 s (`articleCoverHoldDuration`), when the cover closes if no article was found.
- **Underneath.** Switching tabs closes the cover first (`SceneRouter.closeArticleCovers(except:then:)`). Tapping the row of the current article while its cover isn't wanted shows it again. Mark as Read when shown counts no rows while the cover is up or moving (`MainTimelineViewController.isListInView`) and checks again when it has gone.
- **The article's width on iPad.** The iOS stylesheet's `body` has `max-width: calc(var(--line-length) * 1em)` with automatic side margins.

## The article's bars

Written 16 December 2026, not compiled or run when written.

- **One bottom bar.** `ArticleViewController.installToolbarItems`: Read/Unread, Star, Reader View, Summarize (absent while summaries are Disabled), Open in Browser, Share, in that order, at every width. Share no longer moves to the top bar on iPhone.
- **One glass group (iOS 26).** A toolbar starts a new glass group at every fixed or flexible space between two items, so there is none between two buttons. The only space items are one flexible space before the first button and one after the last, which centre the group if it is narrower than the bar. `updateToolbarButtonWidths` (from `viewDidLayoutSubviews`) gives every button the same `UIBarButtonItem.width`, an equal share of the view's width less the safe area and 28 pt at each side, so the group reaches across the bar with its buttons evenly spread; Reader View, a custom view, gets the same width through `ArticleExtractorButton.barWidth`. Before iOS 26 the buttons are separated by flexible spaces, as they were.
- **No Next Unread button.** The article has none, in any setting: its bar item, outlet, action and `SceneCoordinator.isNextUnreadAvailable` are gone. ⌘/ still works in the article through `CoordinatedNavigationController.nextUnread(_:)`, and the timeline's Next footer is unchanged.
- **Source menu.** While the article was opened from Stories or Coverage Gaps (`SceneCoordinator.showsCoverageSourcesInPlace`) and its story has two or more sources, `navigationItem.titleView` is a `StorySourceMenuButton`: a capsule (`UIButton.Configuration.glass()` on iOS 26, `.gray()` before) with the name of the source being read and a chevron, never wider than 60% of the view, text size capped at `.extraExtraExtraLarge`. Its menu, Sources, is built each time it opens from `ArticleCoverageSection.sourceChoices(for:)`: the story's sources in the Coverage section's order (Left to Right, then those with no label), each with its lean label as subtitle and a checkmark on the one being read. Choosing one calls `SceneCoordinator.showCoverageSource`, the same path as a source's link in the Coverage section, so the article changes in place and the list and its row stay. `ArticleViewController.updateSourceMenu` (from `updateUI` and on `StoriesDidChange`) sets the name and puts the button in or takes it out; for any other article the title view is nil. The article arrows are unchanged.

## Launch

- A launch opens on Stories, or the first shown of Coverage Gaps and Feeds when Stories is hidden, with every tab on its first screen and no article open. Nothing reopens the feed or article the reader was on: the owner's decision ("default to Stories").
- `SceneRouter.start(in:)` calls `SceneCoordinator.loadSavedFeedsListState()` on the Feeds coordinator: the expanded folders (all sections on a first run), the hide-read state and the read-feeds filter, and the feeds list built from them (its view is loaded here, after its coordinator is set).
- The scene offers no state restoration activity. Handoff and Spotlight still work: an `NSUserActivity` arriving from outside goes to its tab (see Routing).
- If iOS brings the app back after it was only in the background and the process survived, everything is as it was. That is not restoration.
- **Defaults no longer read.** Older builds wrote these; their values are left in place and ignored: `selectedSidebarItem`, `selectedArticle`, `articleWindowScrollY`, `isShowingExtractedArticle`, `splitViewPreferredDisplayMode` (also taken out of `AppDefaults.Key.appGroupKeys`, the one-time move from the app-group suite; it is not needed there), `timelineWidth`, `sidebarWidth`. Still read and written: `expandedContainers`, `hideReadFeeds`, `smartFeedsHidingReadArticles`, `feedsHidingReadArticles`, `foldersShowingReadArticles`.

## Routing

`SceneRouter.show(_:then:)`: a hidden Stories or Coverage Gaps tab gives way to Feeds; another tab's cover is closed and its dismissal waited for; the tab is selected; its coordinator is made if it has none yet; then the action runs on it (`act(on:_:)`): at once if the tab's stack (or its cover) is in the window, else on the next turn of the run loop, by which the tab bar controller has put the selected tab in the window. Nothing polls. A stack can be set up while its tab is off screen; only presenting the cover needs the tab in the window, and links select their article after their list has loaded, by which time it is. A coordinator needs nothing more before it is acted on: what a tab needs is done in its coordinator's `init` and, for Feeds, at launch.

| Caller | Tab | Action |
|---|---|---|
| Notification (`handle(_ response:)`) | Feeds | `handle(_:)`, the article in its feed |
| Handoff, Spotlight (`handle(_ activity:)`) | Stories or Coverage Gaps when the activity names that smart feed and the tab is shown, else Feeds | `showPinnedList(articleUserInfo:)`, or `handle(_:)` (select feed, next unread, read article; Add Feed only presents its sheet) |
| Quick actions | Feeds (First Unread, Add), Search (Show Search) | `selectFirstUnreadInAllUnread`, `showAddFeed`, `activateSearch` |
| `feed:` and `feeds:` URLs | Feeds | `showAddFeed(initialFeed:initialFeedName:)` |
| Top Stories widget | Stories, or Feeds when Stories is hidden | `handleTopStoriesWidgetLink` |
| Unread, Today and Starred widgets | Feeds | `openWidgetLink`: the smart feed, then the article; Today's and All Unread's article in its own feed when that smart feed is hidden |
| Theme files, `wireloom://theme` | none | Presented over whatever is on screen (`presentingCoordinator`) |
| iPad sidebar's Feeds rows | Feeds | `openFromTabSidebar` (after the sidebar's own selection handling, one run loop turn later) |
| ⌘1, ⌘2, ⌘6 | That tab | `userDidSelectFromKeyboard`: another tab's cover closes, then the tab is selected |
| ⌘3, ⌘4, ⌘5 | Feeds | `selectStarredFeed`, `selectTodayFeed`, `selectAllUnreadFeed` |
| Selecting the Search tab | Search | `activateSearch(for: nil)`: the field is ready unless the last search is still showing |
| Article Search (⌥⌘F), Search for This Story | Search | `activateSearch(for:)` |
| Go to Feed, previous and next feed, Go to Today, All Unread and Starred, an article in its own feed, Dinosaurs' Go to Feed (from Stories, Coverage Gaps or Search) | Feeds | `handOffToFeeds`, then the same call on the Feeds coordinator |

## Keyboard

A hardware keyboard on iPhone and iPad. The shortcut plists in `Shared/Resources` are the Mac's too, so their entries are unchanged; the iOS meaning is in the selectors' implementations and in `KeyboardManager`.

| Where | Key | Selector | What it does |
|---|---|---|---|
| Feeds list | Up, Down Arrow | `selectNextUp:`, `selectNextDown:` | Moves the list's selection; opens nothing (`moveFeedsListSelection`) |
| Feeds list | Right Arrow, Return, Tab | `navigateToTimeline:` | Pushes the selected row's articles (the first row's if none), focuses them |
| Article list | Up, Down Arrow | `selectNextUp:`, `selectNextDown:` | Moves the list's selection; opens nothing, marks nothing read (`moveTimelineSelection`) |
| Article list | Right Arrow, Return | `navigateToDetail:` | Presents the cover with the selected row's article (the current article's, else the first row's, if none is selected) |
| A feed's articles in the Feeds tab | Left Arrow | `navigateToSidebar:` | Back to the feeds list, focuses it |
| Article cover | Left Arrow | `navigateToTimeline:` (on `ArticleViewController`) | Closes the cover |
| Article cover | Escape | `closeArticleFromKeyboard:` ("Close Article", `ArticleNavigationController`) | Closes the cover, except while a text field has the keyboard or a sheet is over the article |
| Article cover | Up, Down Arrow | `scrollLineUp:`, `scrollLineDown:` | Scrolls the article |
| Everywhere | ⌘1 to ⌘6 | `MainTabBarController.keyCommands` | As the Mac's Go menu: ⌘1 Stories, ⌘2 Coverage Gaps, ⌘6 Feeds select those tabs; ⌘3 Starred, ⌘4 Today, ⌘5 All Unread open in the Feeds tab; each left out while its tab or smart feed is hidden |

- Return in a list is added by `KeyboardManager` (`openSelectedRowKeyCommand`) and replaces the global Return (Open in App Browser) there; in the article Return still opens the in-app browser. With the timeline's Next button focused, its own Return and Space replace these.
- Each list command is offered only where it does something (`iOS/Tabs/ListKeyboardValidation.swift`: `canPerformAction(_:withSender:)` on the two lists asks `SceneCoordinator.canNavigateToTimeline`, `canNavigateToFeeds` and `canNavigateToDetail`). A declined command passes up the responder chain, where nothing answers it, so it is neither performed nor listed. Left Arrow is offered only in the Feeds tab's timeline.
- Focus goes to the screen on top: after a push or pop (`focusWhenTransitionCompletes`), when a tab's stack appears (`TabNavigationController.viewDidAppear`, `resetFocus`), and when the cover appears (`ArticleNavigationController.viewDidAppear`).
- The responder-chain actions (Next Unread, Mark as Read, Mark All as Read, Refresh, Settings and the rest) are on `CoordinatedNavigationController`, the superclass of both `TabNavigationController` and `ArticleNavigationController`, since a presented controller's responder chain doesn't pass through the tab's stack.
- Up and Down Arrow in a list used to open each article as the selection moved (the detail column showed it). With the cover they only move the selection. Down Arrow on the last row reaches the timeline's Next button only while an article is current.

## Feeds tab: health

The health of each subscription (`SubscriptionsHealth.md`), in the Feeds tab's list (`MainFeedCollectionViewController.usesFeedsTabDesign`) and in the feed inspector.

- **Lookup.** `FeedHealthStore` (`iOS/MainFeed/FeedHealthStore.swift`) owns one `SubscriptionsViewModel`, with its filter on All, and turns its rows into dictionaries: by feed, by level (sorted by name), and the worst level per folder. Cells only look up. The feeds list and the feed inspector are its clients while on screen; a change while neither is brings one refresh when one next appears. Each new result posts `.feedHealthDidChange`, and only visible items are reconfigured.
- **Rows.** `FeedHealthSymbolView` sits between the title and the unread count in both storyboard cells; a folder shows its symbol only while collapsed.
- **Filter.** `healthFilter` (nil is All Feeds; not saved), its button from `makeHealthFilterButton`. While a filter is on, `feedsTabSnapshot(replacing:)` returns one section holding the matching feeds' own tree nodes in name order, so a tap on a filtered row is the same `selectSidebarItem(indexPath:animations:)` as any row's. Going between the full and a filtered list reloads rather than diffs (`applyNextSidebarUpdateIfPossible`), and `SceneCoordinator.feedsListLayoutDidChange` finds the current feed's row again. `selectFeed` removes the filter first when asked for a feed it leaves out. Dragging is off while filtered.
- **Empty states.** No feeds in any active account: No Feeds Yet and Browse Sources (`updateNoFeedsMessage`). A filter that matches nothing shows its sentence as the list's background.
- **Feed inspector.** The Health section is SwiftUI (`FeedInspectorHealthHeader`) in the first section's header, with a spinner until the first measurement.

## iPad

- **The sidebar's Feeds group.** `FeedsSidebarGroup` (`iOS/Tabs/FeedsSidebarGroup.swift`) owns a `UITabGroup` titled Feeds, `preferredPlacement = .sidebarOnly`, after Search: the shown smart feeds other than Stories and Coverage Gaps, then each active account as a group of its folders. Feeds are not listed. Icons are each item's `smallIcon`; badges as on the tabs. Each row's identifier comes from its item, so a rebuild keeps the same `UITab`s; rebuilds and badge updates are coalesced to one per run loop turn.
- **Its rows own no view controller.** `MainTabBarController.tabBarController(_:shouldSelectTab:)` asks `SceneRouter.shouldSelect`, which refuses the group and its rows and opens the row in the Feeds tab (`openFromTabSidebar`): a smart feed or folder is selected as a tap in the feeds list would select it, so its articles are pushed over the list and Back leads to the list; an account pops to the list, removes the health filter if on, and expands and scrolls to the account (`expandAndRevealAccount`). The sidebar's highlight stays on Feeds.
- Nothing structural changes with size class. The cover covers the whole window, sidebar included.

- **Centred column.** When a list is wider than 700 pt plus its margins, its rows, headers, footers, swipe actions and selection sit in a centred 700 pt column (`iOS/Tabs/ListColumnLayout.swift`: `max(standardInset, (availableWidth - 700) / 2)`, applied in each list's compositional-layout section provider). Each list invalidates its layout when its width changes: rotation, window resizing, the tab sidebar opening or closing. Titles and bar items stay where UIKit puts them; empty and locked screens stay centred in the window. The feeds list looks the same on iPad as on iPhone, and rows use one selection style on both.

## Other behaviour

- **Settings** is a sheet, not a tab: `showSettings` and `showStoriesSettings` (the gear, ⌘,, the AI Summary and Coverage Gap panels' settings) are presented by the coordinator of the tab on screen (`SceneRouter.presentingCoordinator`). What Settings hands off to uses `presentingParentController`; a dinosaur's feed goes through `discloseFeed`.
- **Next Unread** in Feeds moves across feeds as before. Elsewhere it stays in the list and goes round to the top; the timeline's Next footer is hidden there (`nextSidebarItemWithUnreadArticles` returns nil).
- **Search.** The Search tab searches every article, with no scope bar. Other timelines have no search field.

## What a device taught us

Keep these in mind before changing this code.

- **A split view inside a tab loses the system's behaviour.** On a device the navigation controller delegate's `willShow` and `didShow` did not arrive inside split views, `hidesBottomBarWhenPushed` did nothing, and tapping the current tab did not pop. This is why there are no split views. Cleanup when a screen closes still hangs on that screen's own appearance callbacks (`viewWillDisappear` / `viewDidDisappear` with `isMovingFromParent`, or being dismissed), not on delegate calls, which also aren't sent for a cancelled back swipe.
- **Moving the tab bar by hand fought UIKit.** UIKit reported the bar shown while its view stayed hidden, and setting a frame on a transformed bar made it jump the wrong way first. The tab bar is now never hidden or moved by the app.
- **A controller used before its view loaded crashed.** Never touch outlets or a collection view from a coordinator without `isViewLoaded`; set `coordinator` before any view can load. `ArticleViewController.updateUI` does nothing until its view is loaded, since the article can be set before the cover is presented.
- **Indexing an empty UIKit array crashed** (`subviews[0]`): the article's web view is found by type.
- **Presenting over something being dismissed crashed.** One presenting path: the topmost presented controller that isn't being dismissed, after any transition in flight.
- **Pushing during a push crashed** (`NSInternalInconsistencyException` from `pushViewController`): every stack change waits for a transition in flight.

## Removed

For anyone searching for an old name: the classic layout and `WireloomClassicLayout`; `RootSplitViewController`, `TimelineSplitFactory`, column widths and display mode; tab bar hiding and motion and `WireloomNativeTabBarHiding`; Full Screen Articles; the hidden feeds lists of the other tabs (`onlySmartFeed`, `isTreeEmpty`, `startTabRoleIfNeeded`); the article in the stack; the Feeds tab's restoration of its feed, article, scroll position and Reader View (`restoreSelection`, `isRestoringState`, `pendingFeedsRestorationInfo`, `ArticleSpecifier`, `stateRestorationActivity`); polling for a tab to be on screen (`whenOnScreen`, `PendingAction`, `runPendingActions`, `schedulePendingActions`); the Toggle Sidebar command; the `NAV` diagnostics (`NavigationLog`); `RefreshProgressView`; RSCore's `PoppableGestureRecognizerDelegate`; `DefaultFeedsImporter` (its `DefaultFeeds.opml` is still in the bundle, unused).
