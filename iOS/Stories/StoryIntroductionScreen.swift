//
//  StoryIntroductionScreen.swift
//  Wireloom
//
//  The introduction on iOS: the pages of a run, in order (see
//  `StoryIntroduction.Page`): Welcome, AI Summaries, iCloud, Choose Your
//  Sources, Follow Topics, each in the same frame (StoryIntroductionFrame.swift,
//  Technotes/Wireloom11Design.md 1). Its state and steps are a
//  `StoryIntroductionFlow`. Each page is recorded as completed when the
//  reader leaves it forwards through its own button; Back goes back one page
//  and records nothing. The pages are a navigation stack with its bar
//  hidden, or, with Reduce Motion, one page at a time that cross-fades.
//
//  At launch `StoryIntroductionPresenter` shows the pages not completed yet,
//  the first time a scene becomes active, and only the pages' own buttons
//  end it: full screen on iPhone, the tall sheet (`TallSheet`) on iPad, and
//  neither can be swiped away. The Welcome Tour in Settings shows every page
//  again in an ordinary sheet that can be swiped away.
//  Technotes/iOSNavigation.md, "Introduction: flow and state".
//

import UIKit
import SwiftUI
import RSCore
import Account

struct StoryIntroductionScreen: View {

	@State private var flow: StoryIntroductionFlow
	@State private var summaryChoiceModel = StorySummaryChoiceModel()
	@State private var cloudModel = CloudIntroductionModel()
	/// True while Choose Your Sources is adding sources.
	@State private var isAddingSources = false
	/// True for a run of its own (the Welcome Tour): the last button reads Done.
	private let isTour: Bool
	@Environment(\.dismiss) private var dismiss
	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	/// The pages of `flow`; whoever made it sets its `finishHandler` and closes the screen.
	init(flow: StoryIntroductionFlow) {
		_flow = State(initialValue: flow)
		isTour = false
	}

	/// `pages` in a run of their own, in a sheet the screen closes itself
	/// after the last (the Welcome Tour).
	init(pages: [StoryIntroduction.Page]) {
		_flow = State(initialValue: StoryIntroductionFlow(pages: pages))
		isTour = true
	}

	var body: some View {
		pages
			.settingsAccentTint()
			.onAppear {
				prepareFlow()
			}
	}
}

private extension StoryIntroductionScreen {

	static let crossFadeDuration: TimeInterval = 0.25

	/// A navigation stack, so the edge swipe goes back one page. With Reduce
	/// Motion nothing slides: the current page cross-fades into the next.
	@ViewBuilder var pages: some View {
		if reduceMotion {
			ZStack {
				framedPage(flow.currentPage ?? .welcome)
					.id(flow.currentPage)
					.transition(.opacity)
			}
			.animation(.easeInOut(duration: StoryIntroductionScreen.crossFadeDuration), value: flow.currentPage)
		} else {
			NavigationStack(path: $flow.path) {
				framedPage(flow.pages.first ?? .welcome)
					.navigationDestination(for: StoryIntroduction.Page.self) { page in
						framedPage(page)
					}
			}
		}
	}

	func prepareFlow() {
		flow.applyPendingChoice = { [summaryChoiceModel] page in
			Self.applyPendingChoice(on: page, summaryChoiceModel: summaryChoiceModel)
		}
		if flow.finishHandler == nil {
			flow.finishHandler = {
				dismiss()
			}
		}
	}

	/// The AI Summaries page's Continue stores the key, if one was typed, and
	/// the choice. The page stays when the key could not be stored.
	static func applyPendingChoice(on page: StoryIntroduction.Page, summaryChoiceModel: StorySummaryChoiceModel) -> Bool {
		guard page == .summaries else {
			return true
		}
		summaryChoiceModel.saveAPIKey()
		guard summaryChoiceModel.apiKeyErrorMessage == nil else {
			return false
		}
		summaryChoiceModel.confirmChoice()
		return true
	}

	func framedPage(_ page: StoryIntroduction.Page) -> some View {
		StoryIntroductionFrame(flow: flow, page: page, isBusy: page == .sources && isAddingSources) {
			self.page(page)
		}
	}

	@ViewBuilder func page(_ page: StoryIntroduction.Page) -> some View {
		switch page {
		case .welcome:
			StoryWelcomePage(continues: flow.hasPage(after: .welcome), done: {
				flow.advance(from: .welcome)
			})
		case .summaries:
			StorySummaryIntroductionPage(model: summaryChoiceModel, continues: flow.hasPage(after: .summaries), done: {
				flow.advance(from: .summaries)
			})
		case .cloud:
			CloudIntroductionPage(model: cloudModel, done: {
				flow.advance(from: .cloud)
			})
		case .sources:
			StoryIntroductionSourcesPage(subscribingDidChange: { isAdding in
				isAddingSources = isAdding
			}, done: {
				flow.advance(from: .sources)
			})
		case .topics:
			StoryIntroductionTopicsPage(alwaysReadsDone: isTour, done: {
				flow.advance(from: .topics)
			})
		}
	}
}

