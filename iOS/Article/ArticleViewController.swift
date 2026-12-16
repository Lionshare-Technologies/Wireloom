//
//  ArticleViewController.swift
//  NetNewsWire
//
//  Created by Maurice Parker on 4/8/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit
import os
import SafariServices
import WebKit
import RSCore
import Account
import Articles
import Symbols
import StorySummarizer

final class ArticleViewController: UIViewController {

	@IBOutlet private weak var prevArticleBarButtonItem: UIBarButtonItem!
	@IBOutlet private weak var nextArticleBarButtonItem: UIBarButtonItem!
	@IBOutlet private weak var readBarButtonItem: UIBarButtonItem!
	@IBOutlet private weak var starBarButtonItem: UIBarButtonItem!
	@IBOutlet private weak var actionBarButtonItem: UIBarButtonItem!

	private var defaultControls: [UIBarButtonItem]?

	private var pageViewController: UIPageViewController!
	private var isPageTransitionInProgress = false
	private var pendingSetViewController: WebViewController?

	private var currentWebViewController: WebViewController? {
		return pageViewController?.viewControllers?.first as? WebViewController
	}

	private var articleExtractorButton: ArticleExtractorButton = {
		let button = ArticleExtractorButton(type: .system)
		button.frame = CGRect(x: 0, y: 0, width: 44.0, height: 44.0)
		button.setImage(Assets.Images.articleExtractorOff, for: .normal)
		if #unavailable(iOS 26) {
			button.tintColor = Assets.Colors.primaryAccent
		} else {
			button.tintColor = .label
		}
		return button
	}()

	// Wireloom: the Summarize button, directly after Reader View, and the AI Summary panel it opens.
	private var articleExtractorBarButtonItem: UIBarButtonItem?
	private lazy var summarizeBarButtonItem: UIBarButtonItem = makeSummarizeBarButtonItem()
	// Wireloom: Open in Browser, directly before Share.
	private lazy var openInBrowserBarButtonItem: UIBarButtonItem = makeOpenInBrowserBarButtonItem()
	private let summaryPanelPresenter = SummaryPanelPresenter()
	/// The bar's items without the Summarize button, which is absent while summaries are Disabled.
	private var toolbarItemsWithoutSummarize: [UIBarButtonItem]?
	private var isSummarizeButtonInBar = false
	private var isSummarizeSymbolAnimating = false
	private var wasSummaryWorking = false
	/// A Summarize command that arrived before the article view was on screen.
	private var pendingSummaryScope: SummaryScope?
	/// Wireloom: the Coverage Gap panel (see ArticleViewController+CoverageGap.swift), and a
	/// Show Coverage Gap command that arrived before the article view was on screen.
	let coverageGapPanelPresenter = CoverageGapPanelPresenter()
	var isCoverageGapPending = false
	/// Wireloom: the source menu in the middle of the top bar while a story with two or more sources
	/// is open (see ArticleViewController+SourceMenu.swift).
	let sourceMenuButton = StorySourceMenuButton(frame: .zero)

	/// Wireloom: flexible spaces before the first and after the last button of the bottom bar on iOS 26.
	/// None stands between two buttons, where it would split the bar's glass into separate groups.
	/// Kept, so rebuilding the bar with unchanged items does not reassign them.
	private let leadingToolbarSpace = UIBarButtonItem.flexibleSpace()
	private let trailingToolbarSpace = UIBarButtonItem.flexibleSpace()
	/// The bottom bar keeps this much clear at each side, beyond the safe area.
	private static let toolbarSideMargin: CGFloat = 28.0
	private static let minimumToolbarButtonWidth: CGFloat = 44.0

	weak var coordinator: SceneCoordinator!

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "ArticleViewController")

	var article: Article? {
		didSet {
			Self.logger.debug("ArticleViewController: article didSet: \(self.article?.accountID ?? "nil") \(self.article?.articleID ?? "nil") \(self.article?.title ?? "nil")")

			if let controller = currentWebViewController, controller.article != article {
				controller.setArticle(article)
				if isPageTransitionInProgress {
					// Calling setViewControllers during an active page transition trips a UIPageViewController
					// internal assertion (NSInternalInconsistencyException) and crashes the app. Stash the
					// controller and flush it from didFinishAnimating once the transition has ended.
					pendingSetViewController = controller
				} else {
					DispatchQueue.main.async {
						// You have to set the view controller to clear out the UIPageViewController child controller cache.
						// You also have to do it in an async call or you will get a strange assertion error.
						// Re-check the transition state: a user swipe between enqueue and execution can flip
						// isPageTransitionInProgress to true, and calling setViewControllers then would crash.
						if self.isPageTransitionInProgress {
							self.pendingSetViewController = controller
						} else {
							self.pageViewController.setViewControllers([controller], direction: .forward, animated: false, completion: nil)
							self.syncArticleExtractorButtonState()
						}
					}
				}
			}
			if oldValue != article {
				// Wireloom: what the Summarize button showed, and a command waiting for the
				// article view to appear, belong to the previous article.
				wasSummaryWorking = false
				pendingSummaryScope = nil
			}
			updateUI()
			syncArticleExtractorButtonState()
			if oldValue != article {
				// Wireloom: an open AI Summary panel follows the article, and so does an open Coverage Gap panel.
				summaryPanelPresenter.articleDidChange(article)
				coverageGapPanelPresenter.articleDidChange(article)
				isCoverageGapPending = false
			}
		}
	}

	private let keyboardManager = KeyboardManager(type: .detail)
	override var keyCommands: [UIKeyCommand]? {
		return keyboardManager.keyCommands
	}
	override var canBecomeFirstResponder: Bool {
		true
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		// Wireloom: the article cover’s bar is small.
		navigationItem.largeTitleDisplayMode = .never
		// Wireloom: the article cover’s close button, at the leading edge (PrePublishDesign.md 7.1).
		let closeBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
			self?.coordinator?.closeArticle()
		})
		closeBarButtonItem.accessibilityLabel = NSLocalizedString("Close", comment: "Close")
		navigationItem.leftBarButtonItem = closeBarButtonItem

		NotificationCenter.default.addObserver(self, selector: #selector(unreadCountDidChange(_:)), name: .UnreadCountDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(contentSizeCategoryDidChange(_:)), name: UIContentSizeCategory.didChangeNotification, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleArticleSwipeNavigationEnabledDidChange(_:)), name: .articleSwipeNavigationEnabledDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleSummaryDidChange(_:)), name: .StoriesDidChange, object: nil)

		let appearance = UINavigationBarAppearance()
		appearance.configureWithDefaultBackground()
		navigationItem.standardAppearance = appearance
		navigationItem.scrollEdgeAppearance = appearance
		navigationItem.compactAppearance = appearance

		#if compiler(>=6.4.2)
		if #available(iOS 27.1, *) {
			registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (self: Self, _) in
				self.updateToolbarButtonWidths()
			}
		}
		#endif

		configureSourceMenu()

		articleExtractorButton.addTarget(self, action: #selector(toggleArticleExtractor(_:)), for: .touchUpInside)
		let articleExtractorBarButtonItem = UIBarButtonItem(customView: articleExtractorButton)
		articleExtractorBarButtonItem.title = NSLocalizedString("Reader View", comment: "Reader View")
		self.articleExtractorBarButtonItem = articleExtractorBarButtonItem

		if #available(iOS 26, *) {
			#if compiler(>=6.4)
			// visibilityPriority is new in iOS 27.
			if #available(iOS 27, *) {
				readBarButtonItem.visibilityPriority = .standard
				starBarButtonItem.visibilityPriority = .standard
				articleExtractorBarButtonItem.visibilityPriority = .low
				actionBarButtonItem.visibilityPriority = .high
			}
			#endif
			#if compiler(>=6.4.2)
			// A custom view’s axes can’t be inferred, so without this the button sits outside the vertical bar.
			if #available(iOS 27.1, *) {
				articleExtractorBarButtonItem.axisBehavior = .verticalPreferred
			}
			#endif
			// Wireloom: one row with no space item between two buttons, so the system draws one glass group.
			toolbarItems = [
				readBarButtonItem,
				starBarButtonItem,
				articleExtractorBarButtonItem,
				openInBrowserBarButtonItem,
				actionBarButtonItem
			]
		} else {
			let flex = { UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil) }
			toolbarItems = [
				readBarButtonItem,
				flex(),
				starBarButtonItem,
				flex(),
				articleExtractorBarButtonItem,
				flex(),
				openInBrowserBarButtonItem,
				flex(),
				actionBarButtonItem
			]
		}
		toolbarItemsWithoutSummarize = toolbarItems
		installToolbarItems()

		pageViewController = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [:])
		pageViewController.delegate = self
		updatePageViewControllerDataSource()

		// This code is to disallow paging if we scroll from the left edge, where the swipe that closes
		// the article cover starts. Without it the article could both close and page back at the
		// same time. That is really weird when it happens.
		let panGestureRecognizer = UIPanGestureRecognizer()
		panGestureRecognizer.delegate = self
		pageViewController.scrollViewInsidePageControl?.addGestureRecognizer(panGestureRecognizer)

		pageViewController.view.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(pageViewController.view)
		addChild(pageViewController!)
		NSLayoutConstraint.activate([
			view.leadingAnchor.constraint(equalTo: pageViewController.view.leadingAnchor),
			view.trailingAnchor.constraint(equalTo: pageViewController.view.trailingAnchor),
			view.topAnchor.constraint(equalTo: pageViewController.view.topAnchor),
			view.bottomAnchor.constraint(equalTo: pageViewController.view.bottomAnchor)
		])

		let controller = createWebViewController(article)

		articleExtractorButton.buttonState = controller.articleExtractorButtonState

		self.pageViewController.setViewControllers([controller], direction: .forward, animated: false, completion: nil)

		NotificationCenter.default.addObserver(self, selector: #selector(handleFindInArticle(_:)), name: .FindInArticle, object: nil)

		updateUI()
	}

	override func viewDidAppear(_ animated: Bool) {
		super.viewDidAppear(animated)
		if #available(iOS 26, *) {
			navigationController?.navigationBar.topItem?.subtitle = nil
		}
		if let scope = pendingSummaryScope {
			// Wireloom: a Summarize command from a timeline row, now that the article is on screen.
			pendingSummaryScope = nil
			summarize(scope)
		}
		if isCoverageGapPending {
			// Wireloom: Show Coverage Gap from a timeline row, now that the article is on screen.
			isCoverageGapPending = false
			showCoverageGap(from: nil, in: nil)
		}
	}

	override func viewSafeAreaInsetsDidChange() {
		// This will animate if the show/hide bars animation is happening.
		view.layoutIfNeeded()
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		// Wireloom: the bottom bar's buttons spread across the width the article now has.
		updateToolbarButtonWidths()
		updateSourceMenuWidth()
	}

	func updateUI() {
		// Wireloom: the coordinator can set the article before the cover is presented and its outlets exist.
		// viewDidLoad calls this again.
		guard isViewLoaded else {
			return
		}

		updateSourceMenu()

		guard let article = article else {
			articleExtractorButton.isEnabled = false
			prevArticleBarButtonItem.isEnabled = false
			nextArticleBarButtonItem.isEnabled = false
			readBarButtonItem.isEnabled = false
			starBarButtonItem.isEnabled = false
			actionBarButtonItem.isEnabled = false
			openInBrowserBarButtonItem.isEnabled = false
			updateSummarizeButton()
			return
		}

		prevArticleBarButtonItem.isEnabled = coordinator.isPrevArticleAvailable
		nextArticleBarButtonItem.isEnabled = coordinator.isNextArticleAvailable
		readBarButtonItem.isEnabled = true
		starBarButtonItem.isEnabled = true

		let permalinkPresent = article.preferredLink != nil
		articleExtractorButton.isEnabled = permalinkPresent
		actionBarButtonItem.isEnabled = permalinkPresent
		openInBrowserBarButtonItem.isEnabled = permalinkPresent

		if article.status.read {
			readBarButtonItem.image = Assets.Images.circleOpen
			readBarButtonItem.isEnabled = article.isAvailableToMarkUnread
			readBarButtonItem.accLabelText = NSLocalizedString("Mark Article Unread", comment: "Mark Article Unread")
		} else {
			readBarButtonItem.image = Assets.Images.circleClosed
			readBarButtonItem.isEnabled = true
			readBarButtonItem.accLabelText = NSLocalizedString("Selected - Mark Article Unread", comment: "Selected - Mark Article Unread")
		}

		if article.status.starred {
			starBarButtonItem.image = Assets.Images.starClosed
			starBarButtonItem.accLabelText = NSLocalizedString("Selected - Star Article", comment: "Selected - Star Article")
		} else {
			starBarButtonItem.image = Assets.Images.starOpen
			starBarButtonItem.accLabelText = NSLocalizedString("Star Article", comment: "Star Article")
		}

		updateSummarizeButton()
	}

	// MARK: Notifications

	@objc dynamic func unreadCountDidChange(_ notification: Notification) {
		updateUI()
	}

	@objc func statusesDidChange(_ note: Notification) {
		guard let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String> else {
			return
		}
		guard let article = article else {
			return
		}
		if articleIDs.contains(article.articleID) {
			updateUI()
		}
	}

	@objc func contentSizeCategoryDidChange(_ note: Notification) {
		currentWebViewController?.fullReload()
	}

	@objc func handleArticleSwipeNavigationEnabledDidChange(_ notification: Notification) {
		updatePageViewControllerDataSource()
	}

	/// A nil data source turns off swipe paging. `setViewControllers` still works.
	func updatePageViewControllerDataSource() {
		pageViewController.dataSource = AppDefaults.articleSwipeNavigationEnabled ? self : nil
	}

	/// Wireloom: a summary started, progressed, finished or failed, or a summary setting or the article’s story changed.
	@objc func handleSummaryDidChange(_ notification: Notification) {
		updateSummarizeButton()
		// Wireloom: the story's sources may have changed.
		updateSourceMenu()
	}

	// MARK: Actions

	@IBAction func toggleArticleExtractor(_ sender: Any) {
		currentWebViewController?.toggleArticleExtractor()
	}

	@IBAction func prevArticle(_ sender: Any) {
		coordinator.selectPrevArticle()
	}

	@IBAction func nextArticle(_ sender: Any) {
		coordinator.selectNextArticle()
	}

	@IBAction func toggleRead(_ sender: Any) {
		coordinator.toggleReadForCurrentArticle()
	}

	@IBAction func toggleStar(_ sender: Any) {
		coordinator.toggleStarredForCurrentArticle()
	}

	@IBAction func showActivityDialog(_ sender: Any) {
		currentWebViewController?.showActivityDialog(popOverBarButtonItem: actionBarButtonItem)
	}

	@objc func toggleReaderView(_ sender: Any?) {
		currentWebViewController?.toggleArticleExtractor()
	}

	// MARK: AI Summary (Wireloom)

	/// The Summarize button: opens the AI Summary panel on Story when the article is shown from
	/// Stories or Coverage Gaps and on Article from any other list, and starts that summary when
	/// none is stored and the automatic start is on.
	@objc func summarizeFromToolbar(_ sender: Any?) {
		let controller = StorySummaryController.shared
		guard let article, controller.isEnabled, controller.canSummarize(article) else {
			return
		}
		let scope = controller.pressToolbarButton(article: article, isShownFromStoryList: coordinator?.isArticleShownFromStoryList ?? false)
		showSummaryPanel(for: article, scope: scope)
	}

	/// Summarize Article and Summarize Story: commands that name their scope. Each opens the
	/// AI Summary panel on its scope and starts that summary when none is stored.
	func summarize(_ scope: SummaryScope) {
		let controller = StorySummaryController.shared
		guard let article, controller.isEnabled, controller.canSummarize(article) else {
			return
		}
		if scope == .story && controller.summarizableStory(for: article) == nil {
			return
		}
		guard isViewLoaded, view.window != nil else {
			// The article view is not on screen yet. `viewDidAppear` picks this up.
			pendingSummaryScope = scope
			return
		}
		if let transitionCoordinator {
			// The article view is on its way in: present once it has arrived.
			transitionCoordinator.animate(alongsideTransition: nil) { [weak self] _ in
				self?.summarize(scope)
			}
			return
		}
		controller.press(.namedCommand, scope: scope, article: article)
		showSummaryPanel(for: article, scope: scope)
	}

	// MARK: Keyboard Shortcuts

	/// Wireloom: the left arrow key closes the article cover, back to the list.
	@objc func navigateToTimeline(_ sender: Any?) {
		coordinator.closeArticle()
	}

	@objc func scrollLineDown(_ sender: Any?) {
		currentWebViewController?.scrollLineDown()
	}

	@objc func scrollLineUp(_ sender: Any?) {
		currentWebViewController?.scrollLineUp()
	}

	// MARK: API

	// Focus this view controller rather than the web view, since the web view is replaced on each article change.
	func focus() {
		becomeFirstResponder()
	}

	func canScrollDown() -> Bool {
		return currentWebViewController?.canScrollDown() ?? false
	}

	func canScrollUp() -> Bool {
		return currentWebViewController?.canScrollUp() ?? false
	}

	func scrollPageDown() {
		currentWebViewController?.scrollPageDown()
	}

	func scrollPageUp() {
		currentWebViewController?.scrollPageUp()
	}

	func stopArticleExtractorIfProcessing() {
		currentWebViewController?.stopArticleExtractorIfProcessing()
	}

	func openInAppBrowser() {
		currentWebViewController?.openInAppBrowser()
	}
}

