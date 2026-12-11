//
//  GapLanguageSection.swift
//  Wireloom
//
//  Comparing language without AI (Technotes/CoverageGapsDesign.md 9.2),
//  always shown: Headlines by Side, each side's headlines with source and
//  time, and Words and Names, the words and names one compared side uses
//  that the other does not, always with counts of sources.
//

import SwiftUI
import StoryKit

// MARK: - Headlines by Side

struct GapHeadlinesSection: View {

	let detail: CoverageGapDetail

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: CoverageGapStrings.headlinesBySideTitle)
			VStack(alignment: .leading, spacing: SummaryPanelMetrics.sideRowSpacing) {
				ForEach(detail.sides) { sideDetail in
					GapHeadlinesSide(sideDetail: sideDetail, date: detail.date)
				}
			}
		}
	}
}

/// A side: a bar in its colour, its name and count, then up to three
/// headlines and "and 2 more", or "None of your 3 Center sources".
private struct GapHeadlinesSide: View {

	static let maximumHeadlinesShown = 3

	let sideDetail: CoverageGapSideDetail
	let date: Date

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			heading
			if sideDetail.coveringSources.isEmpty {
				SummaryFootnote(text: CoverageGapStrings.noHeadlinesText(side: sideDetail.side, active: sideDetail.active))
			} else {
				headlines
			}
		}
		.padding(.leading, SummaryPanelMetrics.sideBarWidth + SummaryPanelMetrics.sideBarGap)
		.overlay(alignment: .leading) {
			sideBar
		}
	}

	private var heading: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Text(verbatim: sideDetail.side.name)
				.font(SummaryTextRole.sectionHeader.font)
				.foregroundStyle(Color.primary)
			Text(verbatim: sideDetail.countText)
				.font(SummaryTextRole.footnote.font.monospacedDigit())
				.foregroundStyle(Color.secondary)
		}
		.accessibilityElement(children: .combine)
		.accessibilityAddTraits(.isHeader)
	}

	private var headlines: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			ForEach(shownSources) { source in
				GapHeadlineRow(source: source, side: sideDetail.side, date: date)
			}
			if moreCount > 0 {
				SummaryFootnote(text: ArticleCoverageSection.moreEntriesText(moreCount))
			}
		}
	}

	private var shownSources: [CoverageGapSource] {
		Array(sideDetail.coveringSources.prefix(Self.maximumHeadlinesShown))
	}

	private var moreCount: Int {
		max(0, sideDetail.coveringSources.count - Self.maximumHeadlinesShown)
	}

	private var sideBar: some View {
		RoundedRectangle(cornerRadius: SummaryPanelMetrics.sideBarWidth / 2.0, style: .continuous)
			.fill(SummaryPanelColors.side(sideDetail.side.coverageSide))
			.frame(width: SummaryPanelMetrics.sideBarWidth)
			.accessibilityHidden(true)
	}
}

/// A headline: the source's dot, its name and how long ago, then the headline.
private struct GapHeadlineRow: View {

	let source: CoverageGapSource
	let side: CoverageGapSide
	let date: Date

	var body: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			HStack(alignment: .center, spacing: 6.0) {
				GapDot(style: .filled, color: GapChartColors.color(for: source.position, side: side), size: 7.0)
				SummaryFootnote(text: sourceLine)
			}
			if let headline = source.headline, !headline.isEmpty {
				SummaryParagraph(text: headline, role: .sourceName)
			}
		}
		.accessibilityElement(children: .combine)
	}

	/// "Open Current · 1d".
	private var sourceLine: String {
		guard let reportDate = source.firstReportDate, let age = GapAgeFormatter.ageText(from: reportDate, to: date) else {
			return source.name
		}
		return source.name + CoverageSummary.separator + age
	}
}

/// How long ago a source reported: "22h", "1d".
@MainActor enum GapAgeFormatter {

	private static let formatter: DateComponentsFormatter = {
		let formatter = DateComponentsFormatter()
		formatter.unitsStyle = .abbreviated
		formatter.maximumUnitCount = 1
		formatter.allowedUnits = [.day, .hour, .minute]
		return formatter
	}()

	static func ageText(from startDate: Date, to endDate: Date) -> String? {
		formatter.string(from: max(60.0, endDate.timeIntervalSince(startDate)))
	}
}

// MARK: - Words and Names

/// Words and Names: for each compared side, what it uses more than the
/// other, or why there is nothing to compare. Nothing shows until the
/// comparison has been worked out, or when neither side has an item.
struct GapWordsSection: View {

	let language: SideLanguageComparison?

	var body: some View {
		if let language, showsSection(language) {
			VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
				SummarySectionHeader(title: CoverageGapStrings.wordsAndNamesTitle)
				GapWordsContent(language: language)
			}
		}
	}

	private func showsSection(_ language: SideLanguageComparison) -> Bool {
		switch language.outcome {
		case .tooFewArticles:
			return true
		case .compared:
			return !language.hasNoDistinctiveItems
		}
	}
}

private struct GapWordsContent: View {

	let language: SideLanguageComparison

	var body: some View {
		switch language.outcome {
		case .tooFewArticles:
			SummaryParagraph(text: CoverageGapStrings.tooFewArticlesText, role: .stateMessage, isSecondary: true)
		case .compared(let first, let second):
			comparedContent(first: first, second: second)
		}
	}

	private func comparedContent(first: LeanSide, second: LeanSide) -> some View {
		VStack(alignment: .leading, spacing: 12.0) {
			GapWordsGroup(language: language, side: first, otherSide: second)
			GapWordsGroup(language: language, side: second, otherSide: first)
		}
	}
}

/// "Used more on the Left than the Right", then its items.
private struct GapWordsGroup: View {

	let language: SideLanguageComparison
	let side: LeanSide
	let otherSide: LeanSide

	var body: some View {
		if !items.isEmpty, let gapSide = CoverageGapSide(leanSide: side), let otherGapSide = CoverageGapSide(leanSide: otherSide) {
			VStack(alignment: .leading, spacing: 6.0) {
				SummaryFootnote(text: CoverageGapStrings.usedMoreText(side: gapSide, than: otherGapSide))
				ForEach(items, id: \.self) { item in
					GapWordRow(item: item, side: gapSide)
				}
			}
		}
	}

	private var items: [DistinctiveItem] {
		language.words(on: side) + language.names(on: side)
	}
}

/// An item: a dot in the side's colour, the word or name, and its counts.
private struct GapWordRow: View {

	let item: DistinctiveItem
	let side: CoverageGapSide

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			GapDot(style: .filled, color: SummaryPanelColors.side(side.coverageSide), size: 6.0)
			Text(verbatim: item.text)
				.font(SummaryTextRole.sectionHeader.font)
				.foregroundStyle(Color.primary)
				.fixedSize(horizontal: false, vertical: true)
			Spacer(minLength: 8.0)
			Text(verbatim: CoverageGapStrings.distinctiveItemCountsText(item))
				.font(SummaryTextRole.footnote.font.monospacedDigit())
				.foregroundStyle(Color.secondary)
				.multilineTextAlignment(.trailing)
		}
		.padding(.horizontal, 10.0)
		.padding(.vertical, 8.0)
		.background {
			RoundedRectangle(cornerRadius: 10.0, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: CoverageGapStrings.distinctiveItemText(item)))
	}
}
