//
//  SummaryPanelStateViews.swift
//  Wireloom
//
//  The AI Summary panel's states before a summary exists: idle with its
//  stop note and the one-time confirmation (design 5.1, 5.1b), reading
//  (5.2), writing (5.3) and the error layout (5.6).
//

import SwiftUI
import StorySummarizer

// MARK: - Idle

struct SummaryIdleView: View {

	let model: SummaryPanelModel
	let idle: SummaryIdleState

	var body: some View {
		VStack(spacing: SummaryPanelMetrics.stateSpacing) {
			if idle.isConfirmation {
				SummaryConfirmationContent(model: model, idle: idle)
			} else {
				SummaryIdleContent(model: model, idle: idle)
			}
		}
		.padding(.top, topPadding)
		.frame(maxWidth: .infinity)
	}

	/// Less when the "Limited source text." callout is above it.
	private var topPadding: CGFloat {
		idle.incompleteDataWarning == nil ? SummaryPanelMetrics.stateTopPadding : SummaryLimitedTextMetrics.stateTopPaddingUnderCallout
	}
}

/// Symbol, title, message, the story's coverage, the Summarize button and
/// the provider line.
private struct SummaryIdleContent: View {

	let model: SummaryPanelModel
	let idle: SummaryIdleState

	var body: some View {
		SummaryStateSymbol(name: SummarySymbol.summarize)
		SummaryStateTitle(text: StorySummaryStrings.idleTitle(for: idle.scope))
		SummaryStateMessage(text: StorySummaryStrings.idleMessage(for: idle))
		if idle.scope == .story, let coverage = model.storyCoverage {
			SummaryCoverageBlock(summary: coverage)
		}
		SummaryPrimaryButton(title: StorySummaryStrings.idleButtonTitle(for: idle.scope)) {
			model.summarize()
		}
		SummaryIdleFootnotes(idle: idle)
	}
}

/// The provider line, then the line after Stop, then the daily-limit line.
private struct SummaryIdleFootnotes: View {

	let idle: SummaryIdleState

	var body: some View {
		VStack(spacing: 6.0) {
			providerLine
			if let stopNote = idle.stopNote {
				SummaryFootnote(text: StorySummaryStrings.text(for: stopNote))
					.multilineTextAlignment(.center)
			}
			if idle.isCloseToDailyLimit {
				Text(verbatim: StorySummaryStrings.closeToDailyLimitText)
					.font(SummaryTextRole.footnote.font)
					.foregroundStyle(Color.orange)
					.multilineTextAlignment(.center)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
	}

	private var providerLine: some View {
		HStack(alignment: .firstTextBaseline, spacing: 6.0) {
			Image(systemName: StorySummaryStrings.providerSymbolName(for: idle.choice))
				.font(SummaryTextRole.footnote.font)
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
			SummaryFootnote(text: StorySummaryStrings.providerLine(for: idle.choice))
				.multilineTextAlignment(.center)
		}
	}
}

/// The one-time confirmation for people whose choice was Claude before
/// summaries read full pages (design 5.1b).
private struct SummaryConfirmationContent: View {

	let model: SummaryPanelModel
	let idle: SummaryIdleState

	var body: some View {
		SummaryStateTitle(text: StorySummaryStrings.confirmationTitle)
		SummaryStateMessage(text: StorySummaryStrings.confirmationMessage)
		SummaryPrimaryButton(title: StorySummaryStrings.idleButtonTitle(for: idle.scope)) {
			model.confirmAndSummarize()
		}
		SummarySecondaryButton(title: StorySummaryStrings.openStoriesSettingsTitle) {
			model.openSettings()
		}
	}
}

// MARK: - Error

struct SummaryFailureView: View {

	let model: SummaryPanelModel
	let failure: SummaryFailure

	var body: some View {
		VStack(spacing: SummaryPanelMetrics.stateSpacing) {
			SummaryStateSymbol(name: SummarySymbol.resolved(content.symbolName))
			SummaryStateTitle(text: content.title)
			SummaryStateMessage(text: content.message)
			SummaryFailureButtons(model: model, actions: content.actions)
		}
		.padding(.top, SummaryPanelMetrics.stateTopPadding)
		.frame(maxWidth: .infinity)
	}

	private var content: StorySummaryStrings.FailureContent {
		StorySummaryStrings.failureContent(for: failure)
	}
}

/// The error layout's buttons, stacked, the primary one first.
private struct SummaryFailureButtons: View {

	let model: SummaryPanelModel
	let actions: [SummaryFailureAction]

	var body: some View {
		VStack(spacing: 10.0) {
			ForEach(Array(actions.enumerated()), id: \.element) { index, action in
				button(for: action, isPrimary: index == 0)
			}
		}
	}

	@ViewBuilder private func button(for action: SummaryFailureAction, isPrimary: Bool) -> some View {
		if isPrimary {
			SummaryPrimaryButton(title: StorySummaryStrings.title(for: action)) {
				model.perform(action)
			}
		} else {
			SummarySecondaryButton(title: StorySummaryStrings.title(for: action)) {
				model.perform(action)
			}
		}
	}
}

// MARK: - Reading

struct SummaryReadingView: View {

	let model: SummaryPanelModel
	let reading: SummaryReadingState

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			SummaryReadingStatus(reading: reading) {
				model.stop()
			}
			detail
		}
	}

