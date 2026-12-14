//
//  SummaryPanelSummaryViews.swift
//  Wireloom
//
//  A summary in the AI Summary panel: the lead sentence, Key Points or
//  Sources Agree, How Coverage Differs by side, the Sources card, notices
//  and the attribution (design 5.4, 5.5, 5.7, 5.8 and 6). The same text
//  layout is used while the summary is written, so it appears in its final
//  place as it arrives.
//

import SwiftUI
import StorySummarizer

// MARK: - Text content

/// One row of How Coverage Differs.
struct SummarySideText: Identifiable, Hashable {

	let side: CoverageSide
	/// The side's sources that were read, for the line beside its name.
	let sourceNames: [String]
	let text: String

	var id: CoverageSide {
		side
	}
}

/// The text of a summary, finished or still being written, ready to lay out.
struct SummaryTextContent {

	let lead: String?
	/// Key Points for an article, Sources Agree for a story.
	let pointsHeader: String
	let points: [String]
	/// Whether the How Coverage Differs section shows.
	let showsDifferences: Bool
	let sides: [SummarySideText]
	/// "The coverage does not differ in a meaningful way." in place of side rows.
	let showsNoDifference: Bool
	/// A summary from an earlier version: plain paragraphs.
	let earlierParagraphs: [String]

	/// A finished summary.
	@MainActor init(display: SummaryDisplay) {
		let isStory = display.scope == .story
		let output = display.output
		var sideTexts = [SummarySideText]()
		for side in display.sidesWithRows {
			guard let sideText = output.text(for: side) else {
				continue
			}
			let coverageSide = StorySummaryStrings.coverageSide(side)
			let names = display.sources(on: coverageSide).map(\.sourceName)
			sideTexts.append(SummarySideText(side: coverageSide, sourceNames: names, text: sideText))
		}
		self.lead = output.lead
		self.pointsHeader = Self.header(isStory: isStory)
		self.points = isStory ? output.agreements : output.points
		self.showsDifferences = isStory && !display.isEarlierVersion
		self.sides = sideTexts
		self.showsNoDifference = isStory && !display.showsSideRows
		self.earlierParagraphs = display.earlierVersionParagraphs
	}

	/// A summary being written: each section shows once its first word has arrived.
	@MainActor init(writing: SummaryWritingState) {
		let isStory = writing.scope == .story
		let output = writing.output
		var sideTexts = [SummarySideText]()
		for side in output.sidesWithText {
			guard let sideText = output.text(for: side) else {
				continue
			}
			let coverageSide = StorySummaryStrings.coverageSide(side)
			let names = writing.sources.filter { $0.side == coverageSide && $0.state != .notRead }.map(\.sourceName)
			sideTexts.append(SummarySideText(side: coverageSide, sourceNames: names, text: sideText))
		}
		let hasNoDifference = isStory && output.hasNoMeaningfulDifference && sideTexts.isEmpty
		self.lead = output.lead
		self.pointsHeader = Self.header(isStory: isStory)
		self.points = isStory ? output.agreements : output.points
		self.showsDifferences = isStory && (!sideTexts.isEmpty || hasNoDifference)
		self.sides = sideTexts
		self.showsNoDifference = hasNoDifference
		self.earlierParagraphs = []
	}

	@MainActor private static func header(isStory: Bool) -> String {
		isStory ? StorySummaryStrings.sourcesAgreeHeader : StorySummaryStrings.keyPointsHeader
	}
}

/// The summary's text, in its final layout.
struct SummaryTextBlocks: View {

	let text: SummaryTextContent

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			if let lead = text.lead {
				SummaryLead(text: lead)
			}
			if !text.points.isEmpty {
				SummaryPointsSection(header: text.pointsHeader, points: text.points)
			}
			if text.showsDifferences {
				SummaryDifferencesSection(sides: text.sides, showsNoDifference: text.showsNoDifference)
			}
			if !text.earlierParagraphs.isEmpty {
				SummaryEarlierParagraphs(paragraphs: text.earlierParagraphs)
			}
		}
	}
}

private struct SummaryLead: View {

	let text: String

	var body: some View {
		SummaryParagraph(text: text, role: .lead)
			.accessibilityLabel(Text(verbatim: StorySummaryStrings.leadAccessibilityLabel(text)))
	}
}

