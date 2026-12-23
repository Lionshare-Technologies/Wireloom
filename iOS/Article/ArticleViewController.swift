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

	private var defaultControls: [UIBarButtonItem]?

	private var pageViewController: UIPageViewController!
	private var isPageTransitionInProgress = false
	private var pendingSetViewController: WebViewController?

	private var currentWebViewController: WebViewController? {
		return pageViewController?.viewControllers?.first as? WebViewController
	}

	// Wireloom: the bottom bar is one bar button item whose custom view is a row of equal buttons:
	// Read/Unread, Star, Reader View, Summarize (absent while summaries are Disabled), Open in Browser, Share.
	// The row lays its buttons out itself (see The article's bars in Technotes/iOSNavigation.md).
	private let toolbarButtonRow: UIStackView = {
		let stackView = UIStackView()
		stackView.axis = .horizontal
		stackView.distribution = .fillEqually
		stackView.alignment = .fill
		stackView.spacing = 0.0
		stackView.translatesAutoresizingMaskIntoConstraints = false
		return stackView
	}()
	private lazy var toolbarButtonRowItem = UIBarButtonItem(customView: toolbarButtonRow)
	private lazy var toolbarButtonRowWidthConstraint: NSLayoutConstraint = makeToolbarButtonRowWidthConstraint()
	private lazy var readButton: UIButton = makeToolbarButton(image: Assets.Images.circleClosed, title: NSLocalizedString("Mark as Read", comment: "Command"), action: #selector(toggleRead(_:)))
	/// Wireloom: Star, or Save while the article was opened from Stories or Coverage Gaps and is in a story
	/// (see ArticleViewController+Save.swift).
	lazy var starButton: UIButton = makeToolbarButton(image: Assets.Images.starOpen, title: NSLocalizedString("Star", comment: "Star"), action: #selector(toggleStarOrSave(_:)))
	private let articleExtractorButton = ArticleExtractorButton(type: .system)
	private lazy var summarizeButton: UIButton = makeSummarizeButton()
	private lazy var openInBrowserButton: UIButton = makeToolbarButton(image: Assets.Images.safari, title: NSLocalizedString("Open in Browser", comment: "Command"), action: #selector(openInBrowserFromToolbar(_:)))
	private lazy var shareButton: UIButton = makeToolbarButton(image: UIImage(systemName: "square.and.arrow.up"), title: NSLocalizedString("Share", comment: "Share button"), action: #selector(showActivityDialog(_:)))
	// Wireloom: the AI Summary panel the Summarize button opens.
	private let summaryPanelPresenter = SummaryPanelPresenter()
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
	/// Wireloom: the message shown above the bottom bar after saving a story with the Save button.
	weak var storySavedMessageView: StorySavedMessageView?

	/// Wireloom: the bottom bar's row of buttons keeps this much clear at each side, beyond the safe area.
	/// The system draws its glass around the row with padding of its own, which has to fit in this
	/// margin too. Make it smaller for a wider bar, larger if the glass reaches the screen's edges.
	private static let toolbarButtonRowSideMargin: CGFloat = 36.0
	private static let toolbarButtonRowHeight: CGFloat = 44.0
	/// No button of the row gets narrower than this, whatever the margin.
	private static let minimumToolbarButtonWidth: CGFloat = 44.0
	/// The size and weight of the row's symbols, to match the top bar's buttons.
	private static let toolbarSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17.0, weight: .medium, scale: .large)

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
				// Wireloom: the Story saved message belongs to the previous article, and the story
				// of the new one has been opened.
				savedStoryArticleDidChange()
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
		NotificationCenter.default.addObserver(self, selector: #selector(handleSavedStoriesDidChange(_:)), name: .SavedStoriesDidChange, object: nil)

		let appearance = UINavigationBarAppearance()
		appearance.configureWithDefaultBackground()
		navigationItem.standardAppearance = appearance
		navigationItem.scrollEdgeAppearance = appearance
		navigationItem.compactAppearance = appearance

		configureSourceMenu()

		configureArticleExtractorButton()
		toolbarButtonRow.addInteraction(UILargeContentViewerInteraction())
		NSLayoutConstraint.activate([
			toolbarButtonRowWidthConstraint,
			toolbarButtonRow.heightAnchor.constraint(equalToConstant: Self.toolbarButtonRowHeight)
		])
		installToolbarButtons()
		// Wireloom: the flexible spaces centre the row, wherever the bar would put a lone item.
		toolbarItems = [UIBarButtonItem.flexibleSpace(), toolbarButtonRowItem, UIBarButtonItem.flexibleSpace()]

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

	override func viewWillDisappear(_ animated: Bool) {
		super.viewWillDisappear(animated)
		// Wireloom: the Story saved message goes with the cover.
		storySavedMessageView?.dismiss()
	}

	override func viewSafeAreaInsetsDidChange() {
		// This will animate if the show/hide bars animation is happening.
		view.layoutIfNeeded()
	}

	override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
		super.viewWillTransition(to: size, with: coordinator)
		coordinator.animate(alongsideTransition: nil) { [weak self] _ in
			self?.refreshBarEdgeEffects()
		}
	}

	/// Wireloom: the fades under the top and bottom bars (the iOS 26 scroll edge effects) are drawn by the
	/// page view controller's own horizontal scroll view; the article's web view draws none. After a rotation
	/// they kept the width they had before it. Once the article has its new size they are hidden and shown
	/// again, so the system lays them out for it.
	private func refreshBarEdgeEffects() {
		guard #available(iOS 26, *), let pagingScrollView = pageViewController?.view.subviews.lazy.compactMap({ $0 as? UIScrollView }).first else {
			return
		}
		let wasTopHidden = pagingScrollView.topEdgeEffect.isHidden
		let wasBottomHidden = pagingScrollView.bottomEdgeEffect.isHidden
		pagingScrollView.topEdgeEffect.isHidden = true
		pagingScrollView.bottomEdgeEffect.isHidden = true
		pagingScrollView.setNeedsLayout()
		DispatchQueue.main.async {
			pagingScrollView.topEdgeEffect.isHidden = wasTopHidden
			pagingScrollView.bottomEdgeEffect.isHidden = wasBottomHidden
		}
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		// Wireloom: the bottom bar's row of buttons spreads across the width the article now has.
		updateToolbarButtonRowWidth()
		updateSourceMenuWidth()
		// Wireloom: a panel's popover stays inside the window when it rotates or is resized.
		let windowHeight = view.window?.bounds.height
		summaryPanelPresenter.updatePopoverHeight(forWindowHeight: windowHeight)
		coverageGapPanelPresenter.updatePopoverHeight(forWindowHeight: windowHeight)
	}

	func updateUI() {
		// Wireloom: the coordinator can set the article before the cover is presented and its outlets exist.
		// viewDidLoad calls this again.
		guard isViewLoaded else {
			return
		}

		updateSourceMenu()
		// Wireloom: Star or Save, for the article now showing.
		updateStarOrSaveButton()

		guard let article = article else {
			articleExtractorButton.isEnabled = false
			prevArticleBarButtonItem.isEnabled = false
			nextArticleBarButtonItem.isEnabled = false
			readButton.isEnabled = false
			starButton.isEnabled = false
			shareButton.isEnabled = false
			openInBrowserButton.isEnabled = false
			updateSummarizeButton()
			return
		}

		prevArticleBarButtonItem.isEnabled = coordinator.isPrevArticleAvailable
		nextArticleBarButtonItem.isEnabled = coordinator.isNextArticleAvailable
		readButton.isEnabled = true
		starButton.isEnabled = true

		let permalinkPresent = article.preferredLink != nil
		articleExtractorButton.isEnabled = permalinkPresent
		shareButton.isEnabled = permalinkPresent
		openInBrowserButton.isEnabled = permalinkPresent

		if article.status.read {
			setToolbarImage(Assets.Images.circleOpen, on: readButton)
			readButton.isEnabled = article.isAvailableToMarkUnread
			readButton.accessibilityLabel = NSLocalizedString("Mark Article Unread", comment: "Mark Article Unread")
			readButton.largeContentTitle = NSLocalizedString("Mark as Unread", comment: "Command")
		} else {
			setToolbarImage(Assets.Images.circleClosed, on: readButton)
			readButton.isEnabled = true
			readButton.accessibilityLabel = NSLocalizedString("Selected - Mark Article Unread", comment: "Selected - Mark Article Unread")
			readButton.largeContentTitle = NSLocalizedString("Mark as Read", comment: "Command")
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
		// Wireloom: and the article may have joined or left a story.
		updateStarOrSaveButton()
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
		currentWebViewController?.showActivityDialog(popoverSourceItem: shareButton)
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

	func syncArticleExtractorButtonState() {
		articleExtractorButton.buttonState = currentWebViewController?.articleExtractorButtonState ?? .off
	}

	// MARK: Open in Browser (Wireloom)

	@objc func openInBrowserFromToolbar(_ sender: Any?) {
		coordinator.showBrowserForCurrentArticle()
	}

	// MARK: AI Summary (Wireloom)

	func makeSummarizeButton() -> UIButton {
		let button = makeToolbarButton(image: UIImage(systemName: SummarySymbol.summarize), title: StorySummaryStrings.summarizeArticleTitle, action: #selector(summarizeFromToolbar(_:)))
		// A long press offers both summaries by name.
		let menuElement = UIDeferredMenuElement.uncached { [weak self] completion in
			completion(self?.summarizeMenuActions() ?? [])
		}
		button.menu = UIMenu(children: [menuElement])
		return button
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

	// MARK: Bottom Bar (Wireloom)

	/// A button of the bottom bar's row. It fills its slot of the row, so the whole slot is its tap target.
	/// `title` is its accessibility label and its name in the large content viewer.
	func makeToolbarButton(image: UIImage?, title: String, action: Selector) -> UIButton {
		var configuration = UIButton.Configuration.plain()
		configuration.image = image
		configuration.preferredSymbolConfigurationForImage = Self.toolbarSymbolConfiguration
		configuration.contentInsets = .zero
		let button = UIButton(configuration: configuration)
		button.tintColor = Self.toolbarButtonTintColor
		button.addTarget(self, action: action, for: .touchUpInside)
		button.accessibilityLabel = title
		// A bar button item gets the large content viewer and the pointer's hover from the bar. A custom view doesn't.
		button.showsLargeContentViewer = true
		button.scalesLargeContentImage = true
		button.largeContentTitle = title
		button.largeContentImage = image
		button.isPointerInteractionEnabled = true
		return button
	}

	/// Reader View is a button with its own states. It goes in the row as it is.
	func configureArticleExtractorButton() {
		articleExtractorButton.setImage(Assets.Images.articleExtractorOff, for: .normal)
		articleExtractorButton.setPreferredSymbolConfiguration(Self.toolbarSymbolConfiguration, forImageIn: .normal)
		articleExtractorButton.tintColor = Self.toolbarButtonTintColor
		articleExtractorButton.addTarget(self, action: #selector(toggleArticleExtractor(_:)), for: .touchUpInside)
		articleExtractorButton.showsLargeContentViewer = true
		articleExtractorButton.scalesLargeContentImage = true
		articleExtractorButton.largeContentTitle = NSLocalizedString("Reader View", comment: "Reader View")
		articleExtractorButton.largeContentImage = Assets.Images.articleExtractorOff
		articleExtractorButton.isPointerInteractionEnabled = true
	}

	/// Below required, so nothing is unsatisfiable while the bar offers the row less than it asks for.
	func makeToolbarButtonRowWidthConstraint() -> NSLayoutConstraint {
		let constraint = toolbarButtonRow.widthAnchor.constraint(equalToConstant: Self.minimumToolbarButtonWidth)
		constraint.priority = UILayoutPriority(999)
		return constraint
	}

	/// Puts the bottom bar's buttons in the row: Read, Star, Reader View, Summarize, Open in Browser, Share.
	/// The Summarize button goes directly after Reader View, or is left out while summaries are Disabled.
	/// The row gives its buttons equal widths, however many there are, and only changes when they differ.
	func installToolbarButtons() {
		let isEnabled = StorySummaryController.shared.isEnabled
		var buttons: [UIView] = [readButton, starButton, articleExtractorButton]
		if isEnabled {
			buttons.append(summarizeButton)
		}
		buttons.append(contentsOf: [openInBrowserButton, shareButton])
		isSummarizeButtonInBar = isEnabled

		let currentButtons = toolbarButtonRow.arrangedSubviews
		let isUnchanged = currentButtons.count == buttons.count && zip(currentButtons, buttons).allSatisfy { $0 === $1 }
		if !isUnchanged {
			for button in currentButtons {
				toolbarButtonRow.removeArrangedSubview(button)
				button.removeFromSuperview()
			}
			for button in buttons {
				toolbarButtonRow.addArrangedSubview(button)
			}
		}
		updateToolbarButtonRowWidth()
	}

	/// The row's width: the view's width less the safe area and a margin at each side, and no more
	/// than `ListColumnLayout.barMaximumWidth`. The system ignored a width set on each bar button
	/// item, so the row is one item's custom view and this one constraint is the only size the bar is given.
	func updateToolbarButtonRowWidth() {
		guard isViewLoaded else {
			return
		}
		let sideInsets = view.safeAreaInsets.left + view.safeAreaInsets.right + (Self.toolbarButtonRowSideMargin * 2.0)
		let availableWidth = min(view.bounds.width - sideInsets, ListColumnLayout.barMaximumWidth)
		let minimumWidth = CGFloat(toolbarButtonRow.arrangedSubviews.count) * Self.minimumToolbarButtonWidth
		let width = max(availableWidth, minimumWidth).rounded(.down)
		if toolbarButtonRowWidthConstraint.constant != width {
			toolbarButtonRowWidthConstraint.constant = width
		}
	}

	/// The Summarize button’s state: plain, working, or tinted when a summary exists for the article or its story.
	func updateSummarizeButton() {
		guard isViewLoaded else {
			return
		}
		let controller = StorySummaryController.shared
		if controller.isEnabled != isSummarizeButtonInBar {
			installToolbarButtons()
		}
		guard controller.isEnabled else {
			summaryPanelPresenter.dismiss()
			return
		}

		let button = summarizeButton
		guard let article else {
			button.isEnabled = false
			button.tintColor = Self.toolbarButtonTintColor
			button.accessibilityValue = nil
			setSummarizeSymbolAnimating(false)
			return
		}

		button.isEnabled = controller.canSummarize(article)
		let scope = controller.scopeForToolbarPress(article: article, isShownFromStoryList: coordinator?.isArticleShownFromStoryList ?? false)
		button.largeContentTitle = StorySummaryStrings.toolbarTitle(for: scope)
		button.accessibilityLabel = StorySummaryStrings.toolbarTitle(for: scope)

		let isWorking = controller.isWorking(for: article)
		let hasSummary = controller.hasStoredSummary(for: article)
		button.tintColor = hasSummary ? Assets.Colors.primaryAccent : Self.toolbarButtonTintColor
		if isWorking {
			button.accessibilityValue = StorySummaryStrings.summarizingAccessibilityValue
		} else {
			button.accessibilityValue = hasSummary ? StorySummaryStrings.summaryAvailableAccessibilityValue : nil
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
		// The symbol stays still; the accessibility value says "Summarizing".
		isSummarizeSymbolAnimating = shouldAnimate
	}

	func showSummaryPanel(for article: Article, scope: SummaryScope) {
		summaryPanelPresenter.coordinator = coordinator
		summaryPanelPresenter.show(article: article, scope: scope, from: shownSummarizeButton, in: self)
	}

}

// MARK: - Coverage Gaps (Wireloom)

extension ArticleViewController {

	/// Wireloom: the Summarize button when it is in the bar, where a Coverage Gap popover is
	/// anchored when the page gives no link rectangle (Coverage Gaps design 8.4).
	var shownSummarizeButton: UIButton? {
		isSummarizeButtonInBar ? summarizeButton : nil
	}
}

// MARK: - Bottom Bar, for the extensions in other files (Wireloom)

extension ArticleViewController {

	/// The colour of the bottom bar's buttons: the label colour in the glass bar of iOS 26, where
	/// bar buttons are not tinted, and the app's accent colour before.
	static var toolbarButtonTintColor: UIColor {
		if #unavailable(iOS 26) {
			return Assets.Colors.primaryAccent
		}
		return .label
	}

	/// The bottom bar's row of buttons, above which the Story saved message is shown.
	var toolbarButtonRowView: UIView {
		toolbarButtonRow
	}

	func setToolbarImage(_ image: UIImage?, on button: UIButton) {
		guard button.configuration?.image !== image else {
			return
		}
		button.configuration?.image = image
		button.largeContentImage = image
	}
}
