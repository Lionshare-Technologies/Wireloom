//
//  StoryListHeaderView.swift
//  Wireloom
//
//  What sits above the first story of the Stories and Coverage Gaps lists
//  and scrolls with them (Technotes/Wireloom11Design.md 3 and 4):
//
//  - The Your Feeds by Lean card, on Coverage Gaps: the title, a bar of the
//    reader's feeds from Left to Right, "15 of 17 feeds labelled" and a
//    chevron. One button.
//  - The Filtered-by line, while a filter option is on: "Filtered by Today
//    and Followed Topics" and Clear.
//
//  The timeline decides which are shown
//  (MainTimelineViewController+StoryListHeader.swift).
//

import SwiftUI
import StoryKit

/// The card, then the line, each when it has something to show.
struct StoryListHeaderView: View {

	/// The reader's feeds by lean. Nil leaves the card out.
	let feedMix: CoverageGapFeedMix?
	/// The options that are on. Empty leaves the line out.
	let filter: StoryListFilter
	let showFeedsByLean: () -> Void
	let clearFilter: () -> Void

	var body: some View {
		VStack(spacing: 0.0) {
			if let feedMix {
				FeedsByLeanCard(mix: feedMix, action: showFeedsByLean)
					.padding(.bottom, StoryListHeaderMetrics.cardBottomMargin)
			}
			if !filter.isEmpty {
				FilteredByLine(filter: filter, clear: clearFilter)
					.padding(.bottom, StoryListHeaderMetrics.lineBottomMargin)
			}
		}
		.padding(.horizontal, StoryListHeaderMetrics.sideMargin)
		.frame(maxWidth: .infinity)
		.tint(SummaryPanelColors.accent)
	}
}

private enum StoryListHeaderMetrics {
	static let sideMargin: CGFloat = 16.0
	static let cardBottomMargin: CGFloat = 8.0
	static let lineBottomMargin: CGFloat = 6.0

	static let cardCornerRadius: CGFloat = 20.0
	static let cardVerticalPadding: CGFloat = 12.0
	static let cardHorizontalPadding: CGFloat = 14.0
	static let cardSpacing: CGFloat = 12.0
	static let barHeight: CGFloat = 8.0
	static let barGap: CGFloat = 2.0
	static let barTopMargin: CGFloat = 6.0
	static let captionTopMargin: CGFloat = 5.0
	static let unlabelledLineWidth: CGFloat = 1.0

	static let lineCornerRadius: CGFloat = 18.0
	static let lineVerticalPadding: CGFloat = 8.0
	static let lineLeadingPadding: CGFloat = 14.0
	static let lineTrailingPadding: CGFloat = 8.0
	static let lineSpacing: CGFloat = 8.0
	static let clearHorizontalPadding: CGFloat = 8.0
}

// MARK: - Your Feeds by Lean

/// The card. One accessibility element, a button, whose value reads the counts per lean.
struct FeedsByLeanCard: View {