/// A section header, then bullets: Key Points, or Sources Agree.
private struct SummaryPointsSection: View {

	let header: String
	let points: [String]

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: header)
			VStack(alignment: .leading, spacing: SummaryPanelMetrics.bulletSpacing) {
				ForEach(points.indices, id: \.self) { index in
					SummaryBullet(text: points[index])
				}
			}
		}
	}
}

/// A bullet: a 5 point dot, then the text indented 14 points.
private struct SummaryBullet: View {

	let text: String

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 0.0) {
			Circle()
				.fill(Color.secondary)
				.frame(width: SummaryPanelMetrics.bulletSize, height: SummaryPanelMetrics.bulletSize)
				.alignmentGuide(.firstTextBaseline) { dimensions in
					dimensions[VerticalAlignment.bottom] + 3.0
				}
				.frame(width: SummaryPanelMetrics.bulletIndent, alignment: .leading)
				.accessibilityHidden(true)
			SummaryParagraph(text: text, role: .summaryText)
		}
		.accessibilityElement(children: .combine)
	}
}

/// How Coverage Differs: a row for each side, or the line that says the
/// coverage does not differ.
private struct SummaryDifferencesSection: View {

	let sides: [SummarySideText]
	let showsNoDifference: Bool

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: StorySummaryStrings.howCoverageDiffersHeader)
			if showsNoDifference {
				SummaryParagraph(text: StorySummaryStrings.noDifferenceText, role: .summaryText, isSecondary: true)
			} else {
				VStack(alignment: .leading, spacing: SummaryPanelMetrics.sideRowSpacing) {
					ForEach(sides) { sideText in
						SummarySideRow(sideText: sideText)
					}
				}
			}
		}
	}
}

/// A side's row: a bar in the side's colour, the side's name with its
/// sources, then what its coverage says.
private struct SummarySideRow: View {

	let sideText: SummarySideText

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize
	@Environment(\.colorSchemeContrast) private var contrast

	var body: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			heading
			SummaryParagraph(text: sideText.text, role: .summaryText)
		}
		.padding(.leading, SummaryPanelMetrics.sideBarWidth + SummaryPanelMetrics.sideBarGap)
		.overlay(alignment: .leading) {
			bar
		}
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text(verbatim: accessibilityText))
	}

	/// The names beside the side's name, on one line; at accessibility text
	/// sizes under it, where they wrap.
	@ViewBuilder private var heading: some View {
		if dynamicTypeSize.isAccessibilitySize {
			VStack(alignment: .leading, spacing: 2.0) {
				sideName
				sourceNames
					.fixedSize(horizontal: false, vertical: true)
			}
		} else {
			HStack(alignment: .firstTextBaseline, spacing: 8.0) {
				sideName
				sourceNames
					.lineLimit(1)
					.truncationMode(.tail)
			}
		}
	}

	private var sideName: some View {
		Text(verbatim: sideText.side.name)
			.font(SummaryTextRole.sectionHeader.font)
			.foregroundStyle(Color.primary)
			.layoutPriority(1.0)
	}

	private var sourceNames: some View {
		Text(verbatim: sideText.sourceNames.joined(separator: ", "))
			.font(SummaryTextRole.footnote.font)
			.foregroundStyle(Color.secondary)
	}

	private var bar: some View {
		RoundedRectangle(cornerRadius: SummaryPanelMetrics.sideBarWidth / 2.0, style: .continuous)
			.fill(SummaryPanelColors.side(sideText.side))
			.overlay {
				if contrast == .increased {
					RoundedRectangle(cornerRadius: SummaryPanelMetrics.sideBarWidth / 2.0, style: .continuous)
						.strokeBorder(Color.primary.opacity(SummaryPanelMetrics.contrastOutlineOpacity), lineWidth: SummaryPanelMetrics.contrastOutlineWidth)
				}
			}
			.frame(width: SummaryPanelMetrics.sideBarWidth)
			.accessibilityHidden(true)
	}

	private var accessibilityText: String {
		StorySummaryStrings.sideRowAccessibilityLabel(sideName: sideText.side.name, sourceNames: sideText.sourceNames, text: sideText.text)
	}
}

/// A summary stored by an earlier version: its paragraphs as they are.
private struct SummaryEarlierParagraphs: View {

