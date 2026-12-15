//
//  FeedMixView.swift
//  Wireloom
//
//  The user's feeds by side (Technotes/CoverageGapsDesign.md 4.3–4.5 and
//  10.5), in two forms:
//
//  - Locked: the screen that replaces the Coverage Gaps list until 2 of the
//    3 sides each have 2 labelled feeds. Symbol, title, two paragraphs, the
//    Your Feeds chart, a status sentence, then Label Feeds… and Add Feed….
//  - Your Feeds by Side: the same chart once unlocked, with one sentence,
//    the note on what it counts, and Label Feeds….
//
//  The chart: a row each for Left, Center and Right with one dot per
//  labelled feed in its position's colour, dashed rings up to the 2 a side
//  needs, then a No label row of hollow grey rings.
//

import SwiftUI
import StoryKit

struct FeedMixView: View {

	enum Mode: Hashable {
		case locked
		case feedsBySide
	}

	let mode: Mode
	let mix: CoverageGapFeedMix
	let labelFeeds: () -> Void
	/// Add Feed…, on the locked screen only.
	let addFeed: (() -> Void)?

	var body: some View {
		VStack(alignment: alignment, spacing: FeedMixMetrics.blockSpacing) {
			if mode == .locked {
				FeedMixLockedHeader()
			} else {
				FeedMixTitle(text: CoverageGapStrings.yourFeedsBySideTitle, isCentered: false)
			}
			FeedMixChartCard(mix: mix)
			statusText
			if mode == .feedsBySide {
				SummaryFootnote(text: CoverageGapStrings.feedsBySideNote)
					.frame(maxWidth: .infinity, alignment: .leading)
			}
			FeedMixButtons(mode: mode, hasUnlabelledFeeds: mix.unlabelledCount > 0, labelFeeds: labelFeeds, addFeed: addFeed)
		}
		.frame(maxWidth: FeedMixMetrics.maximumWidth)
	}

	private var alignment: HorizontalAlignment {
		mode == .locked ? .center : .leading
	}

	private var statusText: some View {
		Text(verbatim: mode == .locked ? CoverageGapStrings.lockedStatus(for: mix) : CoverageGapStrings.feedsBySideSentence(for: mix))
			.font(FeedMixMetrics.bodyFont)
			.foregroundStyle(Color.primary)
			.multilineTextAlignment(mode == .locked ? .center : .leading)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: mode == .locked ? .center : .leading)
	}
}

/// Sizes and type of the locked screen (design 4.3).
enum FeedMixMetrics {

	#if os(macOS)
	static let maximumWidth: CGFloat = 420.0
	static var titleFont: Font {
		Font.title2.weight(.semibold)
	}
	#else
	static let maximumWidth: CGFloat = 440.0
	static var titleFont: Font {
		Font.title3.weight(.semibold)
	}
	#endif
	static let symbolSize: CGFloat = 44.0
	static let blockSpacing: CGFloat = 16.0
	static var bodyFont: Font {
		Font.subheadline
	}
	static let rowNameWidth: CGFloat = 76.0
	static let maximumRings = 12
}

// MARK: - Header

/// The symbol, the title and the two paragraphs.
private struct FeedMixLockedHeader: View {

	var body: some View {
		VStack(spacing: 12.0) {
			Image(systemName: CoverageGapStrings.badgeSymbolName)
				.font(Font.system(size: FeedMixMetrics.symbolSize))
				.foregroundStyle(HierarchicalShapeStyle.tertiary)
				.accessibilityHidden(true)
			FeedMixTitle(text: CoverageGapStrings.lockedTitle, isCentered: true)
			FeedMixParagraph(text: CoverageGapStrings.lockedBodyFirstParagraph)
			FeedMixParagraph(text: CoverageGapStrings.lockedBodySecondParagraph)
		}
	}
}

/// Also the title of the Stories list's screen for fewer than two sources (StoriesListScreen.swift).
struct FeedMixTitle: View {

	let text: String
	let isCentered: Bool

	var body: some View {
		Text(verbatim: text)
			.font(FeedMixMetrics.titleFont)
			.multilineTextAlignment(isCentered ? .center : .leading)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: isCentered ? .center : .leading)
			.accessibilityAddTraits(.isHeader)
	}
}

/// Also the paragraph of the Stories list's screen for fewer than two sources.
struct FeedMixParagraph: View {