// MARK: Find in Article
public extension Notification.Name {
	static let FindInArticle = Notification.Name("FindInArticle")
}

extension ArticleViewController {

	@objc func handleFindInArticle(_ notification: Notification) {
		presentFindNavigator()
	}

	override func find(_ sender: Any?) {
		presentFindNavigator()
	}

	override func findNext(_ sender: Any?) {
		currentWebViewController?.findInteraction?.findNext()
	}

	override func findPrevious(_ sender: Any?) {
		currentWebViewController?.findInteraction?.findPrevious()
	}

	// The web view handles Use Selection for Find while it has focus. When this view controller
	// has focus instead, the web view isn’t in the responder chain, so pass it along.
	override func useSelectionForFind(_ sender: Any?) {
		currentWebViewController?.useSelectionForFind()
	}

	override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
		if action == #selector(useSelectionForFind(_:)) {
			return currentWebViewController?.canUseSelectionForFind ?? false
		}
		if action == #selector(find(_:)) || action == #selector(findNext(_:)) || action == #selector(findPrevious(_:)) {
			return currentWebViewController?.findInteraction != nil
		}
		return super.canPerformAction(action, withSender: sender)
	}
}

// MARK: WebViewControllerDelegate

extension ArticleViewController: WebViewControllerDelegate {