	@ViewBuilder private var detail: some View {
		switch reading.scope {
		case .article:
			SummaryPlaceholderLines()
		case .story:
			SummarySourceCard(rows: reading.sources, mode: .reading) { _ in
			}
		}
	}
}

/// The status row of the reading state and, when the stage is counted, a
/// linear progress view under it.
private struct SummaryReadingStatus: View {

	let reading: SummaryReadingState
	let stop: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 10.0) {
			SummaryStatusRow(indicator: .spinner, text: statusText, stop: stop)
			if let progress = countedProgress {
				ProgressView(value: progress.fraction)
					.progressViewStyle(.linear)
					.accessibilityHidden(true)
			}
		}
	}

	/// The stage that is counted: condensing once it has started, otherwise
	/// the reading of a story's sources. An article's one page is not counted.
	private var countedProgress: SummaryStageProgress? {
		if let condensingProgress = reading.condensingProgress {
			return condensingProgress
		}
		return reading.scope == .story ? reading.readingProgress : nil
	}

	private var statusText: String {
		if let condensingProgress = reading.condensingProgress {
			return StorySummaryStrings.condensingStatus(condensingProgress)
		}
		switch reading.scope {
		case .article:
			return StorySummaryStrings.readingArticleStatus
		case .story:
			return StorySummaryStrings.readingSourcesStatus(reading.readingProgress)
		}
	}
}

/// Four placeholder lines where the article summary will be (design 5.2).
private struct SummaryPlaceholderLines: View {

	private static let lineLengths = [44, 38, 41, 24]

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			ForEach(Self.lineLengths, id: \.self) { length in
				Text(verbatim: String(repeating: "x", count: length))
					.font(SummaryTextRole.summaryText.font)
					.lineLimit(1)
			}
		}
		.redacted(reason: .placeholder)
		.opacity(0.4)
		.frame(maxWidth: .infinity, alignment: .leading)
		.accessibilityHidden(true)
	}
}

// MARK: - Writing

struct SummaryWritingView: View {

	let model: SummaryPanelModel
	let writing: SummaryWritingState

	var body: some View {
		VStack(alignment: .leading, spacing: SummaryPanelMetrics.blockSpacing) {
			SummaryStatusRow(indicator: .writing, text: StorySummaryStrings.writingStatus(for: writing.writer)) {
				model.stop()
			}
			SummaryTextBlocks(text: SummaryTextContent(writing: writing))
				.accessibilityAddTraits(.updatesFrequently)
			SummaryAnimatedSymbol(name: "ellipsis")
				.foregroundStyle(Color.secondary)
				.accessibilityHidden(true)
		}
	}
}
