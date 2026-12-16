//
//  SceneCoordinator+Stack.swift
//  Wireloom
//
//  What a coordinator shows (Technotes/iOSNavigation.md): its tab’s
//  navigation stack (Feeds: the feeds list, then a timeline; Stories,
//  Coverage Gaps and Search: the timeline) and, layered over it, the article
//  cover (ArticleNavigationController, presented full screen with the zoom
//  transition; PrePublishDesign.md 7.1). The article is never in the stack.
//
//  One description of what is wanted, `NavigationState` (the stack and
//  whether the cover is up), and one function that makes the screen match it,
//  `applyNavigationChange`. Each of the four operations describes the state it
//  wants; the stack pops or pushes only the difference, so a screen already in
//  it is never pushed again, and the cover is presented or dismissed only when
//  it is not already as wanted. A cover already up stays up and its article
//  changes in place.
//
//  A change asked for while a push, pop, presentation or dismissal is in
//  flight waits for it to end; only the last one asked for then runs. When the
//  cover is to go down, the stack is set under it first, without animation,
//  then the cover is dismissed. When it is to come up, the stack is set first,
//  and the cover follows once a push or pop has ended. Nothing changes while
//  navigation is disabled (Next Unread moving to another feed).
//
//  `wantedNavigationState` is the waiting change’s state when there is one,
//  else the state as it is. A screen that closes while it is still wanted was
//  replaced, not left by the reader (SceneCoordinator.timelineWasClosed,
//  articleWasClosed).
//
//  A link to an article (a widget, a notification, Handoff, the Coverage
//  section) deselects, selects a list and then the article. While a cover is
//  up, `holdArticleCoverForLink()` keeps it up meanwhile, so the article
//  changes in place; the hold ends when an article is shown, or after
//  `articleCoverHoldDuration`, when the cover closes if no article was found.
//

import UIKit

/// What a coordinator wants on screen: its tab’s stack, and whether the article cover is up over it.
struct NavigationState {
	let stack: [UIViewController]
	let isArticleCoverUp: Bool
}

/// A change waiting for a transition in flight to end. Its state is worked out when it runs.
struct PendingNavigationChange {
	let name: String
	let animated: Bool
	let wantedState: @MainActor (SceneCoordinator) -> NavigationState
}

extension SceneCoordinator {

	/// The timeline on top, pushed over the feeds list in the Feeds tab, and the article cover down.
	func showTimeline(animated: Bool) {
		changeNavigation(animated: animated, "show timeline") { coordinator in
			NavigationState(stack: coordinator.timelineStack, isArticleCoverUp: false)
		}
	}

	/// The article cover up, over the timeline.
	func showArticle(animated: Bool) {
		endArticleCoverHold()
		changeNavigation(animated: animated, "show article") { coordinator in
			NavigationState(stack: coordinator.timelineStack, isArticleCoverUp: true)
		}
	}

	/// The article cover down, the stack as it is. `how` is for the diagnostics.
	func popToTimeline(_ how: String = "programmatic") {
		changeNavigation(animated: true, "close article (\(how))") { coordinator in
			NavigationState(stack: coordinator.navigationController.viewControllers, isArticleCoverUp: false)
		}
	}

	/// Back to the tab’s first screen: the article cover down, then the feeds list, or the timeline in the other tabs.
	func popToRoot() {
		changeNavigation(animated: true, "pop to root") { coordinator in
			NavigationState(stack: coordinator.rootStack, isArticleCoverUp: false)
		}
	}

	/// The state the coordinator wants: the waiting change’s, or else the state as it is now.
	var wantedNavigationState: NavigationState {
		if let pendingNavigationChange {
			return wantedState(of: pendingNavigationChange)
		}
		return NavigationState(stack: navigationController.viewControllers, isArticleCoverUp: isArticleCoverUp || isArticleCoverPresentationRequested)
	}

	/// True when `viewController` is in the stack the coordinator wants.
	func wantsInStack(_ viewController: UIViewController?) -> Bool {
		guard let viewController else {
			return false
		}
		return wantedNavigationState.stack.contains { $0 === viewController }
	}

	/// True when the coordinator wants the article cover up.
	var wantsArticleCover: Bool {
		wantedNavigationState.isArticleCoverUp
	}

	/// Any push, pop, presentation or dismissal in flight that a change must wait for: in the tab’s stack, of the
	/// cover, or of whatever is presented frontmost (a sheet, or another tab’s cover, on its way in or out).
	var navigationTransitionCoordinator: (any UIViewControllerTransitionCoordinator)? {
		navigationController.transitionCoordinator ?? articleNavigationController.transitionCoordinator ?? frontmostPresenter.transitionCoordinator
	}