	func webViewController(_ webViewController: WebViewController, articleExtractorButtonStateDidUpdate buttonState: ArticleExtractorButtonState) {
		guard webViewController === currentWebViewController else {
			return
		}
		syncArticleExtractorButtonState()
	}

}

// MARK: UIPageViewControllerDataSource

extension ArticleViewController: UIPageViewControllerDataSource {

	func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
		guard let webViewController = viewController as? WebViewController,
			let currentArticle = webViewController.article,
			let article = coordinator.findPrevArticle(currentArticle) else {
			return nil
		}
		return createWebViewController(article)
	}

	func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
		guard let webViewController = viewController as? WebViewController,
			let currentArticle = webViewController.article,
			let article = coordinator.findNextArticle(currentArticle) else {
			return nil
		}
		return createWebViewController(article)
	}

}

// MARK: UIPageViewControllerDelegate

extension ArticleViewController: UIPageViewControllerDelegate {

	func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
		isPageTransitionInProgress = true
	}

	func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
		isPageTransitionInProgress = false

		if let pending = pendingSetViewController {
			pendingSetViewController = nil
			// Async because UIKit is still finishing the swipe — a synchronous
			// setViewControllers here triggers an assertion in _UIQueuingScrollView.
			DispatchQueue.main.async {
				if self.isPageTransitionInProgress {
					self.pendingSetViewController = pending
				} else {
					self.pageViewController.setViewControllers([pending], direction: .forward, animated: false, completion: nil)
					self.syncArticleExtractorButtonState()
				}
			}
		}

		syncArticleExtractorButtonState()

		guard finished, completed else { return }
		guard let article = currentWebViewController?.article else { return }

		coordinator.selectArticle(article, animations: [.select, .scroll, .navigation])
		syncArticleExtractorButtonState()

		for viewController in previousViewControllers {
			if let webViewController = viewController as? WebViewController {
				webViewController.stopWebViewActivity()
			}
		}
	}
}