	let mix: CoverageGapFeedMix
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			HStack(alignment: .center, spacing: StoryListHeaderMetrics.cardSpacing) {
				texts
				Image(systemName: "chevron.right")
					.font(Font.subheadline.weight(.semibold))
					.foregroundStyle(HierarchicalShapeStyle.tertiary)
			}
			.padding(.vertical, StoryListHeaderMetrics.cardVerticalPadding)
			.padding(.horizontal, StoryListHeaderMetrics.cardHorizontalPadding)
			.background {
				RoundedRectangle(cornerRadius: StoryListHeaderMetrics.cardCornerRadius, style: .continuous)
					.fill(SummaryPanelColors.cardFill)
			}
			.contentShape(RoundedRectangle(cornerRadius: StoryListHeaderMetrics.cardCornerRadius, style: .continuous))
		}
		.buttonStyle(StoryListHeaderCardButtonStyle())
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: CoverageGapStrings.yourFeedsBySideMenuTitle))
		.accessibilityValue(Text(verbatim: accessibilityValue))
		.accessibilityAddTraits(.isButton)
		.accessibilityAction(.default, action)
	}

	private var texts: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			Text(verbatim: CoverageGapStrings.yourFeedsBySideMenuTitle)
				.font(Font.subheadline.weight(.semibold))
				.foregroundStyle(Color.primary)
				.multilineTextAlignment(.leading)
				.fixedSize(horizontal: false, vertical: true)
			FeedsByLeanBar(segments: segments)
				.padding(.top, StoryListHeaderMetrics.barTopMargin)
			Text(verbatim: StoryListFilterStrings.feedsLabelled(labelled: mix.labelledCount, total: mix.totalCount))
				.font(Font.caption)
				.foregroundStyle(Color.secondary)
				.multilineTextAlignment(.leading)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.top, StoryListHeaderMetrics.captionTopMargin)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}

	/// Labelled feeds per lean, Left to Right. Feeds counted for a side whose position is not known
	/// are counted with that side's own position.
	private var countsByPosition: [(position: LeanScalePosition, count: Int)] {
		var counts = [LeanScalePosition: Int]()
		for position in LeanScalePosition.allCases {
			counts[position] = max(0, mix.count(forPositionID: position.positionID))
		}
		for side in CoverageGapSide.allCases {
			let positions = LeanScalePosition.allCases.filter { $0.side == side.coverageSide }
			let known = positions.reduce(0) { $0 + (counts[$1] ?? 0) }
			let extra = mix.count(for: side.leanSide) - known
			if extra > 0 {
				counts[Self.ownPosition(of: side), default: 0] += extra
			}
		}
		return LeanScalePosition.allCases.map { (position: $0, count: counts[$0] ?? 0) }
	}

	private static func ownPosition(of side: CoverageGapSide) -> LeanScalePosition {
		switch side {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	/// One segment per lean that has feeds, then one for the feeds with no label.
	private var segments: [FeedsByLeanBarSegment] {
		var result = [FeedsByLeanBarSegment]()
		for entry in countsByPosition where entry.count > 0 {
			result.append(FeedsByLeanBarSegment(id: entry.position.positionID, position: entry.position, count: entry.count))
		}
		if mix.unlabelledCount > 0 {
			result.append(FeedsByLeanBarSegment(id: "unlabelled", position: nil, count: mix.unlabelledCount))
		}
		return result
	}

	/// "15 of 17 feeds labelled. Left: 3, Lean Left: 4, Center: 5, Lean Right: 2, Right: 1, No label: 2".
	private var accessibilityValue: String {
		var counts = countsByPosition.map { StoryListFilterStrings.leanCount(name: $0.position.name, count: $0.count) }
		counts.append(StoryListFilterStrings.unlabelledCount(mix.unlabelledCount))
		let labelled = StoryListFilterStrings.feedsLabelled(labelled: mix.labelledCount, total: mix.totalCount)
		return labelled + ". " + counts.joined(separator: ", ")
	}
}

/// A segment of the lean bar: a lean's feeds, or the feeds with no label when `position` is nil.
private struct FeedsByLeanBarSegment: Identifiable, Hashable {
	let id: String
	let position: LeanScalePosition?
	let count: Int
}

/// The lean bar: 8 points high, segments as wide as their share of the feeds, 2 points apart,
/// the unlabelled feeds' segment outlined. Decorative: the card's value says the same in words.
private struct FeedsByLeanBar: View {

	let segments: [FeedsByLeanBarSegment]

	var body: some View {
		GeometryReader { proxy in
			HStack(spacing: StoryListHeaderMetrics.barGap) {
				ForEach(segments) { segment in
					segmentShape(segment)
						.frame(width: width(of: segment, in: proxy.size.width))
				}
			}
		}
		.frame(height: StoryListHeaderMetrics.barHeight)
		.frame(maxWidth: .infinity)
		.accessibilityHidden(true)
	}

	@ViewBuilder private func segmentShape(_ segment: FeedsByLeanBarSegment) -> some View {
		if let position = segment.position {
			Capsule(style: .continuous)
				.fill(SummaryPanelColors.lean(position))
		} else {
			Capsule(style: .continuous)
				.strokeBorder(Color.secondary, lineWidth: StoryListHeaderMetrics.unlabelledLineWidth)
		}
	}

	private func width(of segment: FeedsByLeanBarSegment, in totalWidth: CGFloat) -> CGFloat {
		let total = segments.reduce(0) { $0 + $1.count }
		guard total > 0 else {
			return 0.0
		}
		let gaps = StoryListHeaderMetrics.barGap * CGFloat(max(0, segments.count - 1))
		let room = max(0.0, totalWidth - gaps)
		return room * CGFloat(segment.count) / CGFloat(total)
	}
}

/// The card dims while pressed.
private struct StoryListHeaderCardButtonStyle: ButtonStyle {

	func makeBody(configuration: Configuration) -> some View {
		configuration.label
			.opacity(configuration.isPressed ? 0.6 : 1.0)
	}
}

// MARK: - Filtered by

/// The line: what is filtering the list, and Clear.
struct FilteredByLine: View {

	let filter: StoryListFilter
	let clear: () -> Void

	var body: some View {
		HStack(alignment: .center, spacing: StoryListHeaderMetrics.lineSpacing) {
			Text(text)
				.font(Font.subheadline)
				.multilineTextAlignment(.leading)
				.fixedSize(horizontal: false, vertical: true)
				.frame(maxWidth: .infinity, alignment: .leading)
			Button(action: clear) {
				Text(verbatim: StoryListFilterStrings.clearTitle)
					.font(Font.subheadline.weight(.medium))
					.padding(.horizontal, StoryListHeaderMetrics.clearHorizontalPadding)
					.contentShape(Rectangle())
			}
			.buttonStyle(.borderless)
		}
		.padding(.vertical, StoryListHeaderMetrics.lineVerticalPadding)
		.padding(.leading, StoryListHeaderMetrics.lineLeadingPadding)
		.padding(.trailing, StoryListHeaderMetrics.lineTrailingPadding)
		.background {
			RoundedRectangle(cornerRadius: StoryListHeaderMetrics.lineCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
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
			result[range].swiftUI.font = Font.subheadline.weight(.semibold)
		}
		return result
	}
}
