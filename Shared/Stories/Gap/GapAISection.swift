//
//  GapAISection.swift
//  Wireloom
//
//  What the Coverage Emphasises: the AI comparison in the Coverage Gap
//  panel (Technotes/CoverageGapsDesign.md 9.3–9.5), which is the story
//  summary's GAP: line, started in place by Compare Coverage with AI. Each
//  state of `CoverageGapAIState` has its own small view, built from the AI
//  Summary panel's pieces: its status row with Stop, its text roles, its
//  buttons and its attribution wording.
//

import SwiftUI
import StorySummarizer

struct GapAISection: View {

	let model: CoverageGapPanelModel

	var body: some View {
		if showsSection {
			VStack(alignment: .leading, spacing: SummaryPanelMetrics.sectionSpacing) {
				SummarySectionHeader(title: CoverageGapStrings.whatTheCoverageEmphasisesTitle)
				if let warning = model.aiState.incompleteDataWarning {
					GapAILimitedTextCallout(model: model, warning: warning)
						.transition(AnyTransition.opacity)
				}
				GapAIStateView(model: model, state: model.aiState)
			}
		}
	}

	/// Hidden with summaries Disabled, and for the moment the stored summary is looked up.
	private var showsSection: Bool {
		switch model.aiState {
		case .hidden, .checking:
			false
		case .notStarted, .confirmation, .unavailable, .reading, .writing, .done, .writtenWithoutComparison, .noComparisonWritten, .failed:
			true
		}
	}
}

/// "Limited source text.", at the top of the section, with the analysis
/// wording (Technotes/PrePublishDesign.md 1.1 and 5.2).
private struct GapAILimitedTextCallout: View {

	let model: CoverageGapPanelModel
	let warning: SummaryIncompleteDataWarning

	var body: some View {
		SummaryLimitedTextCallout(warning: warning, isCoverageGap: true, showsReaderViewTextButton: model.aiState.canOfferReaderViewText, actions: model.limitedTextActions)
	}
}

/// One view per state, so no state's layout is built inside another's.
private struct GapAIStateView: View {

	let model: CoverageGapPanelModel
	let state: CoverageGapAIState

	var body: some View {
		switch state {
		case .hidden, .checking:
			EmptyView()
		case .notStarted(let idle):
			GapAINotStartedView(model: model, idle: idle)
		case .confirmation:
			GapAIConfirmationView(model: model)
		case .unavailable(let failure):
			GapAIUnavailableView(model: model, failure: failure)
		case .reading(let reading):
			GapAIReadingView(model: model, reading: reading)
		case .writing(let writing):
			GapAIWritingView(model: model, writing: writing)
		case .done(let gap, let display):
			GapAIDoneView(model: model, gapText: gap, display: display)
		case .writtenWithoutComparison:
			GapAIWithoutComparisonView(model: model)
		case .noComparisonWritten:
			GapAINoComparisonView(model: model)
		case .failed(let failure):
			GapAIFailedView(model: model, failure: failure)
		}
	}
}

// MARK: - Not started

/// The Compare Coverage with AI button: a row in the card style, with the
/// sparkles symbol and a chevron, as in the mockups.
private struct GapAICompareButton: View {

	let action: () -> Void

	var body: some View {
		Button(action: action) {
			HStack(spacing: 10.0) {
				Image(systemName: "sparkles")
					.accessibilityHidden(true)
				Text(verbatim: CoverageGapStrings.compareCoverageWithAITitle)
					.font(SummaryTextRole.sectionHeader.font)
					.frame(maxWidth: .infinity, alignment: .leading)
				Image(systemName: "chevron.forward")
					.font(SummaryTextRole.footnote.font)
					.foregroundStyle(HierarchicalShapeStyle.tertiary)
					.accessibilityHidden(true)
			}
			.foregroundStyle(SummaryPanelColors.accent)
			.padding(SummaryPanelMetrics.noticePadding)
			.background {
				RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
					.fill(SummaryPanelColors.cardFill)
			}
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
	}
}

/// Nothing stored: the button and the provider line under it.
private struct GapAINotStartedView: View {

