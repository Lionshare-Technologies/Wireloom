//
//  SceneCoordinator+Stack.swift
//  Wireloom
//
//  The four changes a coordinator makes to its tab’s navigation stack
//  (Technotes/iOSNavigation.md). Feeds: the feeds list, a timeline, the
//  article. Stories, Coverage Gaps and Search: the timeline, the article.
//
//  Each change compares the stack with the one it wants, so a screen already
//  in the stack is never pushed again, and pops or pushes only the
//  difference. A change asked for while a push or pop is in flight waits for
//  it to end; only the last one asked for then runs. A stack can be changed
//  while its tab is off screen. Nothing changes while navigation is disabled
//  (Next Unread moving to another feed).
//
//  `wantsInStack(_:)` answers whether a screen is in the stack the coordinator
//  wants: the waiting change’s stack when there is one, else the stack as it
//  is. A screen that closes while it is still wanted was replaced, not left
//  by the reader (SceneCoordinator.timelineWasClosed, articleWasClosed).
//

import UIKit

extension SceneCoordinator {

	/// The timeline on top: pushed over the feeds list in the Feeds tab, and the article popped if it is open.
	func showTimeline(animated: Bool) {
		changeStack(animated: animated, "show timeline") { coordinator in
			coordinator.timelineStack
		}
	}

	/// The article on top, with the timeline under it.
	func showArticle(animated: Bool) {
		changeStack(animated: animated, "show article") { coordinator in
			coordinator.articleStack
		}
	}

	/// Pops the article when it is open. Never pushes.
	func popToTimeline() {
		changeStack(animated: true, "pop to timeline") { coordinator in
			let stack = coordinator.navigationController.viewControllers
			guard let articleViewController = coordinator.articleViewController, let articleIndex = stack.firstIndex(where: { $0 === articleViewController }) else {
				return stack
			}
			return Array(stack.prefix(articleIndex))
		}
	}

	/// Back to the tab’s first screen: the feeds list, or the timeline in the other tabs.
	func popToRoot() {
		changeStack(animated: true, "pop to root") { coordinator in
			Array(coordinator.navigationController.viewControllers.prefix(1))
		}
	}

	/// True when `viewController` is in the stack the coordinator wants: the stack of the change waiting for a
	/// transition to end, or else the stack as it is now.
	func wantsInStack(_ viewController: UIViewController?) -> Bool {
		guard let viewController else {
			return false
		}
		let wantedStack = pendingStackChange?.wantedStack(self) ?? navigationController.viewControllers
		return wantedStack.contains { $0 === viewController }
	}
}

/// A change to the stack waiting for a push or pop in flight to end.
struct PendingStackChange {
	let name: String
	let animated: Bool
	let wantedStack: @MainActor (SceneCoordinator) -> [UIViewController]
}

private extension SceneCoordinator {

	var rootStack: [UIViewController] {
		Array(navigationController.viewControllers.prefix(1))
	}

	var timelineStack: [UIViewController] {
		guard role.isFeeds, let mainTimelineViewController else {
			return rootStack
		}
		return rootStack + [mainTimelineViewController as UIViewController]
	}

	var articleStack: [UIViewController] {
		guard let articleViewController else {
			return timelineStack
		}
		return timelineStack + [articleViewController as UIViewController]
	}

	/// Changes the stack to the one `wantedStack` returns, now or once a push or pop in flight has ended.
	/// The wanted stack is worked out when the change runs, from what is in the stack then.
	func changeStack(animated: Bool, _ name: String, to wantedStack: @escaping @MainActor (SceneCoordinator) -> [UIViewController]) {
		guard !isNavigationDisabled else {
			return
		}
		let change = PendingStackChange(name: name, animated: animated, wantedStack: wantedStack)
		if let transitionCoordinator = navigationController.transitionCoordinator {
			let isWaiting = pendingStackChange != nil
			pendingStackChange = change
			NavigationLog.log("\(role.logName): \(name) waits for the transition in flight")
			guard !isWaiting else {
				return
			}
			runPendingStackChangeAfter(transitionCoordinator)
			return
		}
		pendingStackChange = nil
		setStack(wantedStack(self), animated: animated, name)
	}

	func runPendingStackChange() {
		guard let change = pendingStackChange else {
			return
		}
		if let transitionCoordinator = navigationController.transitionCoordinator {
			runPendingStackChangeAfter(transitionCoordinator)
			return
		}
		pendingStackChange = nil
		NavigationLog.log("\(role.logName): deferred stack change runs: \(change.name)")
		setStack(change.wantedStack(self), animated: change.animated, change.name)
	}

	/// On the next turn of the run loop after the transition ends, when the navigation controller has finished it.
	/// In case the transition’s completion never runs, the change is also tried after a short delay; whichever comes
	/// first runs it, and the other finds nothing waiting, or a transition still in flight and waits again.
	func runPendingStackChangeAfter(_ transitionCoordinator: any UIViewControllerTransitionCoordinator) {
		transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
			DispatchQueue.main.async { [weak self] in
				self?.runPendingStackChange()
			}
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + Self.pendingStackChangeFallbackDelay) { [weak self] in
			self?.runPendingStackChange()
		}
	}

	static let pendingStackChangeFallbackDelay: TimeInterval = 0.6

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
