//
//  StoryFilterEmptyScreen.swift
//  Wireloom
//
//  What the Stories and Coverage Gaps lists show in place of their rows
//  while a filter is on and nothing passes it
//  (Technotes/Wireloom11Design.md 4):
//
//  - Followed Topics is on and no topic is followed: "No Followed Topics",
//    with Choose Topics and, under it, Clear Filters.
//  - Saved is on and no story is saved: "No Saved Stories" and Clear
//    Filters (Technotes/Wireloom12Design.md 1).
//  - Otherwise: "No Stories Match" or "No Coverage Gaps Match", a sentence
//    naming the options that are on, and Clear Filters.
//
//  The timeline decides when (MainTimelineViewController+CoverageGaps.swift).
//

import SwiftUI
import StoryKit

struct StoryFilterEmptyScreen: View {

	enum Kind: Hashable {
		/// Followed Topics is on and the reader follows no topic.
		case noFollowedTopics
		/// Saved is on and the reader has saved no story.
		case noSavedStories
		/// The options in `filter` are on and no story passes them.
		case noMatches(filter: StoryListFilter, isCoverageGaps: Bool)
	}

	let kind: Kind
	/// Opens the Topics screen. Used by `noFollowedTopics` only.
	let chooseTopics: () -> Void
	let clearFilters: () -> Void

	@State private var contentHeight: CGFloat = 0.0

	var body: some View {
		GeometryReader { proxy in
			ScrollView {
				content
					.onGeometryChange(for: CGFloat.self) { geometry in
						geometry.size.height
					} action: { newHeight in
						contentHeight = newHeight
					}
					.padding(.horizontal, StoryFilterEmptyMetrics.horizontalMargin)
					.padding(.top, topPadding(in: proxy.size.height))
					.padding(.bottom, SummaryPanelMetrics.bottomPadding)
					.frame(maxWidth: .infinity)
			}
		}
		.tint(SummaryPanelColors.accent)
	}

	private var content: some View {
		VStack(alignment: .center, spacing: StoryFilterEmptyMetrics.spacing) {
			Image(systemName: symbolName)
				.font(Font.system(size: StoryFilterEmptyMetrics.symbolSize))
				.foregroundStyle(HierarchicalShapeStyle.tertiary)
				.padding(.bottom, StoryFilterEmptyMetrics.symbolBottomPadding)
				.accessibilityHidden(true)
			Text(verbatim: title)
				.font(Font.title2.weight(.bold))
				.foregroundStyle(Color.primary)
				.multilineTextAlignment(.center)
				.fixedSize(horizontal: false, vertical: true)
				.accessibilityAddTraits(.isHeader)
			Text(verbatim: message)
				.font(Font.subheadline)
				.foregroundStyle(Color.secondary)
				.multilineTextAlignment(.center)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.bottom, StoryFilterEmptyMetrics.messageBottomPadding)
			buttons
		}
		.frame(maxWidth: FeedMixMetrics.maximumWidth)
	}

	@ViewBuilder private var buttons: some View {
		switch kind {
		case .noFollowedTopics:
			SummaryPrimaryButton(title: StoryListFilterStrings.chooseTopicsTitle, action: chooseTopics)
			Button(action: clearFilters) {
				Text(verbatim: StoryListFilterStrings.clearFiltersTitle)
					.frame(maxWidth: .infinity, minHeight: StoryFilterEmptyMetrics.plainButtonHeight)
					.contentShape(Rectangle())
			}
			.buttonStyle(.borderless)
		case .noSavedStories, .noMatches:
			SummaryPrimaryButton(title: StoryListFilterStrings.clearFiltersTitle, action: clearFilters)
		}
	}

	private var symbolName: String {
		switch kind {
		case .noFollowedTopics:
			StoryListFilterStrings.followedTopicsSymbolName
		case .noSavedStories:
			StoryListFilterStrings.savedSymbolName
		case .noMatches:
			StoryListFilterStrings.filterSymbolName
		}
	}

	private var title: String {
		switch kind {
		case .noFollowedTopics:
			StoryListFilterStrings.noFollowedTopicsTitle
		case .noSavedStories:
			StoryListFilterStrings.noSavedStoriesTitle
		case .noMatches(_, let isCoverageGaps):
			isCoverageGaps ? StoryListFilterStrings.noCoverageGapsMatchTitle : StoryListFilterStrings.noStoriesMatchTitle
		}
	}

	private var message: String {
		switch kind {
		case .noFollowedTopics:
			StoryListFilterStrings.noFollowedTopicsMessage
		case .noSavedStories:
			StoryListFilterStrings.noSavedStoriesMessage
		case .noMatches(let filter, _):
			StoryListFilterStrings.noMatchesMessage(filter)
		}
	}

	/// The content's top at a third of the room left over, as the app's other screens of this kind.
	private func topPadding(in height: CGFloat) -> CGFloat {
		let room = height - contentHeight
		return max(SummaryPanelMetrics.stateTopPadding, floor(room / 3.0))
	}
}

private enum StoryFilterEmptyMetrics {
	static let symbolSize: CGFloat = 54.0
	static let spacing: CGFloat = 8.0
	static let symbolBottomPadding: CGFloat = 6.0
	static let messageBottomPadding: CGFloat = 12.0
	static let horizontalMargin: CGFloat = 36.0
	static let plainButtonHeight: CGFloat = 44.0
}