	let model: CoverageGapPanelModel
	let idle: CoverageGapAIIdle

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			GapAICompareButton {
				model.compareCoverage()
			}
			if !idle.providerLine.isEmpty {
				SummaryFootnote(text: idle.providerLine)
			}
			if let stopNote = idle.stopNote {
				SummaryFootnote(text: StorySummaryStrings.text(for: stopNote))
			}
		}
	}
}

/// The AI Summary's one-time confirmation, shown first where it applies.
private struct GapAIConfirmationView: View {

	let model: CoverageGapPanelModel

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			Text(verbatim: StorySummaryStrings.confirmationTitle)
				.font(SummaryTextRole.sectionHeader.font)
				.fixedSize(horizontal: false, vertical: true)
			SummaryParagraph(text: StorySummaryStrings.confirmationMessage, role: .stateMessage, isSecondary: true)
			SummaryPrimaryButton(title: CoverageGapStrings.compareCoverageWithAITitle) {
				model.confirmAndCompareCoverage()
			}
			SummarySecondaryButton(title: StorySummaryStrings.openStoriesSettingsTitle) {
				model.openSummarySettings()
			}
		}
	}
}

// MARK: - Notices

/// An information notice in the AI Summary's notice style.
private struct GapAINotice: View {

	let text: String

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 10.0) {
			Image(systemName: "info.circle")
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
			Text(verbatim: text)
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.primary)
				.fixedSize(horizontal: false, vertical: true)
				.frame(maxWidth: .infinity, alignment: .leading)
		}
		.padding(SummaryPanelMetrics.noticePadding)
		.background {
			RoundedRectangle(cornerRadius: SummaryPanelMetrics.cardCornerRadius, style: .continuous)
				.fill(SummaryPanelColors.cardFill)
		}
	}
}

/// The choice cannot be used now. Nothing was sent.
private struct GapAIUnavailableView: View {

	let model: CoverageGapPanelModel
	let failure: SummaryFailure

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			GapAINotice(text: noticeText)
			if failure.error == .noAPIKey {
				SummarySecondaryButton(title: StorySummaryStrings.storiesSettingsTitle) {
					model.openSummarySettings()
				}
			}
		}
	}

	/// Claude without a key says so; otherwise the AI Summary's unavailable reason.
	private var noticeText: String {
		if failure.error == .noAPIKey {
			return CoverageGapStrings.addAPIKeyText
		}
		return StorySummaryStrings.failureContent(for: failure).message
	}
}

// MARK: - Working

/// Reading sources, and on the device condensing them, with Stop.
private struct GapAIReadingView: View {

	let model: CoverageGapPanelModel
	let reading: SummaryReadingState

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummaryStatusRow(indicator: .spinner, text: statusText) {
				model.stopComparison()
			}
			ProgressView(value: progress.fraction)
				.progressViewStyle(.linear)
				.accessibilityHidden(true)
		}
	}

	private var progress: SummaryStageProgress {
		reading.condensingProgress ?? reading.readingProgress
	}

	private var statusText: String {
		if let condensingProgress = reading.condensingProgress {
			return StorySummaryStrings.condensingStatus(condensingProgress)
		}
		return StorySummaryStrings.readingSourcesStatus(reading.readingProgress)
	}
}

/// Writing comparison…, with Stop; the GAP: line streams in.
private struct GapAIWritingView: View {

	let model: CoverageGapPanelModel
	let writing: SummaryWritingState

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummaryStatusRow(indicator: .writing, text: CoverageGapStrings.writingComparisonStatus) {
				model.stopComparison()
			}
			if let gapText = writing.output.gap, !gapText.isEmpty {
				SummaryParagraph(text: gapText, role: .summaryText)
					.accessibilityAddTraits(.updatesFrequently)
			}
			SummaryAnimatedSymbol(name: "ellipsis")
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
		}
	}
}

