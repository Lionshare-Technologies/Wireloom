//
//  MainTimelineViewController+Reading.swift
//  Wireloom
//
//  The reading model in the Stories and Coverage Gaps lists
//  (Technotes/Wireloom12Design.md 1 and 3, Technotes/ReadingModel.md):
//
//  - Visits. The list tells `StoryListVisits` when a visit starts, and when
//    it is on screen, in an active app, scrolled to its top, or no longer.
//  - Rows. What a row shows of its story: opened, saved, updated, new, and
//    the “New since your last visit” line above the first story the reader
//    had already seen.
//  - The “N new stories” capsule under the navigation bar, when stories
//    arrived while the list is scrolled down. Tapping it scrolls to the top.
//  - The bell in the navigation bar, with a dot while a notification is
//    unseen.
//
//  Saving from a row is with the other row actions, in
//  MainTimelineViewController.swift.
//

import UIKit
import Articles
import StoryKit

/// What the rows of a story list show of the visit under way.
struct StoryRowVisitMarks: Equatable {
	var isCoverageGaps: Bool
	var newStoryIDs: Set<String>
	var boundaryStoryID: String?
}

extension MainTimelineViewController {

	/// How far under the navigation bar the first row's top may be for the list to count as at its top.
	private static let storyListTopTolerance: CGFloat = 12.0
	private static let newStoriesCapsuleTopMargin: CGFloat = 8.0
	private static let newStoriesCapsuleSideMargin: CGFloat = 16.0
	private static let newStoriesCapsuleFadeDuration: TimeInterval = 0.2

	// MARK: - Which list

	/// The story list the timeline shows now. Nil for every other list, and while searching.
	var storyListKind: StoryFeedKind? {
		guard let coordinator, !coordinator.isSearching else {
			return nil
		}
		return SmartFeedsController.shared.storyFeedKind(of: coordinator.timelineFeed)
	}

	/// True where the navigation bar has the bell and no Mark All as Read: the Stories and Coverage Gaps
	/// tabs' lists, and either list shown anywhere else.
	var showsStoryListBarItems: Bool {
		usesStoryListFilterMenu || isStoryList
	}

	// MARK: - Rows

	/// What the row of `article` shows of its story. Nil outside Stories and Coverage Gaps.
	func storyRowState(for article: Article) -> StoryRowState? {
		guard isStoryList else {
			return nil
		}
		var state = StoryRowState()
		guard let story = StoryCoordinator.shared.story(for: article) else {
			return state
		}
		state.isOpened = StoryCoordinator.shared.isOpened(story)
		let savedStories = SavedStories.shared
		state.isSaved = savedStories.isSaved(story)
		state.hasUpdate = state.isSaved && savedStories.hasUpdate(story)
		if let kind = storyListKind {
			state.isNew = StoryListVisits.shared.newStoryIDs(in: kind).contains(story.id)
			state.showsNewSinceLine = storyRowShowsNewSinceLine(article)
		}
		return state
	}

	/// True when the “New since your last visit” line goes above the row of `article`: its story is the first
	/// the reader had already seen. Not above the list's first row, where no new story would be above the line.
	func storyRowShowsNewSinceLine(_ article: Article) -> Bool {
		guard let kind = storyListKind, let boundaryStoryID = StoryListVisits.shared.boundaryStoryID(in: kind) else {
			return false
		}
		guard let story = StoryCoordinator.shared.story(for: article), story.id == boundaryStoryID else {
			return false
		}
		guard let firstArticle = coordinator?.articles.first else {
			return false
		}
		return firstArticle.articleID != article.articleID || firstArticle.accountID != article.accountID
	}

	/// The rows follow the visit: which stories are new, and where the line is.
	@objc func handleStoryListVisitsDidChange(_ notification: Notification) {
		guard isViewLoaded else {
			return
		}
		updateNewStoriesCapsule()
		var marks: StoryRowVisitMarks?
		if let kind = storyListKind {
			let visits = StoryListVisits.shared
			marks = StoryRowVisitMarks(isCoverageGaps: isCoverageGapsList, newStoryIDs: visits.newStoryIDs(in: kind), boundaryStoryID: visits.boundaryStoryID(in: kind))
		}
		guard marks != storyRowVisitMarks else {
			return
		}
		storyRowVisitMarks = marks
		queueReloadAvailableCells()
	}

	/// A story was saved or unsaved, its updates turned on or off, or its update seen.
	@objc func handleSavedStoriesDidChange(_ notification: Notification) {
		guard isViewLoaded, isStoryList else {
			return
		}
		queueReloadAvailableCells()
		// “No Saved Stories” may no longer be true, or be true now.
		updateCoverageGapsScreen()
	}

	// MARK: - Visits

