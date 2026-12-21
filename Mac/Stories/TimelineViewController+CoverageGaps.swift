//
//  TimelineViewController+CoverageGaps.swift
//  Wireloom
//
//  What the article list does for Coverage Gaps (Technotes/CoverageGapsDesign.md
//  4.2, 6, 7.2 and 10.6):
//
//  - While Coverage Gaps is locked its list is empty, and the locked screen
//    is laid over the list's scroll view (in the standard and the column
//    layout), and removed when it unlocks. Unlocked and empty, the list
//    says so the same way.
//  - Stories uses the same overlay, decided here too so the two never
//    compete for it: a screen while the reader follows fewer than two
//    feeds, and "No Stories" when the list is empty (StoriesListScreen.swift).
//  - A list that is empty because of its filter says that instead of "No
//    Stories" or "No Coverage Gaps" (StoryFilterEmptyScreen.swift), with
//    Clear Filters; the locked screen and the fewer-than-two-feeds screen
//    come first, as on iPhone and iPad. The Filtered-by bar is decided here
//    too (TimelineViewController+StoryFilterBar.swift).
//  - A row that shows a badge, and every Coverage Gaps row, has Show
//    Coverage Gap in its contextual menu and as its VoiceOver custom action.
//

import AppKit
import SwiftUI
import Articles
import StoryKit

extension TimelineViewController {

	// MARK: - Locked and empty

	/// Lays the locked screen, "No Coverage Gaps", or one of the Stories list's two screens over the list, or takes it away.
	func updateCoverageGapsOverlay() {
		guard isViewLoaded, let scrollView = tableView.enclosingScrollView, let container = scrollView.superview else {
			return
		}
		updateStoryFilterBar(above: scrollView) // Before the tip, which sits under the bar.
		updateCoverageGapsTip(above: scrollView)
		let existingOverlay = container.subviews.first { $0.identifier == CoverageGapsOverlay.identifier } as? NSHostingView<CoverageGapsOverlay>
		guard let content = coverageGapsOverlayContent else {
			existingOverlay?.removeFromSuperview()
			return
		}
		let overlay = makeCoverageGapsOverlay(content: content)
		if let existingOverlay {
			if existingOverlay.rootView.content != content {
				existingOverlay.rootView = overlay
			}
			existingOverlay.frame = scrollView.frame
			return
		}
		let hostingView = NSHostingView(rootView: overlay)
		hostingView.identifier = CoverageGapsOverlay.identifier
		hostingView.frame = scrollView.frame
		hostingView.autoresizingMask = [.width, .height]
		container.addSubview(hostingView, positioned: .above, relativeTo: scrollView)
		coverageGapsOverlayView = hostingView
	}

	/// True when the Filtered-by bar belongs above the list: a filter option is on, and the list is
	/// not replaced by the locked screen or the fewer-than-two-feeds screen.
	var showsStoryFilterBar: Bool {
		guard !storyListFilter.isEmpty else {
			return false
		}
		switch coverageGapsOverlayContent {
		case .some(.locked), .some(.stories(.needsSources)):
			return false
		default:
			return true
		}
	}

	/// Takes the overlay and the tip away when the list leaves the window. They come back
	/// with `updateCoverageGapsOverlay()` when it returns.
	func removeCoverageGapsOverlayAndTip() {
		coverageGapsOverlayView?.removeFromSuperview()
		coverageGapsOverlayView = nil
		coverageGapsTipController.update(isShown: false, above: nil, dismiss: {})
		removeStoryFilterBar()
	}

	/// The one-time tip above the rows (design 10.6): while Coverage Gaps is unlocked and lists
	/// at least one row, until it is closed.
	func updateCoverageGapsTip(above scrollView: NSScrollView) {
		let isShown = CoverageGapsTip.isShown(isCoverageGapsList: isCoverageGapsList, rowCount: articles.count)
		coverageGapsTipController.update(isShown: isShown, above: scrollView) { [weak self] in
			CoverageGapsTip.isDismissed = true
			self?.updateCoverageGapsOverlay()
		}
	}

	// MARK: - Show Coverage Gap

	/// Show Coverage Gap in a row's contextual menu, present only when the row shows a badge or the gap line (design 7.2).
	func coverageGapMenuItem(_ article: Article) -> NSMenuItem? {
		guard rowShowsCoverageGap(article) else {
			return nil
		}
		let item = NSMenuItem(title: CoverageGapStrings.showCoverageGapTitle, action: #selector(showCoverageGapFromContextualMenu(_:)), keyEquivalent: "")
		item.representedObject = [article]
		item.target = self
		return item
	}

	@objc func showCoverageGapFromContextualMenu(_ sender: Any?) {
		guard let article = ((sender as? NSMenuItem)?.representedObject as? [Article])?.first else {
			return
		}
		showCoverageGap(for: article)
	}

	/// The same as the row's VoiceOver custom action (design 6 and 12).
	func coverageGapAccessibilityActions(for article: Article) -> [NSAccessibilityCustomAction]? {
		guard rowShowsCoverageGap(article) else {
			return nil
		}
		let action = NSAccessibilityCustomAction(name: CoverageGapStrings.showCoverageGapTitle) { [weak self] in
			self?.showCoverageGap(for: article)
			return true
		}
		return [action]
	}
}

private extension TimelineViewController {

