//
//  GapSourceLists.swift
//  Wireloom
//
//  The Coverage Gap panel's source lists (Technotes/CoverageGapsDesign.md
//  8.2): Sources That Covered It, which open each article, in the AI
//  Summary's Sources card without its bar; and Your Center Sources That
//  Haven't (or Left or Right), one card per gap side, which go to each feed.
//

import SwiftUI
import StoryKit

// MARK: - Sources That Covered It

struct CoverageGapCoveredSection: View {

	let detail: CoverageGapDetail
	let currentArticleKey: ArticleKey
	let open: (SummarySourceRow) -> Void

	var body: some View {
		if !rows.isEmpty {
			VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
				SummarySectionHeader(title: CoverageGapStrings.sourcesThatCoveredItTitle)
				SummarySourceCard(rows: rows, mode: .done, showsCoverage: false, open: open)
			}
		}
	}

	/// Left, Center and Right in that order, earliest first on each side, then sources with no label.
	private var rows: [SummarySourceRow] {
		var sources = [CoverageGapSource]()
		for sideDetail in detail.sides {
			sources.append(contentsOf: sideDetail.coveringSources)
		}
		sources.append(contentsOf: detail.unlabelledSources)
		return sources.compactMap { source in
			guard let articleKey = source.articleKey else {
				return nil
			}
			return SummarySourceRow(id: articleKey, sourceName: source.name, leanPosition: source.position, isCurrentArticle: articleKey == currentArticleKey, state: .read)
		}
	}
}

// MARK: - Your Sources That Haven't

/// One card per gap side, the primary side first.
struct CoverageGapNotCoveringSections: View {

	let detail: CoverageGapDetail
	let openFeed: (CoverageGapSource) -> Void

	var body: some View {
		ForEach(orderedSides) { sideDetail in
			if !sideDetail.notCoveringSources.isEmpty {
				GapNotCoveringCard(sideDetail: sideDetail, openFeed: openFeed)
			}
		}
	}

	private var orderedSides: [CoverageGapSideDetail] {
		let sides = detail.notCoveringSides
		return sides.filter { $0.isPrimaryGapSide } + sides.filter { !$0.isPrimaryGapSide }
	}
}

/// "Your Center Sources That Haven't", then a row per source: its dot, its name, its lean, and a chevron.
private struct GapNotCoveringCard: View {

	let sideDetail: CoverageGapSideDetail
	let openFeed: (CoverageGapSource) -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: sideDetail.notCoveringTitle)
			VStack(alignment: .leading, spacing: 0.0) {
				ForEach(Array(sideDetail.notCoveringSources.enumerated()), id: \.element.id) { index, source in
					if index > 0 {
						Divider()
					}
					GapFeedRow(source: source, side: sideDetail.side) {
						openFeed(source)
					}
				}
			}
			.padding(SummaryPanelMetrics.cardPadding)
			.background {
				RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
					.fill(SummaryPanelColors.cardFill)
			}
		}
	}
}

/// A button that goes to the source's feed.
private struct GapFeedRow: View {

	let source: CoverageGapSource
	let side: CoverageGapSide
	let action: () -> Void

	var body: some View {
		Button(action: action) {
			HStack(spacing: 10.0) {
				GapDot(style: .ring, color: GapChartColors.color(for: source.position, side: side), isCenter: side == .center, size: SummaryPanelMetrics.leanDotSize)
				Text(verbatim: source.name)
					.font(SummaryTextRole.sourceName.font)
					.foregroundStyle(Color.primary)
					.fixedSize(horizontal: false, vertical: true)
				Spacer(minLength: 8.0)
				SummaryFootnote(text: leanName)
				Image(systemName: "chevron.forward")
					.font(SummaryTextRole.footnote.font)
					.foregroundStyle(HierarchicalShapeStyle.tertiary)
					.accessibilityHidden(true)
			}
			.frame(minHeight: SummaryPanelMetrics.sourceRowMinimumHeight)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.accessibilityLabel(Text(verbatim: source.name + ", " + leanName))
	}

	private var leanName: String {
		source.position?.name ?? side.name
	}
}