	let paragraphs: [String]

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			ForEach(paragraphs.indices, id: \.self) { index in
				SummaryParagraph(text: paragraphs[index], role: .summaryText)
			}
		}
	}
}

// MARK: - Done

/// A finished or stored summary: notices, the text, the Sources card for a
/// story, then the attribution.
struct SummaryDoneView: View {

	let model: SummaryPanelModel
	let display: SummaryDisplay

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			if !display.notices.isEmpty {
				SummaryNoticeList(notices: display.notices) {
					model.summarizeAgain()
				}
			}
			SummaryTextBlocks(text: SummaryTextContent(display: display))
			if showsSources {
				SummarySourcesSection(rows: display.sources) { row in
					model.openSource(row)
				}
			}
			SummaryAttribution(display: display)
		}
	}

	private var showsSources: Bool {
		display.scope == .story && !display.sources.isEmpty
	}
}

// MARK: - Notices

/// The notices at the top of a scope's content, 8 points apart (design 6).
private struct SummaryNoticeList: View {

	let notices: [SummaryNotice]
	let update: () -> Void

	var body: some View {
		VStack(spacing: SummaryPanelMetrics.noticeSpacing) {
			ForEach(notices, id: \.self) { notice in
				SummaryNoticeRow(notice: notice, update: update)
			}
		}
	}
}

/// One notice. The Coverage Gap panel's AI section shows the written-from-feed-text one too.
struct SummaryNoticeRow: View {

	let notice: SummaryNotice
	let update: () -> Void

	var body: some View {
		HStack(spacing: 10.0) {
			Image(systemName: notice.symbolName)
				.font(Font.system(size: SummaryPanelMetrics.noticeSymbolSize))
				.foregroundStyle(notice.isOutOfDate ? Color.orange : Color.secondary)
				.accessibilityHidden(true)
			Text(verbatim: StorySummaryStrings.text(for: notice))
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.primary)
				.fixedSize(horizontal: false, vertical: true)
				.frame(maxWidth: .infinity, alignment: .leading)
			if notice.hasUpdateButton {
				updateButton
			}
		}
		.padding(SummaryPanelMetrics.noticePadding)
		.background {
			RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
	}

	private var updateButton: some View {
		Button(action: update) {
			Text(verbatim: StorySummaryStrings.updateTitle)
		}
		.buttonStyle(.bordered)
		.buttonBorderShape(.capsule)
		.controlSize(.small)
	}
}

// MARK: - Attribution

/// Who wrote the summary and from what, then when (design 5.7).
private struct SummaryAttribution: View {

	let display: SummaryDisplay

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Image(systemName: "sparkles")
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 4.0) {
				if !display.isEarlierVersion {
					// An earlier version's summary was not written from reader text; its notice says how.
					SummaryFootnote(text: StorySummaryStrings.attribution(for: display))
				}
				Text(verbatim: StorySummaryStrings.timestamp(for: display.dateCreated))
					.font(SummaryTextRole.timestamp.font)
					.foregroundStyle(HierarchicalShapeStyle.tertiary)
					.fixedSize(horizontal: false, vertical: true)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

// MARK: - Sources

/// The Sources header and its card.
private struct SummarySourcesSection: View {

	let rows: [SummarySourceRow]
	let open: (SummarySourceRow) -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
			SummarySectionHeader(title: StorySummaryStrings.sourcesHeader)
			SummarySourceCard(rows: rows, mode: .done, open: open)
		}
	}
}

/// The card that lists a summary's sources under the coverage bar: while
/// they are read, with each one's progress; afterwards, with each one's
/// lean, as buttons that open the source's article (design 5.2 and 5.5).
struct SummarySourceCard: View {

	enum Mode {
		case reading
		case done
	}

	let rows: [SummarySourceRow]
	let mode: Mode
	/// The Coverage Gap panel's lists leave the bar out (Coverage Gaps design 5.3).
	var showsCoverage = true
	let open: (SummarySourceRow) -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			if showsCoverage {
				SummaryCoverageBlock(summary: coverage)
					.padding(.bottom, 6.0)
			}
			ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
				if showsCoverage || index > 0 {
					Divider()
				}
				SummarySourceRowView(row: row, mode: mode, open: open)
			}
		}
		.padding(SummaryPanelMetrics.cardPadding)
		.background {
			RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
	}

	/// The coverage of the sources listed, so the bar matches its rows.
	private var coverage: CoverageSummary {
		var countsByPosition = [LeanScalePosition: Int]()
		var unlabelledCount = 0
		for row in rows {
			if let position = row.leanPosition {
				countsByPosition[position, default: 0] += 1
			} else {
				unlabelledCount += 1
			}
		}
		return CoverageSummary(countsByPosition: countsByPosition, unlabelledCount: unlabelledCount, gapSide: nil)
	}
}