	let text: String

	var body: some View {
		Text(verbatim: text)
			.font(FeedMixMetrics.bodyFont)
			.foregroundStyle(Color.secondary)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
	}
}

// MARK: - Buttons

/// Label Feeds… is prominent when there are unlabelled feeds; otherwise
/// both buttons are bordered, so nothing is pushed (design 4.3).
private struct FeedMixButtons: View {

	let mode: FeedMixView.Mode
	let hasUnlabelledFeeds: Bool
	let labelFeeds: () -> Void
	let addFeed: (() -> Void)?

	var body: some View {
		VStack(spacing: 10.0) {
			labelFeedsButton
			if mode == .locked, let addFeed {
				SummarySecondaryButton(title: CoverageGapStrings.addFeedTitle, action: addFeed)
			}
		}
	}

	@ViewBuilder private var labelFeedsButton: some View {
		if hasUnlabelledFeeds && mode == .locked {
			SummaryPrimaryButton(title: CoverageGapStrings.labelFeedsTitle, action: labelFeeds)
		} else {
			SummarySecondaryButton(title: CoverageGapStrings.labelFeedsTitle, action: labelFeeds)
		}
	}
}

// MARK: - Chart

/// The Your Feeds card: 16 point corners on the quaternary fill.
private struct FeedMixChartCard: View {

	let mix: CoverageGapFeedMix

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummarySectionHeader(title: CoverageGapStrings.yourFeedsChartTitle)
			FeedMixChart(mix: mix)
			if !mix.sidesBelowMinimum.isEmpty {
				dashedCaption
			}
		}
		.padding(SummaryPanelMetrics.cardPadding)
		.background {
			RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
	}

	private var dashedCaption: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			GapDot(style: .dashed, color: Color.secondary, size: 10.0)
			SummaryFootnote(text: CoverageGapStrings.dashedCirclesCaption)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

/// Left, Center, Right and No label, read by VoiceOver as one sentence.
private struct FeedMixChart: View {

	let mix: CoverageGapFeedMix

	var body: some View {
		VStack(alignment: .leading, spacing: GapChartMetrics.rowSpacing) {
			ForEach(CoverageGapSide.allCases, id: \.self) { side in
				FeedMixRow(name: side.name, countText: countText(mix.count(for: side.leanSide))) {
					FeedMixSideMarks(mix: mix, side: side, largestSide: largestSide)
				}
			}
			FeedMixRow(name: CoverageGapStrings.noLabelRowTitle, countText: countText(mix.unlabelledCount)) {
				FeedMixUnlabelledMarks(count: mix.unlabelledCount)
			}
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: CoverageGapStrings.feedsChartAccessibility(for: mix)))
	}

	private var largestSide: Int {
		CoverageGapSide.allCases.map { mix.count(for: $0.leanSide) }.max() ?? 0
	}

	private func countText(_ count: Int) -> String {
		count == 0 ? CoverageGapStrings.noneCountText : String(count)
	}
}

/// A row: the name, the marks, and the count at the trailing edge. At
/// accessibility text sizes the marks go under the name.
private struct FeedMixRow<Marks: View>: View {

	let name: String
	let countText: String
	@ViewBuilder let marks: () -> Marks

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		if dynamicTypeSize.isAccessibilitySize {
			VStack(alignment: .leading, spacing: 6.0) {
				HStack {
					nameText
					Spacer(minLength: 8.0)
					count
				}
				marks()
			}
		} else {
			HStack(alignment: .center, spacing: 8.0) {
				nameText
					.frame(minWidth: FeedMixMetrics.rowNameWidth, alignment: .leading)
				marks()
					.frame(maxWidth: .infinity, alignment: .leading)
				count
			}
		}
	}

	private var nameText: some View {
		Text(verbatim: name)
			.font(SummaryTextRole.sectionHeader.font)
			.foregroundStyle(Color.primary)
	}

	private var count: some View {
		Text(verbatim: countText)
			.font(SummaryTextRole.footnote.font.monospacedDigit())
			.foregroundStyle(Color.secondary)
	}
}

/// A side's labelled feeds, one dot each in its position's colour, then
/// dashed rings up to the 2 a side needs. More than 12: a bar.
private struct FeedMixSideMarks: View {

	let mix: CoverageGapFeedMix
	let side: CoverageGapSide
	let largestSide: Int