	/// In Coverage Gaps every row with a gap, open or closed; elsewhere a row with an open gap,
	/// which is when it shows the badge. Nothing while Coverage Gaps is locked.
	func rowShowsCoverageGap(_ article: Article) -> Bool {
		let gapModel = CoverageGapModel.shared
		if isCoverageGapsList {
			return gapModel.gapSummary(for: article) != nil
		}
		return gapModel.hasOpenGap(for: article)
	}

	func showCoverageGap(for article: Article) {
		guard let mainWindowController = view.window?.windowController as? MainWindowController else {
			return
		}
		mainWindowController.showCoverageGap(for: article)
	}

	var coverageGapsOverlayContent: CoverageGapsOverlay.Content? {
		if isStoriesList {
			guard let state = StoriesListState.current(rowCount: articles.count) else {
				return nil
			}
			if state == .noStories, let filterEmptyKind = storyFilterEmptyKind(isCoverageGaps: false) {
				return .filterEmpty(filterEmptyKind)
			}
			return .stories(state)
		}
		guard isCoverageGapsList else {
			return nil
		}
		let gapModel = CoverageGapModel.shared
		if !gapModel.isUnlocked {
			return .locked(gapModel.feedMix)
		}
		guard articles.isEmpty else {
			return nil
		}
		if let filterEmptyKind = storyFilterEmptyKind(isCoverageGaps: true) {
			return .filterEmpty(filterEmptyKind)
		}
		return .empty
	}

	func makeCoverageGapsOverlay(content: CoverageGapsOverlay.Content) -> CoverageGapsOverlay {
		CoverageGapsOverlay(content: content, labelFeeds: { [weak self] in
			let mainWindowController = self?.view.window?.windowController as? MainWindowController
			mainWindowController?.showFeedLeanLabels()
		}, addFeed: {
			appDelegate.addFeed(nil)
		}, browseSources: {
			appDelegate.showBrowseSources(nil)
		}, chooseTopics: {
			TopicsPreferences.show(topicID: nil)
		}, clearFilters: { [weak self] in
			self?.clearStoryListFilter()
		})
	}
}

// MARK: - CoverageGapsOverlay

/// What is laid over the Coverage Gaps list: the locked screen, or "No Coverage Gaps".
/// Over the Stories list: the screen for fewer than two sources, or "No Stories".
struct CoverageGapsOverlay: View {

	enum Content: Hashable {
		case locked(CoverageGapFeedMix)
		case empty
		case stories(StoriesListState)
		/// The list is empty because of its filter.
		case filterEmpty(StoryFilterEmptyScreen.Kind)
	}

	static let identifier = NSUserInterfaceItemIdentifier("wireloomCoverageGapsOverlay")

	let content: Content
	let labelFeeds: () -> Void
	let addFeed: () -> Void
	let browseSources: () -> Void
	let chooseTopics: () -> Void
	let clearFilters: () -> Void

	var body: some View {
		ZStack {
			Color(nsColor: NSColor.controlBackgroundColor)
				.ignoresSafeArea()
			contentView
		}
	}

	@ViewBuilder private var contentView: some View {
		switch content {
		case .locked(let mix):
			FeedMixLockedScreen(mix: mix, labelFeeds: labelFeeds, addFeed: addFeed)
		case .empty:
			TimelineEmptyView(symbolName: CoverageGapStrings.badgeSymbolName, title: CoverageGapStrings.emptyTitle, message: CoverageGapStrings.emptyMessage)
		case .stories(.needsSources(let feedCount)):
			StoriesNeedSourcesScreen(feedCount: feedCount, browseSources: browseSources)
		case .stories(.noStories):
			TimelineEmptyView(symbolName: StoriesListStrings.symbolName, title: StoriesListStrings.emptyTitle, message: StoriesListStrings.emptyMessage)
		case .filterEmpty(let kind):
			StoryFilterEmptyScreen(kind: kind, chooseTopics: chooseTopics, clearFilters: clearFilters)
		}
	}
}

/// "No Coverage Gaps" (design 10.6) or "No Stories", centred.
private struct TimelineEmptyView: View {

	let symbolName: String
	let title: String
	let message: String

	var body: some View {
		VStack(spacing: 10.0) {
			Image(systemName: symbolName)
				.font(Font.system(size: FeedMixMetrics.symbolSize))
				.foregroundStyle(HierarchicalShapeStyle.tertiary)
				.accessibilityHidden(true)
			Text(verbatim: title)
				.font(FeedMixMetrics.titleFont)
				.accessibilityAddTraits(.isHeader)
			Text(verbatim: message)
				.font(FeedMixMetrics.bodyFont)
				.foregroundStyle(Color.secondary)
				.multilineTextAlignment(.center)
				.fixedSize(horizontal: false, vertical: true)
		}
		.padding(SummaryPanelMetrics.horizontalMargin)
		.frame(maxWidth: FeedMixMetrics.maximumWidth)
	}
}