	/// The list's screen appeared. A visit starts unless one is under way: coming back from the article
	/// cover, which is presented over the list, is the same visit.
	func storyListDidAppear() {
		if let kind = storyListKind, !isSameStoryList(storyListVisitKind, kind) {
			startStoryListVisit(kind)
		}
		updateStoryListVisit()
		updateNewStoriesCapsule()
		// The cover may still be on its way out when the list appears from under it.
		DispatchQueue.main.async { [weak self] in
			self?.updateStoryListVisit()
			self?.updateNewStoriesCapsule()
		}
	}

	/// The list's screen went away. Under the article cover, or anything else presented over the whole window,
	/// the visit goes on; when its tab is left, or the list is popped, the visit is over.
	func storyListDidDisappear() {
		var isCoveredInPlace = false
		if let navigationController, navigationController.topViewController === self {
			isCoveredInPlace = navigationController.tabBarController?.selectedViewController === navigationController
		}
		if !isCoveredInPlace {
			storyListVisitKind = nil
		}
		updateStoryListVisit()
		updateNewStoriesCapsule()
	}

	/// The timeline shows another list's articles, or the same list's again.
	func storyListContentsWereReplaced() {
		guard isViewLoaded else {
			return
		}
		if let kind = storyListKind {
			if view.window != nil, !isSameStoryList(storyListVisitKind, kind) {
				startStoryListVisit(kind)
			}
		} else {
			storyListVisitKind = nil
		}
		updateStoryListVisit()
		updateNewStoriesCapsule()
	}

	/// The app comes back with the list showing: a new visit, so the line is where the last one ended.
	func storyListWillEnterForeground() {
		guard isViewLoaded, view.window != nil, let kind = storyListKind, isSameStoryList(storyListVisitKind, kind) else {
			return
		}
		startStoryListVisit(kind)
		// The top is reported when the scene is active again (`sceneDidActivate`).
	}

	func storyListDidScroll() {
		guard storyListVisitKind != nil || storyListAtTopKind != nil else {
			return
		}
		updateStoryListVisit()
		updateNewStoriesCapsule()
	}

	/// The rows changed: stories arrived, or the filter changed.
	func storyListContentsDidChange() {
		guard isViewLoaded, storyListVisitKind != nil || storyListAtTopKind != nil || newStoriesCapsule != nil else {
			return
		}
		updateStoryListVisit()
		updateNewStoriesCapsule()
	}

	/// Tells `StoryListVisits` whether the list is on screen, in an active app, scrolled to its top.
	/// Called whenever one of those may have changed; reports only a change.
	func updateStoryListVisit() {
		guard isViewLoaded else {
			return
		}
		let visits = StoryListVisits.shared
		var kindAtTop: StoryFeedKind?
		if let kind = storyListKind, isSameStoryList(storyListVisitKind, kind), isListShownToReader, isStoryListAtTop {
			kindAtTop = kind
		}
		guard !isSameStoryList(kindAtTop, storyListAtTopKind) else {
			return
		}
		if let previousKind = storyListAtTopKind {
			visits.listDidLeaveTop(previousKind)
		}
		storyListAtTopKind = kindAtTop
		if let kindAtTop {
			visits.listDidShowTop(kindAtTop)
		}
	}

	/// True while the first row's top is not under the navigation bar, give or take `storyListTopTolerance`:
	/// the content is scrolled to its top, or by no more than what is above the first row (the Filtered-by
	/// line, the Your Feeds by Lean card). The large title collapsing does not count as scrolling away.
	var isStoryListAtTop: Bool {
		guard isViewLoaded, let collectionView else {
			return false
		}
		// How far the content's top is above the top of the visible area.
		var scrolledDistance = collectionView.contentOffset.y + collectionView.adjustedContentInset.top
		if let navigationBar = navigationController?.navigationBar, navigationBar.window != nil, !navigationBar.isHidden {
			// The bar's bottom edge in the content's coordinates: the same while the list is still, and right
			// whether or not the content inset follows the large title as it collapses.
			let barBottom = collectionView.convert(CGPoint(x: 0.0, y: navigationBar.bounds.maxY), from: navigationBar).y
			scrolledDistance = min(scrolledDistance, barBottom)
		}
		var allowance = Self.storyListTopTolerance
		if collectionView.numberOfSections > 0, collectionView.numberOfItems(inSection: 0) > 0,
		   let firstRowFrame = collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame {
			allowance += max(0.0, firstRowFrame.minY)
		}
		return scrolledDistance <= allowance
	}

	// MARK: - New stories capsule