	var body: some View {
		if count > FeedMixMetrics.maximumRings {
			bar
		} else {
			HStack(spacing: GapChartMetrics.dotSpacing) {
				ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
					GapDot(style: dot.style, color: dot.color, isCenter: side == .center)
				}
			}
			.frame(height: GapChartMetrics.dotSize)
		}
	}

	private var count: Int {
		mix.count(for: side.leanSide)
	}

	private var dots: [GapChartDot] {
		var result = [GapChartDot]()
		for position in LeanScalePosition.allCases where position.side == side.coverageSide {
			let positionCount = mix.count(forPositionID: position.positionID)
			for _ in 0..<max(0, positionCount) {
				result.append(GapChartDot(style: .filled, color: SummaryPanelColors.lean(position)))
			}
		}
		// Feeds counted by side whose position is not known still get a dot in the side's colour.
		while result.count < count {
			result.append(GapChartDot(style: .filled, color: SummaryPanelColors.side(side.coverageSide)))
		}
		let needed = mix.feedsNeeded(on: side.leanSide)
		for _ in 0..<needed {
			result.append(GapChartDot(style: .dashed, color: Color.secondary))
		}
		return result
	}

	private var bar: some View {
		Capsule(style: .continuous)
			.fill(SummaryPanelColors.side(side.coverageSide))
			.frame(width: barWidth, height: GapChartMetrics.bulletHeight)
			.frame(height: GapChartMetrics.dotSize)
	}

	private var barWidth: CGFloat {
		guard largestSide > 0 else {
			return 0.0
		}
		return GapChartMetrics.bulletMaximumWidth * CGFloat(count) / CGFloat(largestSide)
	}
}

/// Hollow grey rings, one per unlabelled feed, up to 12, then "+9".
private struct FeedMixUnlabelledMarks: View {

	let count: Int

	var body: some View {
		HStack(spacing: GapChartMetrics.dotSpacing) {
			ForEach(0..<shownCount, id: \.self) { _ in
				GapDot(style: .unlabelled, color: Color.secondary)
			}
			if count > FeedMixMetrics.maximumRings {
				Text(verbatim: CoverageGapStrings.moreCountText(count - FeedMixMetrics.maximumRings))
					.font(SummaryTextRole.footnote.font.monospacedDigit())
					.foregroundStyle(Color.secondary)
			}
		}
		.frame(minHeight: GapChartMetrics.dotSize)
	}

	private var shownCount: Int {
		min(max(0, count), FeedMixMetrics.maximumRings)
	}
}

// MARK: - Screens

/// The locked screen as it replaces the Coverage Gaps list on iPhone, iPad
/// and Mac: scrolling, centred, its top at a third of the room left over
/// on large screens (design 4.3).
struct FeedMixLockedScreen: View {

	let mix: CoverageGapFeedMix
	let labelFeeds: () -> Void
	let addFeed: () -> Void

	@State private var contentHeight: CGFloat = 0.0

	var body: some View {
		GeometryReader { proxy in
			ScrollView {
				FeedMixView(mode: .locked, mix: mix, labelFeeds: labelFeeds, addFeed: addFeed)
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

/// Your Feeds by Side in a sheet or popover, with a close button.
struct FeedMixSheet: View {

	let mix: CoverageGapFeedMix
	let labelFeeds: () -> Void
	let close: () -> Void

	var body: some View {
		VStack(spacing: 0.0) {
			header
			ScrollView {
				FeedMixView(mode: .feedsBySide, mix: mix, labelFeeds: labelFeeds, addFeed: nil)
					.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
					.padding(.bottom, SummaryPanelMetrics.bottomPadding)
					.frame(maxWidth: .infinity)
			}
		}
		.tint(SummaryPanelColors.accent)
		#if os(macOS)
		.frame(width: SummaryPanelMetrics.popoverWidth, height: 420.0)
		.onExitCommand(perform: close)
		#endif
	}

	private var header: some View {
		HStack {
			Spacer()
			Button(action: close) {
				Image(systemName: "xmark")
			}
			.buttonStyle(.borderless)
			.keyboardShortcut(.cancelAction)
			.accessibilityLabel(Text(verbatim: StorySummaryStrings.closeTitle))
		}
		.padding(.horizontal, SummaryPanelMetrics.horizontalMargin)
		.frame(height: SummaryPanelMetrics.popoverHeaderHeight)
	}
}