// MARK: - StoryIntroductionPresenter

/// Shows the introduction at launch until every page is completed.
///
/// - It waits for a scene to become active whose root has nothing presented
///   and no transition in flight, then presents over that root: full screen
///   on iPhone, the tall sheet on iPad, neither dismissible by a gesture.
///   Something in the way (a link's sheet) is left alone; the next activation
///   tries again.
/// - One scene at a time shows it. Another window stays usable. If the
///   scene showing it goes away, the next scene to become active shows the
///   pages still not completed.
/// - While it is up, the coordinators present nothing over it
///   (`performAfterIntroduction`): what a link asked for comes up once it has gone.
/// - When the last page is completed it is dismissed once; then, in order,
///   a refresh starts if feeds were added, what links asked for meanwhile is
///   presented, and a moment later what waited for the whole introduction
///   (`performWhenIntroductionIsComplete`: the notification permission prompt).
@MainActor final class StoryIntroductionPresenter {

	static let shared = StoryIntroductionPresenter()

	private enum State {
		/// Nothing to show, or not started.
		case idle
		/// Pages to show: waiting for a scene that can present them.
		case waitingForScene
		/// The flow is up in `scene`.
		case showing
	}

	private var state = State.idle
	private weak var scene: UIWindowScene?
	private weak var hostingController: UIViewController?
	/// The active accounts' feeds when the flow came up, to tell whether any were added.
	private var feedCountAtStart = 0
	private var actionsAfterDismissal = [@MainActor () -> Void]()
	private var actionsAfterCompletion = [@MainActor () -> Void]()

	/// From the flow's dismissal to what waited for the whole introduction.
	private static let completionActionsDelay: Duration = .seconds(1)

	/// Call at launch. Does nothing once every page has been completed.
	func start() {
		guard state == .idle, !Platform.isRunningUnitTests, !StoryIntroduction.pagesForLaunch().isEmpty else {
			return
		}
		state = .waitingForScene
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidDisconnect(_:)), name: UIScene.didDisconnectNotification, object: nil)
	}

	/// Runs `action` now, or, while the introduction is up, once it has been dismissed.
	/// Scene coordinators present through this, so nothing is presented over it.
	func performAfterIntroduction(_ action: @escaping @MainActor () -> Void) {
		updateStateIfFlowWasLost()
		guard state == .showing else {
			action()
			return
		}
		actionsAfterDismissal.append(action)
	}

	/// Runs `action` now when there is no introduction to show, or else a
	/// moment after its last page has been completed and it has gone.
	func performWhenIntroductionIsComplete(_ action: @escaping @MainActor () -> Void) {
		guard state != .idle else {
			action()
			return
		}
		actionsAfterCompletion.append(action)
	}

	/// True when `controller` is the introduction presented at launch, or
	/// something presented over it.
	func isIntroduction(orOver controller: UIViewController) -> Bool {
		updateStateIfFlowWasLost()
		guard state == .showing, let hostingController else {
			return false
		}
		var current: UIViewController? = controller
		while let viewController = current {
			if viewController === hostingController {
				return true
			}
			current = viewController.presentingViewController
		}
		return false
	}

	/// Shows `pages` of the introduction, in order, over `viewController`,
	/// as an ordinary sheet that can be swiped away.
	static func present(from viewController: UIViewController, pages: [StoryIntroduction.Page]) {
		// On iPad a tall sheet, sized to the window. On iPhone the picker by itself gets the system's
		// form sheet size, which is taller.
		let phoneContentSize = pages.first == .sources ? nil : UIViewController.formSheetSize
		let hostingController = TallSheet.hostingController(rootView: StoryIntroductionScreen(pages: pages), presenter: viewController, phoneContentSize: phoneContentSize)
		viewController.present(hostingController, animated: true)
	}

	// MARK: - Notifications

	@objc func sceneDidActivate(_ notification: Notification) {
		guard let windowScene = notification.object as? UIWindowScene else {
			return
		}
		presentIfPossible(in: windowScene)
	}

	/// The scene showing the flow went away (its window was closed). The next
	/// scene to become active shows the pages still not completed.
	@objc func sceneDidDisconnect(_ notification: Notification) {
		guard state == .showing, let disconnectedScene = notification.object as? UIScene else {
			return
		}
		if let scene, scene !== disconnectedScene {
			return
		}
		flowWasLost()
	}
}

private extension StoryIntroductionPresenter {

