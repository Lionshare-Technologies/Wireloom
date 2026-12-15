//
//  StoriesListScreen.swift
//  Wireloom
//
//  What the Stories list shows in place of its rows:
//
//  - Following fewer than two feeds: a screen built like the Coverage Gaps
//    locked screen (FeedMixView.swift), with a symbol, a title, a paragraph,
//    how many sources the reader follows, and Browse Sources.
//  - Following two or more and no rows: "No Stories", shown the way each
//    platform shows "No Coverage Gaps".
//
//  Each platform's timeline decides when (see
//  MainTimelineViewController+CoverageGaps.swift and
//  TimelineViewController+CoverageGaps.swift).
//

import SwiftUI
import Account

/// Which screen replaces the Stories list, if any.
enum StoriesListState: Hashable {

	/// The reader follows fewer than two feeds: `feedCount` is 0 or 1.
	case needsSources(feedCount: Int)
	/// The reader follows enough feeds and the list has no rows.
	case noStories

	/// A story needs the same event from this many sources.
	static let minimumFeedCount = 2

	/// The screen for a Stories list with `rowCount` rows, or nil when it shows its rows.
	/// Feeds are counted across active accounts; folders are not counted.
	@MainActor static func current(rowCount: Int) -> StoriesListState? {
		let feedCount = AccountManager.shared.activeAccounts.reduce(0) { $0 + $1.flattenedFeeds().count }
		if feedCount < minimumFeedCount {
			return .needsSources(feedCount: feedCount)
		}
		return rowCount == 0 ? .noStories : nil
	}
}

/// The screen for fewer than two sources as it replaces the Stories list on
/// iPhone, iPad and Mac: scrolling, centred, its top at a third of the room
/// left over on large screens, the same as `FeedMixLockedScreen`.
struct StoriesNeedSourcesScreen: View {

	let feedCount: Int
	let browseSources: () -> Void

	@State private var contentHeight: CGFloat = 0.0

	var body: some View {
		GeometryReader { proxy in
			ScrollView {
				StoriesNeedSourcesView(feedCount: feedCount, browseSources: browseSources)
					.onGeometryChange(for: CGFloat.self) { geometry in
						geometry.size.height
					} action: { newHeight in
						contentHeight = newHeight
					}
					.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
					.padding(.top, topPadding(in: proxy.size.height))
					.padding(.bottom, SummaryPanelMetrics.bottomPadding)
					.frame(maxWidth: .infinity)
			}
		}
		.tint(SummaryPanelColors.accent)
	}

	private func topPadding(in height: CGFloat) -> CGFloat {
		let room = height - contentHeight
		return max(SummaryPanelMetrics.stateTopPadding, floor(room / 3.0))
	}
}

/// The header, the status sentence, then Browse Sources.
private struct StoriesNeedSourcesView: View {

	let feedCount: Int
	let browseSources: () -> Void

	var body: some View {
		VStack(alignment: .center, spacing: FeedMixMetrics.blockSpacing) {
			StoriesNeedSourcesHeader()
			statusText
			SummaryPrimaryButton(title: StoriesListStrings.browseSourcesTitle, action: browseSources)
		}
		.frame(maxWidth: FeedMixMetrics.maximumWidth)
	}

	private var statusText: some View {
		Text(verbatim: StoriesListStrings.needsSourcesStatus(feedCount: feedCount))
			.font(FeedMixMetrics.bodyFont)
			.foregroundStyle(Color.primary)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .center)
	}
}

/// The symbol, the title and the paragraph.
private struct StoriesNeedSourcesHeader: View {

	var body: some View {
		VStack(spacing: 12.0) {
			Image(systemName: StoriesListStrings.symbolName)
				.font(Font.system(size: FeedMixMetrics.symbolSize))
				.foregroundStyle(HierarchicalShapeStyle.tertiary)
				.accessibilityHidden(true)
			FeedMixTitle(text: StoriesListStrings.needsSourcesTitle, isCentered: true)
			FeedMixParagraph(text: StoriesListStrings.needsSourcesBody)
		}
	}
}