// MARK: UIGestureRecognizerDelegate

extension ArticleViewController: UIGestureRecognizerDelegate {

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
		// Paging is the only thing to hold back near the left edge. Refusing every other
		// recognizer there also blocked the split view's reveal gesture, so an edge swipe
		// did nothing over the article while it still worked alongside the toolbars.
		guard otherGestureRecognizer === pageViewController.scrollViewInsidePageControl?.panGestureRecognizer else {
			return true
		}
		return gestureRecognizer.location(in: nil).x > 40
    }

}

// MARK: Private

private extension ArticleViewController {

	func presentFindNavigator() {
		currentWebViewController?.findInteraction?.presentFindNavigator(showingReplace: false)
	}

	func createWebViewController(_ article: Article?) -> WebViewController {
		let controller = WebViewController()
		controller.coordinator = coordinator
		controller.delegate = self
		controller.setArticle(article)
		return controller
	}

	static func areSameItems(_ items: [UIBarButtonItem]?, _ otherItems: [UIBarButtonItem]?) -> Bool {
		let items = items ?? []
		let otherItems = otherItems ?? []
		return items.count == otherItems.count && zip(items, otherItems).allSatisfy { $0 === $1 }
	}

	var hasVerticalBar: Bool {
		#if compiler(>=6.4.2)
		if #available(iOS 27.1, *) {
			return traitCollection.verticalBarEdge != .unspecified
		}
		#endif
		return false
	}

	func syncArticleExtractorButtonState() {
		articleExtractorButton.buttonState = currentWebViewController?.articleExtractorButtonState ?? .off
	}

	// MARK: Open in Browser (Wireloom)

	func makeOpenInBrowserBarButtonItem() -> UIBarButtonItem {
		let item = UIBarButtonItem(image: Assets.Images.safari, style: .plain, target: self, action: #selector(openInBrowserFromToolbar(_:)))
		let title = NSLocalizedString("Open in Browser", comment: "Command")
		item.title = title
		item.accessibilityLabel = title
		#if compiler(>=6.4)
		// visibilityPriority is new in iOS 27.
		if #available(iOS 27, *) {
			item.visibilityPriority = .low
		}
		#endif
		return item
	}

	@objc func openInBrowserFromToolbar(_ sender: Any?) {
		coordinator.showBrowserForCurrentArticle()
	}

	// MARK: AI Summary (Wireloom)

	func makeSummarizeBarButtonItem() -> UIBarButtonItem {
		let image = UIImage(systemName: SummarySymbol.summarize)
		let item = UIBarButtonItem(image: image, style: .plain, target: self, action: #selector(summarizeFromToolbar(_:)))
		item.title = StorySummaryStrings.summarizeArticleTitle
		item.accessibilityLabel = StorySummaryStrings.summarizeArticleTitle
		// A long press offers both summaries by name.
		let menuElement = UIDeferredMenuElement.uncached { [weak self] completion in
			completion(self?.summarizeMenuActions() ?? [])
		}
		item.menu = UIMenu(children: [menuElement])
		#if compiler(>=6.4)
		// visibilityPriority is new in iOS 27.
		if #available(iOS 27, *) {
			item.visibilityPriority = .standard
		}
		#endif
		return item
	}

	/// Summarize Article and, when the article’s story has two or more sources, Summarize Story.
	func summarizeMenuActions() -> [UIMenuElement] {
		let controller = StorySummaryController.shared
		guard let article, controller.isEnabled, controller.canSummarize(article) else {
			return []
		}
		var actions = [UIMenuElement]()
		actions.append(UIAction(title: StorySummaryStrings.summarizeArticleTitle) { [weak self] _ in
			self?.summarize(.article)
		})
		if let story = controller.summarizableStory(for: article) {
			let storyAction = UIAction(title: StorySummaryStrings.summarizeStoryTitle) { [weak self] _ in
				self?.summarize(.story)
			}
			storyAction.subtitle = CoverageSummary.sourceCountText(story.sourceCount)
			actions.append(storyAction)
		}
		return actions
	}

	/// Puts the bottom bar's buttons in the bar: Read, Star, Reader View, Summarize, Open in Browser, Share.
	/// The Summarize button goes directly after Reader View, or is left out while summaries are Disabled.
	///
	/// On iOS 26 no space item stands between two buttons, so the system gives them one shared glass
	/// background; `updateToolbarButtonWidths` spreads them. Before iOS 26 flexible spaces spread them.
	/// The bar is only reassigned when its items differ.
	/// <https://github.com/Ranchero-Software/NetNewsWire/issues/5595>
	func installToolbarItems() {
		var items = toolbarItemsWithoutSummarize ?? []
		let isEnabled = StorySummaryController.shared.isEnabled
		if isEnabled, let extractorIndex = items.firstIndex(where: { $0 === articleExtractorBarButtonItem }) {
			if #available(iOS 26, *) {
				items.insert(summarizeBarButtonItem, at: extractorIndex + 1)
			} else {
				items.insert(contentsOf: [UIBarButtonItem.flexibleSpace(), summarizeBarButtonItem], at: extractorIndex + 1)
			}
		}
		isSummarizeButtonInBar = isEnabled

		if #available(iOS 26, *) {
			items = [leadingToolbarSpace] + items + [trailingToolbarSpace]
		}
		if !Self.areSameItems(toolbarItems, items) {
			toolbarItems = items
		}
		updateToolbarButtonWidths()
	}

	/// On iOS 26, gives every button of the bottom bar the same width, an equal share of the bar, so
	/// the one glass group reaches across the bar with its buttons evenly spread. The flexible spaces
	/// at the two ends then have nothing left to take up. A vertical bar keeps the system's own sizes.
	func updateToolbarButtonWidths() {
		guard #available(iOS 26, *), isViewLoaded else {
			return
		}
		let buttonItems = (toolbarItems ?? []).filter { $0 !== leadingToolbarSpace && $0 !== trailingToolbarSpace }
		guard !buttonItems.isEmpty else {
			return
		}
		var buttonWidth: CGFloat = 0.0
		if !hasVerticalBar {
			let sideInsets = view.safeAreaInsets.left + view.safeAreaInsets.right + (Self.toolbarSideMargin * 2.0)
			// On a wide screen the row is as wide as the lists’ column, and the end spaces centre it.
			let availableWidth = min(view.bounds.width - sideInsets, ListColumnLayout.maximumWidth)
			buttonWidth = max(Self.minimumToolbarButtonWidth, (availableWidth / CGFloat(buttonItems.count)).rounded(.down))
		}
		for item in buttonItems where item.width != buttonWidth {
			item.width = buttonWidth
		}
		// Reader View is a custom view, which the bar sizes by its own constraints.
		articleExtractorButton.barWidth = buttonWidth > 0.0 ? buttonWidth : ArticleExtractorButton.standardWidth
	}

	/// The Summarize button’s state: plain, working, or tinted when a summary exists for the article or its story.
	func updateSummarizeButton() {
		guard isViewLoaded else {
			return
		}
		let controller = StorySummaryController.shared
		if controller.isEnabled != isSummarizeButtonInBar {
			installToolbarItems()
		}
		guard controller.isEnabled else {
			summaryPanelPresenter.dismiss()
			return
		}

		let item = summarizeBarButtonItem
		guard let article else {
			item.isEnabled = false
			item.tintColor = nil
			item.accessibilityValue = nil
			setSummarizeSymbolAnimating(false)
			return
		}

		item.isEnabled = controller.canSummarize(article)
		let scope = controller.scopeForToolbarPress(article: article, isShownFromStoryList: coordinator?.isArticleShownFromStoryList ?? false)
		item.title = StorySummaryStrings.toolbarTitle(for: scope)
		item.accessibilityLabel = StorySummaryStrings.toolbarTitle(for: scope)

		let isWorking = controller.isWorking(for: article)
		let hasSummary = controller.hasStoredSummary(for: article)
		item.tintColor = hasSummary ? Assets.Colors.primaryAccent : nil
		if isWorking {
			item.accessibilityValue = StorySummaryStrings.summarizingAccessibilityValue
		} else {
			item.accessibilityValue = hasSummary ? StorySummaryStrings.summaryAvailableAccessibilityValue : nil
		}

		setSummarizeSymbolAnimating(isWorking)
		wasSummaryWorking = isWorking
	}

	/// The working effect on the Summarize symbol. Static with Reduce Motion.
	func setSummarizeSymbolAnimating(_ isAnimating: Bool) {
		let shouldAnimate = isAnimating && !UIAccessibility.isReduceMotionEnabled
		guard shouldAnimate != isSummarizeSymbolAnimating else {
			return
		}
		// UIBarButtonItem has no symbol effects on iOS 18, so the symbol stays still; the accessibility value says "Summarizing".
		isSummarizeSymbolAnimating = shouldAnimate
	}

	func showSummaryPanel(for article: Article, scope: SummaryScope) {
		summaryPanelPresenter.coordinator = coordinator
		let barButtonItem = isSummarizeButtonInBar ? summarizeBarButtonItem : nil
		summaryPanelPresenter.show(article: article, scope: scope, from: barButtonItem, in: self)
	}

}

// MARK: - Coverage Gaps (Wireloom)

extension ArticleViewController {

	/// Wireloom: the Summarize button when it is in the bar, where a Coverage Gap popover is
	/// anchored when the page gives no link rectangle (Coverage Gaps design 8.4).
	var shownSummarizeBarButtonItem: UIBarButtonItem? {
		isSummarizeButtonInBar ? summarizeBarButtonItem : nil
	}
}