	/// True from the moment the cover is presented until its dismissal starts.
	var isArticleCoverUp: Bool {
		articleNavigationController.presentingViewController != nil && !articleNavigationController.isBeingDismissed
	}

	/// The view the article cover zooms out of and back into: the row of the current article in the timeline,
	/// when its tab is the selected one and the row is on screen. Nil: the system’s default transition.
	func articleCoverZoomSourceView() -> UIView? {
		guard let currentArticle, let mainTimelineViewController else {
			return nil
		}
		return mainTimelineViewController.rowView(for: currentArticle)
	}

	/// Keeps the cover up while a link deselects and selects its list, until an article is shown.
	func holdArticleCoverForLink() {
		guard isArticleCoverUp else {
			return
		}
		articleCoverHoldSerialNumber += 1
		let serialNumber = articleCoverHoldSerialNumber
		isArticleCoverHeld = true
		NavigationLog.log("\(role.logName): article cover held for a link")
		DispatchQueue.main.asyncAfter(deadline: .now() + Self.articleCoverHoldDuration) { [weak self] in
			guard let self, self.isArticleCoverHeld, self.articleCoverHoldSerialNumber == serialNumber else {
				return
			}
			self.isArticleCoverHeld = false
			NavigationLog.log("\(self.role.logName): article cover hold ended, article found \(self.currentArticle != nil)")
			if self.currentArticle == nil {
				self.popToTimeline("link found no article")
			}
		}
	}

	/// Ends a hold: an article was shown, Next Unread found none, or the reader closed the cover. Its timeout then
	/// finds no hold and does nothing.
	func endArticleCoverHold() {
		isArticleCoverHeld = false
	}
}

private extension SceneCoordinator {

	/// Long enough for a widget tapped at a cold start to find its article. The reader can close the cover at any time.
	static let articleCoverHoldDuration: TimeInterval = 10

	var rootStack: [UIViewController] {
		Array(navigationController.viewControllers.prefix(1))
	}

	var timelineStack: [UIViewController] {
		guard role.isFeeds, let mainTimelineViewController else {
			return rootStack
		}
		return rootStack + [mainTimelineViewController as UIViewController]
	}

	/// A change’s state, with the cover kept up while it is held for a link.
	func wantedState(of change: PendingNavigationChange) -> NavigationState {
		let state = change.wantedState(self)
		if !state.isArticleCoverUp && isArticleCoverHeld && isArticleCoverUp {
			return NavigationState(stack: state.stack, isArticleCoverUp: true)
		}
		return state
	}

	/// Makes the screen match the state `wantedState` returns, now or once a transition in flight has ended.
	func changeNavigation(animated: Bool, _ name: String, to wantedState: @escaping @MainActor (SceneCoordinator) -> NavigationState) {
		guard !isNavigationDisabled else {
			return
		}
		let change = PendingNavigationChange(name: name, animated: animated, wantedState: wantedState)
		if let transitionCoordinator = navigationTransitionCoordinator {
			waitForTransition(transitionCoordinator, toRun: change)
			return
		}
		pendingNavigationChange = nil
		applyNavigationChange(change)
	}

	func waitForTransition(_ transitionCoordinator: any UIViewControllerTransitionCoordinator, toRun change: PendingNavigationChange) {
		let isWaiting = pendingNavigationChange != nil
		pendingNavigationChange = change
		NavigationLog.log("\(role.logName): \(change.name) deferred until the transition in flight ends")
		guard !isWaiting else {
			return
		}
		runPendingNavigationChangeAfter(transitionCoordinator)
	}

	func runPendingNavigationChange() {
		guard let change = pendingNavigationChange else {
			return
		}
		if let transitionCoordinator = navigationTransitionCoordinator {
			runPendingNavigationChangeAfter(transitionCoordinator)
			return
		}
		pendingNavigationChange = nil
		NavigationLog.log("\(role.logName): deferred change runs: \(change.name)")
		applyNavigationChange(change)
	}