	func presentIfPossible(in windowScene: UIWindowScene) {
		updateStateIfFlowWasLost()
		guard state == .waitingForScene else {
			return
		}
		let pages = StoryIntroduction.pagesForLaunch()
		guard !pages.isEmpty else {
			// Completed meanwhile, in the Welcome Tour in another window.
			introductionIsComplete()
			return
		}
		guard windowScene.activationState == .foregroundActive,
			  let window = windowScene.keyWindow ?? windowScene.windows.first,
			  let rootViewController = window.rootViewController,
			  rootViewController.viewIfLoaded?.window != nil,
			  rootViewController.presentedViewController == nil else {
			return
		}
		if let transitionCoordinator = rootViewController.transitionCoordinator {
			transitionCoordinator.animate(alongsideTransition: nil) { [weak self, weak windowScene] _ in
				guard let self, let windowScene else {
					return
				}
				self.presentIfPossible(in: windowScene)
			}
			return
		}
		present(pages, from: rootViewController, in: windowScene)
	}

	func present(_ pages: [StoryIntroduction.Page], from rootViewController: UIViewController, in windowScene: UIWindowScene) {
		let flow = StoryIntroductionFlow(pages: pages)
		let hostingController = Self.makeLaunchHostingController(flow: flow, presenter: rootViewController)
		flow.finishHandler = { [weak self, weak hostingController] in
			guard let self, let hostingController else {
				return
			}
			self.flowDidFinish(in: hostingController)
		}
		state = .showing
		scene = windowScene
		self.hostingController = hostingController
		feedCountAtStart = Self.activeFeedCount
		rootViewController.present(hostingController, animated: true)
	}

	/// Full screen on iPhone; the tall sheet on iPad (the system's sheet at
	/// compact width). Only the pages' own buttons end it: no swipe down,
	/// and a tap outside the iPad sheet does nothing.
	static func makeLaunchHostingController(flow: StoryIntroductionFlow, presenter: UIViewController) -> UIViewController {
		let rootView = StoryIntroductionScreen(flow: flow)
		let hostingController: UIViewController
		if UIDevice.current.userInterfaceIdiom == .pad {
			hostingController = TallSheet.hostingController(rootView: rootView, presenter: presenter, phoneContentSize: nil)
		} else {
			hostingController = UIHostingController(rootView: rootView)
			hostingController.modalPresentationStyle = .fullScreen
		}
		hostingController.isModalInPresentation = true
		return hostingController
	}

	/// The last page was completed: dismissed once, after any transition in flight.
	func flowDidFinish(in hostingController: UIViewController) {
		guard state == .showing, hostingController === self.hostingController else {
			return
		}
		if let transitionCoordinator = hostingController.transitionCoordinator {
			transitionCoordinator.animate(alongsideTransition: nil) { [weak self, weak hostingController] _ in
				guard let self, let hostingController else {
					return
				}
				self.flowDidFinish(in: hostingController)
			}
			return
		}
		guard let presenter = hostingController.presentingViewController, !hostingController.isBeingDismissed else {
			introductionWasDismissed()
			return
		}
		presenter.dismiss(animated: true) { [weak self] in
			self?.introductionWasDismissed()
		}
	}

	func introductionWasDismissed() {
		guard state == .showing else {
			return
		}
		let feedsWereAdded = Self.activeFeedCount > feedCountAtStart
		scene = nil
		hostingController = nil
		let actions = actionsAfterDismissal
		actionsAfterDismissal = []

		if feedsWereAdded {
			Self.refreshForNewFeeds()
		}
		if StoryIntroduction.pagesForLaunch().isEmpty {
			introductionIsComplete()
		} else {
			state = .waitingForScene
		}
		for action in actions {
			action()
		}
	}

	func introductionIsComplete() {
		state = .idle
		NotificationCenter.default.removeObserver(self, name: UIScene.didActivateNotification, object: nil)
		NotificationCenter.default.removeObserver(self, name: UIScene.didDisconnectNotification, object: nil)
		guard !actionsAfterCompletion.isEmpty else {
			return
		}
		let delay = Self.completionActionsDelay
		Task { @MainActor [weak self] in
			try? await Task.sleep(for: delay)
			self?.runActionsAfterCompletion()
		}
	}

	func runActionsAfterCompletion() {
		let actions = actionsAfterCompletion
		actionsAfterCompletion = []
		for action in actions {
			action()
		}
	}

	/// The flow's controller is gone without its last page completed: its
	/// scene disconnected, or something dismissed it. What links asked for
	/// meanwhile runs now; the pages still not completed wait for a scene.
	func flowWasLost() {
		state = .waitingForScene
		scene = nil
		hostingController = nil
		let actions = actionsAfterDismissal
		actionsAfterDismissal = []
		for action in actions {
			action()
		}
	}

	func updateStateIfFlowWasLost() {
		guard state == .showing, hostingController?.presentingViewController == nil else {
			return
		}
		flowWasLost()
	}

	static var activeFeedCount: Int {
		AccountManager.shared.activeAccounts.reduce(0) { count, account in
			count + account.flattenedFeeds().count
		}
	}

	/// The feeds just added already have their first articles; a refresh
	/// brings the rest, and Stories, at once.
	static func refreshForNewFeeds() {
		guard !AccountManager.shared.refreshInProgress else {
			return
		}
		AccountManager.shared.refreshAllWithoutWaiting(errorHandler: ErrorHandler.log)
	}
}
