//
//  GapSourcesChart.swift
//  Wireloom
//
//  Your Sources, Chart A of the Coverage Gap panel
//  (Technotes/CoverageGapsDesign.md 5.1): a row each for Left, Center and
//  Right, one dot per source you follow that was publishing at the time,
//  filled in its position's colour if it covered the story and a ring if
//  not, then "4 of 6". The gap side has a leading bar in its colour, and
//  the primary gap side a tick where coverage matching your mix would be.
//  With more than 12 sources on a side, each side is a bullet bar instead.
//
//  Drawn with plain shapes; VoiceOver reads the chart as one sentence.
//

import SwiftUI

/// Sizes of the Coverage Gaps charts (design 4.5, 5.1, 5.2).
enum GapChartMetrics {

	#if os(macOS)
	/// Dots are 10 points on Mac and 12 on iPhone and iPad.
	static let dotSize: CGFloat = 10.0
	static let sideNameWidth: CGFloat = 56.0
	static let bulletMaximumWidth: CGFloat = 170.0
	#else
	static let dotSize: CGFloat = 12.0
	static let sideNameWidth: CGFloat = 64.0
	static let bulletMaximumWidth: CGFloat = 150.0
	#endif
	static let dotSpacing: CGFloat = 5.0
	static let ringWidth: CGFloat = 1.5
	/// Center's light grey rings, and every ring with Increase Contrast (design 5.1, 12).
	static let strongRingWidth: CGFloat = 2.0
	static let dashLength: CGFloat = 2.0
	/// The expected tick: 2 × 18 points.
	static let tickWidth: CGFloat = 2.0
	static let tickHeight: CGFloat = 18.0
	static let bulletHeight: CGFloat = 6.0
	static let rowSpacing: CGFloat = 10.0
	/// Up to this many dots on a side; above, a bullet bar.
	static let maximumDots = 12
}

// MARK: - Dots

/// How a chart dot is drawn.
enum GapDotStyle: Hashable {
	/// A source that covered the story, or a labelled feed you follow.
	case filled
	/// A source that has not covered the story.
	case ring
	/// One of the 2 labelled feeds a side needs (design 4.5).
	case dashed
	/// A source with no lean label: a hollow grey ring.
	case unlabelled
}

/// A dot to draw: its style and colour.
struct GapChartDot {
	let style: GapDotStyle
	let color: Color
}

/// One dot of a chart. Decorative: the words beside it carry the meaning.
struct GapDot: View {

	let style: GapDotStyle
	let color: Color
	/// Center's light grey rings get the stronger stroke.
	var isCenter = false
	var size = GapChartMetrics.dotSize

	@Environment(\.colorSchemeContrast) private var contrast

	var body: some View {
		mark
			.frame(width: size, height: size)
			.accessibilityHidden(true)
	}

	@ViewBuilder private var mark: some View {
		switch style {
		case .filled:
			Circle()
				.fill(color)
		case .ring:
			Circle()
				.strokeBorder(color, lineWidth: ringWidth)
		case .dashed:
			Circle()
				.strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: ringWidth, dash: [GapChartMetrics.dashLength, GapChartMetrics.dashLength]))
		case .unlabelled:
			Circle()
				.strokeBorder(Color.secondary, lineWidth: ringWidth)
		}
	}

	private var ringWidth: CGFloat {
		contrast == .increased || isCenter ? GapChartMetrics.strongRingWidth : GapChartMetrics.ringWidth
	}
}

/// A dot's colour: its position's, or the side's when the position is not known.
@MainActor enum GapChartColors {

	static func color(for position: LeanScalePosition?, side: CoverageGapSide) -> Color {
		guard let position else {
			return SummaryPanelColors.side(side.coverageSide)
		}
		return SummaryPanelColors.lean(position)
	}
}

/// The expected tick: a 2 × 18 point bar in the secondary colour.
struct GapExpectedTick: View {