private struct SummarySourceRowView: View {

	let row: SummarySourceRow
	let mode: SummarySourceCard.Mode
	let open: (SummarySourceRow) -> Void

	@Environment(\.dynamicTypeSize) private var dynamicTypeSize

	var body: some View {
		switch mode {
		case .reading:
			rowContent
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(Text(verbatim: StorySummaryStrings.readingRowAccessibilityLabel(row)))
				.accessibilityValue(Text(verbatim: StorySummaryStrings.readingRowAccessibilityValue(row)))
		case .done:
			doneRow
		}
	}

	/// A button that opens the source's article. The row of the article
	/// being read opens nothing.
	@ViewBuilder private var doneRow: some View {
		if row.isCurrentArticle {
			rowContent
				.accessibilityElement(children: .ignore)
				.accessibilityLabel(Text(verbatim: StorySummaryStrings.currentArticleRowAccessibilityLabel(row)))
		} else {
			Button {
				open(row)
			} label: {
				rowContent
			}
			.buttonStyle(.plain)
			.accessibilityLabel(Text(verbatim: StorySummaryStrings.sourceRowAccessibilityLabel(row)))
		}
	}

	private var rowContent: some View {
		HStack(spacing: 10.0) {
			SummaryLeanDot(position: row.leanPosition)
			nameColumn
			Spacer(minLength: 8.0)
			trailing
		}
		.frame(minHeight: SummaryPanelMetrics.sourceRowMinimumHeight)
		.contentShape(Rectangle())
	}

	private var nameColumn: some View {
		VStack(alignment: .leading, spacing: 1.0) {
			Text(verbatim: row.sourceName)
				.font(SummaryTextRole.sourceName.font)
				.foregroundStyle(Color.primary)
				.fixedSize(horizontal: false, vertical: true)
			if showsLeanUnderName {
				SummaryFootnote(text: StorySummaryStrings.leanName(for: row))
			}
		}
	}

	@ViewBuilder private var trailing: some View {
		switch mode {
		case .reading:
			SummarySourceProgressMark(row: row)
		case .done:
			HStack(spacing: 6.0) {
				if !trailingText.isEmpty {
					SummaryFootnote(text: trailingText)
				}
				if !row.isCurrentArticle {
					Image(systemName: "chevron.forward")
						.font(SummaryTextRole.footnote.font)
						.foregroundStyle(HierarchicalShapeStyle.tertiary)
						.accessibilityHidden(true)
				}
			}
		}
	}

	/// "Excerpt only" (or "Feed text") or "Not read" when the source was not read in full.
	private var stateText: String? {
		StorySummaryStrings.text(for: row)
	}

	/// The lean name goes under the source name while the sources are read,
	/// when the trailing place says how the source was read, and at
	/// accessibility text sizes.
	private var showsLeanUnderName: Bool {
		mode == .reading || stateText != nil || dynamicTypeSize.isAccessibilitySize
	}

	/// The lean name, or how the source was read, and "This article" for the
	/// article being read.
	private var trailingText: String {
		var parts = [String]()
		if let stateText {
			parts.append(stateText)
		} else if !showsLeanUnderName {
			parts.append(StorySummaryStrings.leanName(for: row))
		}
		if row.isCurrentArticle {
			parts.append(StorySummaryStrings.thisArticleTitle)
		}
		return parts.joined(separator: CoverageSummary.separator)
	}
}

/// A row's place in the reading: a spinner while its page loads, a
/// checkmark once read, or "Excerpt only" (or "Feed text") or "Not read".
private struct SummarySourceProgressMark: View {

	let row: SummarySourceRow

	var body: some View {
		if row.state.isLoading {
			ProgressView()
				.controlSize(.small)
		} else if let stateText = StorySummaryStrings.text(for: row) {
			SummaryFootnote(text: stateText)
		} else {
			Image(systemName: "checkmark")
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.secondary)
		}
	}
}