	/// Shows “N new stories” while stories have arrived since the list was last at its top, and hides it at
	/// the top, in search, and while the list has no rows (a locked or empty screen is in their place).
	func updateNewStoriesCapsule() {
		guard isViewLoaded else {
			return
		}
		var count = 0
		if let kind = storyListKind, isSameStoryList(storyListVisitKind, kind), storyListAtTopKind == nil, !(coordinator?.articles.isEmpty ?? true) {
			count = StoryListVisits.shared.pendingNewCount(in: kind)
			// Never at the top, also while the app is not active and the top is not reported.
			if count > 0 && isStoryListAtTop {
				count = 0
			}
		}
		guard count > 0 else {
			if let newStoriesCapsule {
				setNewStoriesCapsule(newStoriesCapsule, isShown: false)
			}
			return
		}
		let capsule = newStoriesCapsule ?? makeNewStoriesCapsule()
		let isNews = !capsule.isShown || capsule.count != count
		capsule.count = count
		setNewStoriesCapsule(capsule, isShown: true)
		if isNews && view.window != nil {
			UIAccessibility.post(notification: .announcement, argument: StoryReadingStrings.newStories(count))
		}
	}

	/// The capsule's tap: to the top, where the list's marker moves and the capsule goes.
	@objc func scrollStoryListToTop(_ sender: Any?) {
		guard let collectionView else {
			return
		}
		let topOffset = CGPoint(x: collectionView.contentOffset.x, y: -collectionView.adjustedContentInset.top)
		collectionView.setContentOffset(topOffset, animated: !UIAccessibility.isReduceMotionEnabled)
		updateStoryListVisit()
		updateNewStoriesCapsule()
	}

	// MARK: - Bell

	/// The bell as it is now: with its red dot while a notification is unseen.
	func updateNotificationsButton() {
		let unseenCount = StoryNotificationCenter.shared.unseenCount
		let hasUnseen = unseenCount > 0
		if hasUnseen {
			// The system's bell with a badge at its top right; multicolour makes the badge red and leaves the bell the bar's colour.
			let configuration = UIImage.SymbolConfiguration.preferringMulticolor()
			notificationsButton.image = UIImage(systemName: StoryReadingStrings.notificationsUnseenSymbolName, withConfiguration: configuration)
		} else {
			notificationsButton.image = UIImage(systemName: StoryReadingStrings.notificationsSymbolName)
		}
		// The title is not drawn beside the image; it names the button in the large content viewer.
		notificationsButton.title = StoryReadingStrings.notificationsTitle
		notificationsButton.accLabelText = StoryReadingStrings.notificationsTitle
		notificationsButton.accessibilityValue = hasUnseen ? StoryReadingStrings.unseenNotifications(unseenCount) : nil
	}

	@objc func showStoryNotifications(_ sender: Any?) {
		coordinator?.showNotifications()
	}

	@objc func handleStoryNotificationsDidChange(_ notification: Notification) {
		guard isViewLoaded, showsStoryListBarItems else {
			return
		}
		updateNotificationsButton()
	}
}

private extension MainTimelineViewController {

	/// True for the same list, or for none and none.
	func isSameStoryList(_ kind: StoryFeedKind?, _ otherKind: StoryFeedKind?) -> Bool {
		kind?.readingListID == otherKind?.readingListID
	}

	/// A visit to `kind` starts here: the line is fixed for it, and the top is reported afresh.
	func startStoryListVisit(_ kind: StoryFeedKind) {
		storyListVisitKind = kind
		storyListAtTopKind = nil
		StoryListVisits.shared.listDidAppear(kind)
	}

	/// The capsule floats over the list, centred, just under the navigation bar: the safe area's top is the
	/// bar's bottom, whatever the title's size.
	func makeNewStoriesCapsule() -> NewStoriesCapsuleButton {
		let capsule = NewStoriesCapsuleButton()
		capsule.translatesAutoresizingMaskIntoConstraints = false
		capsule.alpha = 0.0
		capsule.isHidden = true
		capsule.addTarget(self, action: #selector(scrollStoryListToTop(_:)), for: .primaryActionTriggered)
		view.addSubview(capsule)
		let safeArea = view.safeAreaLayoutGuide
		NSLayoutConstraint.activate([
			capsule.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
			capsule.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: Self.newStoriesCapsuleTopMargin),
			capsule.leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: Self.newStoriesCapsuleSideMargin)
		])
		newStoriesCapsule = capsule
		return capsule
	}

	/// Fades the capsule in or out. Hidden, it is out of VoiceOver's way.
	func setNewStoriesCapsule(_ capsule: NewStoriesCapsuleButton, isShown: Bool) {
		guard capsule.isShown != isShown else {
			return
		}
		capsule.isShown = isShown
		if isShown {
			capsule.isHidden = false
			view.bringSubviewToFront(capsule)
		}
		let changes = {
			capsule.alpha = isShown ? 1.0 : 0.0
		}
		let completion: (Bool) -> Void = { _ in
			if !capsule.isShown {
				capsule.isHidden = true
			}
		}
		guard view.window != nil else {
			changes()
			completion(true)
			return
		}
		UIView.animate(withDuration: Self.newStoriesCapsuleFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: changes, completion: completion)
	}
}