	var body: some View {
		RoundedRectangle(cornerRadius: GapChartMetrics.tickWidth / 2.0, style: .continuous)
			.fill(Color.secondary)
			.frame(width: GapChartMetrics.tickWidth, height: GapChartMetrics.tickHeight)
			.accessibilityHidden(true)
	}
}

/// The 3 point bar at the leading edge of a gap side's row, in its colour.
struct GapSideBar: View {

	let side: CoverageGapSide
	let isShown: Bool

	var body: some View {
		RoundedRectangle(cornerRadius: SummaryPanelMetrics.sideBarWidth / 2.0, style: .continuous)
			.fill(isShown ? SummaryPanelColors.side(side.coverageSide) : Color.clear)
			.frame(width: SummaryPanelMetrics.sideBarWidth, height: GapChartMetrics.tickHeight)
			.accessibilityHidden(true)
	}
}

// MARK: - Section

/// The Your Sources header, the chart, its captions and the Your Feeds by Side… link.
struct GapSourcesSection: View {

	let detail: CoverageGapDetail
	let showFeedsBySide: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: CoverageGapStrings.yourSourcesTitle)
			GapSourcesChart(detail: detail)
			captions
			feedsBySideLink
		}
	}

	@ViewBuilder private var captions: some View {
		if let expectedCaption = primarySide?.expectedCaption {
			HStack(alignment: .center, spacing: 8.0) {
				RoundedRectangle(cornerRadius: 1.0)
					.fill(Color.secondary)
					.frame(width: GapChartMetrics.tickWidth, height: 12.0)
					.accessibilityHidden(true)
				SummaryFootnote(text: expectedCaption)
			}
		}
		if let unlabelledNote = detail.unlabelledNote {
			SummaryFootnote(text: unlabelledNote)
		}
	}

	private var feedsBySideLink: some View {
		Button(action: showFeedsBySide) {
			Text(verbatim: CoverageGapStrings.yourFeedsBySideLinkTitle)
				.font(SummaryTextRole.sourceName.font)
		}
		.buttonStyle(.borderless)
		.foregroundStyle(SummaryPanelColors.accent)
	}

	private var primarySide: CoverageGapSideDetail? {
		detail.sides.first { $0.isPrimaryGapSide }
	}
}

// MARK: - Chart

/// The three rows, read by VoiceOver as one sentence.
struct GapSourcesChart: View {

	let detail: CoverageGapDetail

	var body: some View {
		VStack(alignment: .leading, spacing: GapChartMetrics.rowSpacing) {
			ForEach(detail.sides) { sideDetail in
				GapSourcesRow(sideDetail: sideDetail, usesBullets: usesBullets, largestSide: largestSide)
			}
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: detail.sourcesChartAccessibility))
	}

	/// With more than 12 sources on any side, every side is a bullet bar, so the rows compare.
	private var usesBullets: Bool {
		detail.sides.contains { $0.active > GapChartMetrics.maximumDots }
	}

	private var largestSide: Int {
		detail.sides.map(\.active).max() ?? 0
	}
}

/// One side: the bar for a gap side, its name, its marks and "4 of 6".
/// At accessibility text sizes the marks go under the name.
private struct GapSourcesRow: View {