// MARK: - Done

/// The comparison, the AI Summary's notices that apply (written only from feed
/// text, with Update; how much was read), the attribution and Open AI Summary.
private struct GapAIDoneView: View {

	let model: CoverageGapPanelModel
	let gapText: String
	let display: SummaryDisplay

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			if display.canRewriteWithReaderViewText {
				// Written only from feed text, and Use Reader View Text is on now:
				// the AI Summary's notice, whose Update writes it again.
				SummaryNoticeRow(notice: .writtenFromFeedTextOnly) {
					model.rewriteComparison()
				}
			}
			ForEach(partialNotices, id: \.self) { notice in
				GapAINotice(text: StorySummaryStrings.text(for: notice))
			}
			SummaryParagraph(text: gapText, role: .summaryText)
			GapAIAttribution(display: display)
			Button {
				model.openAISummary()
			} label: {
				Text(verbatim: CoverageGapStrings.openAISummaryTitle)
					.font(SummaryTextRole.sourceName.font)
			}
			.buttonStyle(.borderless)
			.foregroundStyle(SummaryPanelColors.accent)
		}
	}

	/// "Written from 6 of 11 sources." and the other notices that say how much was read.
	private var partialNotices: [SummaryNotice] {
		display.notices.filter { !$0.isOutOfDate }
	}
}

/// Who wrote the comparison and from what, then when, in the AI Summary's words.
private struct GapAIAttribution: View {

	let display: SummaryDisplay

	var body: some View {
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Image(systemName: "sparkles")
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 4.0) {
				SummaryFootnote(text: StorySummaryStrings.attribution(for: display))
				Text(verbatim: StorySummaryStrings.timestamp(for: display.dateCreated))
					.font(SummaryTextRole.timestamp.font)
					.foregroundStyle(HierarchicalShapeStyle.tertiary)
					.fixedSize(horizontal: false, vertical: true)
			}
			.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

/// A stored summary written without a comparison: pressing writes a new one, replacing it.
private struct GapAIWithoutComparisonView: View {

	let model: CoverageGapPanelModel

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummaryParagraph(text: CoverageGapStrings.writtenWithoutComparisonText, role: .stateMessage, isSecondary: true)
			GapAICompareButton {
				model.compareCoverage()
			}
			if !providerLine.isEmpty {
				SummaryFootnote(text: providerLine)
			}
		}
	}

	/// Who would write the new summary: the current choice.
	private var providerLine: String {
		model.currentProviderLine
	}
}

/// The summary just written has no comparison, or the story did not fit the on-device model.
private struct GapAINoComparisonView: View {

	let model: CoverageGapPanelModel

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummaryParagraph(text: CoverageGapStrings.noComparisonWrittenText, role: .stateMessage, isSecondary: true)
			SummarySecondaryButton(title: CoverageGapStrings.tryAgainTitle) {
				model.compareCoverage()
			}
		}
	}
}

/// The request failed: the AI Summary's error title and message, Try Again,
/// and Stories Settings… when the error is one settings can fix.
private struct GapAIFailedView: View {

	let model: CoverageGapPanelModel
	let failure: SummaryFailure

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			Text(verbatim: content.title)
				.font(SummaryTextRole.sectionHeader.font)
				.fixedSize(horizontal: false, vertical: true)
			SummaryParagraph(text: content.message, role: .stateMessage, isSecondary: true)
			SummarySecondaryButton(title: CoverageGapStrings.tryAgainTitle) {
				model.compareCoverage()
			}
			if content.actions.contains(.openSettings) {
				SummarySecondaryButton(title: StorySummaryStrings.storiesSettingsTitle) {
					model.openSummarySettings()
				}
			}
		}
	}

	private var content: StorySummaryStrings.FailureContent {
		StorySummaryStrings.failureContent(for: failure)
	}
}
