//
//  TimelineViewController+StoryFilterBar.swift
//  Wireloom
//
//  The Stories and Coverage Gaps list filter in the Mac's article list
//  (Technotes/Wireloom12Design.md 6):
//
//  - The filter as one value: Today, Followed Topics and Saved are
//    StorySettings; Hide Opened (`.unread`) is the list's hide-read state.
//  - The Filtered-by bar: 28 points high, above the list while an option is
//    on: "Filtered by Today and Saved" and Clear. It is put where the
//    Coverage Gaps tip is put, a sibling of the list's scroll view pinned to
//    the scroll view's top, and the scroll view's top content inset makes
//    room for it. `CoverageGapsTipController` owns that inset; the bar tells
//    it how high it is and the tip, when both show, sits under the bar.
//  - Which screen replaces an empty filtered list
//    (StoryFilterEmptyScreen.swift); TimelineViewController+CoverageGaps.swift
//    decides when.
//

import AppKit
import SwiftUI
import StoryKit

extension TimelineViewController {

	/// The options that are on for the story list showing. Empty in every other list.
	var storyListFilter: StoryListFilter {
		guard let kind = storyListKind, !showsSearchResults else {
			return []
		}
		var filter = kind.listFilter
		if isReadFiltered ?? false {
			filter.insert(.unread)
		}
		return filter
	}

	/// The screen for an empty story list whose filter has an option on; nil while no option is on.
	func storyFilterEmptyKind(isCoverageGaps: Bool) -> StoryFilterEmptyScreen.Kind? {
		let filter = storyListFilter
		guard !filter.isEmpty else {
			return nil
		}
		if filter.contains(.followedTopics) && TopicStore.shared.followedTopicIDs.isEmpty {
			return .noFollowedTopics
		}
		return .noMatches(filter: filter, isCoverageGaps: isCoverageGaps)
	}

	/// Shows the Filtered-by bar above `scrollView`, changes what it says, or takes it away.
	func updateStoryFilterBar(above scrollView: NSScrollView) {
		let filter = showsStoryFilterBar ? storyListFilter : []
		storyFilterBarController.update(filter: filter, above: scrollView) { [weak self] in
			self?.clearStoryListFilter()
		}
		coverageGapsTipController.setTopOffset(storyFilterBarController.height, for: scrollView)
	}

	func removeStoryFilterBar() {
		storyFilterBarController.remove()
		if isViewLoaded, let scrollView = tableView.enclosingScrollView {
			coverageGapsTipController.setTopOffset(0.0, for: scrollView)
		}
	}

	/// Clear, in the bar and on the screens for an empty filtered list.
	func clearStoryListFilter() {
		let mainWindowController = view.window?.windowController as? MainWindowController
		mainWindowController?.clearStoryListFilter(nil)
	}
}

// MARK: - StoryFilterBarController

@MainActor final class StoryFilterBarController {

	static let barHeight: CGFloat = 28.0

	private var barView: NSVisualEffectView?
	private var hostingView: NSHostingView<StoryFilterBarView>?
	private var filter = StoryListFilter()

	/// The room the bar takes above the list: 28 points while it shows.
	var height: CGFloat {
		barView == nil ? 0.0 : Self.barHeight
	}

	/// Shows the bar above `scrollView` for `filter`, or takes it away when no option is on.
	func update(filter: StoryListFilter, above scrollView: NSScrollView, clear: @escaping () -> Void) {
		guard !filter.isEmpty, let container = scrollView.superview else {
			remove()
			return
		}
		let rootView = StoryFilterBarView(filter: filter, clear: clear)
		// Rebuilt when it is no longer in the list's container, as the tip is.
		if let barView, let hostingView, barView.superview === container {
			if filter != self.filter {
				hostingView.rootView = rootView
				self.filter = filter
			}
			// Above the screen for an empty list, which is added after it.
			if container.subviews.last !== barView {
				container.addSubview(barView, positioned: .above, relativeTo: nil)
			}
			return
		}
		remove()

		let effectView = NSVisualEffectView()
		effectView.material = .headerView
		effectView.blendingMode = .withinWindow
		effectView.state = .followsWindowActiveState
		effectView.translatesAutoresizingMaskIntoConstraints = false
		effectView.setAccessibilityElement(false)

		let newHostingView = NSHostingView(rootView: rootView)
		newHostingView.sizingOptions = []
		newHostingView.translatesAutoresizingMaskIntoConstraints = false
		effectView.addSubview(newHostingView)

		let separator = NSBox()
		separator.boxType = .separator
		separator.translatesAutoresizingMaskIntoConstraints = false
		effectView.addSubview(separator)

		container.addSubview(effectView, positioned: .above, relativeTo: nil)
		NSLayoutConstraint.activate([
			effectView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
			effectView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
			effectView.topAnchor.constraint(equalTo: scrollView.safeAreaLayoutGuide.topAnchor),
			effectView.heightAnchor.constraint(equalToConstant: Self.barHeight),
			newHostingView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
			newHostingView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
			newHostingView.topAnchor.constraint(equalTo: effectView.topAnchor),
			newHostingView.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),
			separator.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
			separator.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
			separator.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),
			separator.heightAnchor.constraint(equalToConstant: 1.0)
		])
		barView = effectView
		hostingView = newHostingView
		self.filter = filter
	}

	func remove() {
		barView?.removeFromSuperview()
		barView = nil
		hostingView = nil
		filter = []
	}
}

// MARK: - StoryFilterBarView

/// "Filtered by Today and Saved", the options' names emphasised, and Clear at the trailing edge.
struct StoryFilterBarView: View {

	let filter: StoryListFilter
	let clear: () -> Void

	var body: some View {
		HStack(alignment: .center, spacing: 8.0) {
			Text(text)
				.font(Font.callout)
				.lineLimit(1)
				.truncationMode(.tail)
				.frame(maxWidth: .infinity, alignment: .leading)
			Button(action: clear) {
				Text(verbatim: StoryListFilterStrings.clearTitle)
					.font(Font.callout)
			}
			.buttonStyle(.link)
		}
		.padding(.leading, 16.0)
		.padding(.trailing, 12.0)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.accessibilityElement(children: .contain)
		.accessibilityLabel(Text(verbatim: MacStoryListStrings.filteredByBarAccessibilityLabel))
	}

	/// "Filtered by" and the joining words in the secondary colour, the options' names semibold in the primary.
	private var text: AttributedString {
		var result = AttributedString(StoryListFilterStrings.filteredBy(filter))
		result.swiftUI.foregroundColor = Color.secondary
		for name in StoryListFilterStrings.optionNames(filter) {
			guard let range = result.range(of: name) else {
				continue
			}
			result[range].swiftUI.foregroundColor = Color.primary
			result[range].swiftUI.font = Font.callout.weight(.semibold)
		}
		return result
	}
}