	let sideDetail: CoverageGapSideDetail
	let usesBullets: Bool
	let largestSide: Int

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		HStack(alignment: .center, spacing: 8.0) {
			GapSideBar(side: sideDetail.side, isShown: isGapSide)
			if dynamicTypeSize.isAccessibilitySize {
				stackedContent
			} else {
				inlineContent
			}
		}
	}

	private var isGapSide: Bool {
		sideDetail.isPrimaryGapSide || sideDetail.isSecondaryGapSide
	}

	private var inlineContent: some View {
		HStack(alignment: .center, spacing: 8.0) {
			sideName
				.frame(minWidth: GapChartMetrics.sideNameWidth, alignment: .leading)
			marks
				.frame(maxWidth: .infinity, alignment: .leading)
			countText
		}
	}

	private var stackedContent: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			HStack {
				sideName
				Spacer(minLength: 8.0)
				countText
			}
			marks
		}
	}

	private var sideName: some View {
		Text(verbatim: sideDetail.side.name)
			.font(SummaryTextRole.sectionHeader.font)
			.foregroundStyle(Color.primary)
	}

	private var countText: some View {
		Text(verbatim: sideDetail.countText)
			.font(SummaryTextRole.footnote.font.monospacedDigit())
			.foregroundStyle(Color.secondary)
	}

	@ViewBuilder private var marks: some View {
		if usesBullets {
			GapBulletBar(sideDetail: sideDetail, largestSide: largestSide)
		} else {
			GapDotsRow(sideDetail: sideDetail)
		}
	}
}

/// A side's dots, covering sources first, with the expected tick on the primary gap side.
private struct GapDotsRow: View {

	let sideDetail: CoverageGapSideDetail

	var body: some View {
		ZStack(alignment: .leading) {
			HStack(spacing: GapChartMetrics.dotSpacing) {
				ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
					GapDot(style: dot.style, color: dot.color, isCenter: sideDetail.side == .center)
				}
			}
			if sideDetail.isPrimaryGapSide {
				GapExpectedTick()
					.padding(.leading, tickOffset)
			}
		}
		.frame(height: GapChartMetrics.tickHeight)
	}

	private var dots: [GapChartDot] {
		let side = sideDetail.side
		let covering: [GapChartDot] = sideDetail.coveringSources.map { source in
			GapChartDot(style: .filled, color: GapChartColors.color(for: source.position, side: side))
		}
		let notCovering: [GapChartDot] = sideDetail.notCoveringSources.map { source in
			GapChartDot(style: .ring, color: GapChartColors.color(for: source.position, side: side))
		}
		return covering + notCovering
	}

	/// Between the expected number of dots and the next.
	private var tickOffset: CGFloat {
		let step = GapChartMetrics.dotSize + GapChartMetrics.dotSpacing
		let offset = CGFloat(sideDetail.expected) * step - (GapChartMetrics.dotSpacing / 2.0) - (GapChartMetrics.tickWidth / 2.0)
		return max(0.0, offset)
	}
}

/// A side with many sources: a track as long as the side's share of the
/// largest side, filled to the share that covered the story (design 5.1).
private struct GapBulletBar: View {

	let sideDetail: CoverageGapSideDetail
	let largestSide: Int

	var body: some View {
		ZStack(alignment: .leading) {
			Capsule(style: .continuous)
				.fill(Color.secondary.opacity(0.25))
				.frame(width: trackWidth, height: GapChartMetrics.bulletHeight)
			Capsule(style: .continuous)
				.fill(SummaryPanelColors.side(sideDetail.side.coverageSide))
				.frame(width: fillWidth, height: GapChartMetrics.bulletHeight)
			if sideDetail.isPrimaryGapSide {
				GapExpectedTick()
					.padding(.leading, tickOffset)
			}
		}
		.frame(height: GapChartMetrics.tickHeight)
	}

	private var trackWidth: CGFloat {
		guard largestSide > 0 else {
			return 0.0
		}
		return GapChartMetrics.bulletMaximumWidth * CGFloat(sideDetail.active) / CGFloat(largestSide)
	}

	private var fillWidth: CGFloat {
		guard sideDetail.active > 0 else {
			return 0.0
		}
		return trackWidth * CGFloat(sideDetail.covering) / CGFloat(sideDetail.active)
	}

	private var tickOffset: CGFloat {
		guard sideDetail.active > 0 else {
			return 0.0
		}
		let offset = trackWidth * CGFloat(sideDetail.expectedValue) / CGFloat(sideDetail.active) - (GapChartMetrics.tickWidth / 2.0)
		return min(max(0.0, offset), max(0.0, trackWidth - GapChartMetrics.tickWidth))
	}
}