	/// On the next turn of the run loop after the transition ends, when UIKit has finished it. In case the
	/// transition’s completion never runs, the change is also tried after a short delay; whichever comes first
	/// runs it, and the other finds nothing waiting, or a transition still in flight and waits again.
	func runPendingNavigationChangeAfter(_ transitionCoordinator: any UIViewControllerTransitionCoordinator) {
		transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
			DispatchQueue.main.async { [weak self] in
				self?.runPendingNavigationChange()
			}
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + Self.pendingNavigationChangeFallbackDelay) { [weak self] in
			self?.runPendingNavigationChange()
		}
	}

	static let pendingNavigationChangeFallbackDelay: TimeInterval = 0.6

	/// The one function that makes the screen match a wanted state.
	func applyNavigationChange(_ change: PendingNavigationChange) {
		let wanted = wantedState(of: change)
		if !wanted.isArticleCoverUp {
			// A presentation still waiting for a sheet’s transition is no longer wanted.
			isArticleCoverPresentationRequested = false
		}
		let wasArticleCoverUp = isArticleCoverUp
		if wasArticleCoverUp && !wanted.isArticleCoverUp {
			// Under the cover, so without animation; the reader sees the cover go and the stack as it now is.
			setStack(wanted.stack, animated: false, change.name)
			dismissArticleCover(animated: change.animated, how: change.name)
			return
		}
		setStack(wanted.stack, animated: change.animated && !wasArticleCoverUp, change.name)
		guard wanted.isArticleCoverUp && !wasArticleCoverUp else {
			return
		}
		if let transitionCoordinator = navigationTransitionCoordinator {
			// The push or pop just started: the cover comes up once it has ended.
			waitForTransition(transitionCoordinator, toRun: change)
			return
		}
		presentArticleCover(animated: change.animated, change.name)
	}

	func presentArticleCover(animated: Bool, _ name: String) {
		guard navigationController.viewIfLoaded?.window != nil else {
			// Another tab is selected: a coordinator that isn’t on screen doesn’t present.
			NavigationLog.log("\(role.logName): \(name): article cover not presented, the tab is not on screen")
			return
		}
		NavigationLog.log("\(role.logName): \(name): present article cover, animated \(animated)")
		isArticleCoverPresentationRequested = true
		present(articleNavigationController, animated: animated) { [weak self] in
			guard let self else {
				return false
			}
			// `present` can wait for a sheet’s transition; a close asked for meanwhile wins.
			let isStillWanted = self.isArticleCoverPresentationRequested && self.wantsArticleCover
			self.isArticleCoverPresentationRequested = false
			if !isStillWanted {
				NavigationLog.log("\(self.role.logName): \(name): article cover no longer wanted, not presented")
			}
			return isStillWanted
		}
	}

	func dismissArticleCover(animated: Bool, how: String) {
		guard let presenter = articleNavigationController.presentingViewController else {
			return
		}
		articleNavigationController.dismissalDescription = how
		NavigationLog.log("\(role.logName): dismiss article cover (\(how)), animated \(animated)")
		// Under something it presented full screen (an image, Safari) the cover has already disappeared, and
		// won’t see its own dismissal: the close is reported here instead.
		let isCoverInWindow = articleNavigationController.viewIfLoaded?.window != nil
		// From its presenter, so whatever the cover presented goes with it.
		presenter.dismiss(animated: animated) { [weak self] in
			guard !isCoverInWindow, let self else {
				return
			}
			NavigationLog.log("\(self.role.logName): article cover dismissed from under a full-screen presentation")
			self.articleWillClose()
			self.articleWasClosed()
		}
	}

	func setStack(_ wantedStack: [UIViewController], animated: Bool, _ name: String) {
		let stack = navigationController.viewControllers
		guard !wantedStack.isEmpty, !Self.isSameStack(stack, wantedStack) else {
			return
		}
		if wantedStack.count < stack.count, Self.isSameStack(Array(stack.prefix(wantedStack.count)), wantedStack), let lastViewController = wantedStack.last {
			navigationController.popToViewController(lastViewController, animated: animated)
		} else if wantedStack.count == stack.count + 1, Self.isSameStack(stack, Array(wantedStack.prefix(stack.count))), let lastViewController = wantedStack.last {
			navigationController.pushViewController(lastViewController, animated: animated)
		} else {
			navigationController.setViewControllers(wantedStack, animated: animated)
		}
		NavigationLog.log("\(role.logName): \(name), depth \(stack.count) to \(navigationController.viewControllers.count), top \(navigationController.topViewController.map { String(describing: type(of: $0)) } ?? "none"), animated \(animated)")
	}

	static func isSameStack(_ stack: [UIViewController], _ otherStack: [UIViewController]) -> Bool {
		stack.count == otherStack.count && zip(stack, otherStack).allSatisfy { $0 === $1 }
	}
}
