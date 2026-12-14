//
//  CoverageGapAIState.swift
//  Wireloom
//
//  What the Coverage Gap panel's What the Coverage Emphasises section shows
//  (Technotes/CoverageGapsDesign.md 9.4 and 9.5). The comparison is the
//  story summary's GAP: line, so every state comes from the story scope of
//  `StorySummaryController`; the words come from `CoverageGapStrings` and,
//  for errors and progress, `StorySummaryStrings`.
//

import Foundation
import StorySummarizer

/// Nothing stored and nothing running: the Compare Coverage with AI button
/// and its provider line.
struct CoverageGapAIIdle: Hashable, Sendable {
	let choice: SummaryProviderChoice
	/// Claude: the story model's name, such as "Claude Opus 5.5".
	let modelName: String?
	/// Set after Stop.
	let stopNote: SummaryStopNote?
	/// "Limited source text.", with the analysis wording: Use Reader View
	/// Text is off and some source's feed text is short.
	var incompleteDataWarning: SummaryIncompleteDataWarning?
	/// Use Reader View Text is off, so Use Reader View Text… can be offered.
	var canOfferReaderViewText = false

	/// "Uses Claude Opus 5.5 with your API key." / "On this device." / "On Apple’s Private Cloud Compute."
	var providerLine: String {
		CoverageGapStrings.aiProviderLine(choice: choice, modelName: modelName)
	}
}

enum CoverageGapAIState: Hashable, Sendable {
	/// Summaries are Disabled: the section is hidden; Headlines by Side and
	/// Words and Names remain.
	case hidden
	/// The stored summary is being looked up. Show nothing yet.
	case checking
	/// No summary stored: Compare Coverage with AI and the provider line.
	case notStarted(CoverageGapAIIdle)
	/// The AI Summary's one-time confirmation (design 5.1b) comes first. Its
	/// button calls `confirmFullTextAndCompareCoverage(article:)`.
	case confirmation(SummaryIdleState)
	/// The choice cannot be used now: Claude without a key ("Add an
	/// Anthropic API key in Settings › Stories to use Claude." with Stories
	/// Settings…), or the on-device model or Private Cloud Compute
	/// unavailable (the AI Summary's unavailable reason). Nothing was sent.
	case unavailable(SummaryFailure)
	/// Reading sources, and on the device condensing them, with Stop.
	case reading(SummaryReadingState)
	/// Writing; `output.gap` streams in. With Stop.
	case writing(SummaryWritingState)
	/// A summary with a comparison: the line, the attribution, and Open AI Summary.
	case done(gap: String, display: SummaryDisplay)
	/// A stored summary written without a comparison: "This story’s summary
	/// was written without a comparison." and Compare Coverage with AI,
	/// which replaces it.
	case writtenWithoutComparison(SummaryDisplay)
	/// The summary just written has no comparison, or the story did not fit
	/// the on-device model: "No AI comparison was written for this story."
	/// and Try Again.
	case noComparisonWritten
	/// The request failed: the AI Summary's error content.
	case failed(SummaryFailure)

	/// True while reading or writing: Stop is shown.
	var isWorking: Bool {
		switch self {
		case .reading, .writing:
			true
		case .hidden, .checking, .notStarted, .confirmation, .unavailable, .done, .writtenWithoutComparison, .noComparisonWritten, .failed:
			false
		}
	}

	/// "Limited source text." for the section: before anything is written,
	/// from the feed text; once written, from what the summary was written
	/// from. Nil when Use Reader View Text is on or no source is short.
	var incompleteDataWarning: SummaryIncompleteDataWarning? {
		switch self {
		case .notStarted(let idle):
			idle.incompleteDataWarning
		case .done(_, let display), .writtenWithoutComparison(let display):
			display.incompleteDataWarning
		case .hidden, .checking, .confirmation, .unavailable, .reading, .writing, .noComparisonWritten, .failed:
			nil
		}
	}

	/// The comparison so far while writing, or when done.
	var gapText: String? {
		switch self {
		case .writing(let writing):
			writing.output.gap
		case .done(let gap, _):
			gap
		case .hidden, .checking, .notStarted, .confirmation, .unavailable, .reading, .writtenWithoutComparison, .noComparisonWritten, .failed:
			nil
		}
	}
}
