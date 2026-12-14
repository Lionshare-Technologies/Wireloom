//
//  SummaryState.swift
//  Wireloom
//
//  What the AI Summary panel shows for one scope of the current article
//  (design 5 and 6). `StorySummaryController.state(for:article:)` returns a
//  `SummaryScopeState`; every value here is plain data, and the words for it
//  come from `StorySummaryStrings`.
//

import Foundation
import StoryKit
import StorySummarizer

/// One of the two summaries an article can have.
enum SummaryTarget: Hashable, Sendable {
	/// The article's own summary.
	case article(ArticleKey)
	/// The summary of the article's story, by story ID.
	case story(String)

	var scope: SummaryScope {
		switch self {
		case .article:
			.article
		case .story:
			.story
		}
	}
}

/// Who wrote, or is writing, a summary. A stored summary keeps the writer
/// that wrote it, whatever the current choice is (design 5.8).
enum SummaryWriter: Hashable, Sendable {
	/// Apple's on-device model.
	case onDevice
	/// Apple's model on Private Cloud Compute.
	case privateCloudCompute
	/// Claude. The name is the model's product name, such as "Claude Opus
	/// 5.5", or its stored ID when this version does not know the model.
	case claude(modelName: String)

	var provider: SummaryProvider {
		switch self {
		case .onDevice:
			.onDevice
		case .privateCloudCompute:
			.privateCloudCompute
		case .claude:
			.claude
		}
	}

	/// The writer of a stored summary, from its provider and model identifiers.
	init(providerIdentifier: String, modelIdentifier: String) {
		switch SummaryProvider(rawValue: providerIdentifier) {
		case .onDevice:
			self = .onDevice
		case .privateCloudCompute:
			self = .privateCloudCompute
		case .claude, nil:
			self = .claude(modelName: SummaryModel(rawValue: modelIdentifier)?.displayName ?? modelIdentifier)
		}
	}
}

/// Where one source is: while the sources are read, and afterwards in the
/// Sources card.
enum SummarySourceRowState: Hashable, Sendable {
	/// Waiting for a free slot (four pages load at once). Shows a spinner too.
	case waiting
	/// Its page is loading. Shows a spinner.
	case reading
	/// Read in full. Shows a checkmark while reading; nothing in the card.
	case read
	/// Its feed excerpt was used: "Excerpt only", or "Feed text" when the
	/// summary works only from feed text (`SummarySourceRow.isFromFeedTextOnly`).
	case excerptOnly
	/// Left out: "Not read".
	case notRead

	init(_ status: SummarySourceReadStatus) {
		switch status {
		case .read:
			self = .read
		case .excerptOnly:
			self = .excerptOnly
		case .notRead:
			self = .notRead
		}
	}

	/// True while the page is still to be read.
	var isLoading: Bool {
		self == .waiting || self == .reading
	}
}

/// One source of a summary: a row of the reading list and of the Sources card.
struct SummarySourceRow: Hashable, Sendable, Identifiable {

	/// The article from this source that the summary reads.
	let id: ArticleKey
	/// The feed's name.
	let sourceName: String
	/// The source's lean position, or nil when it is unlabelled.
	let leanPosition: LeanScalePosition?
	/// The article being read: its row shows "This article" instead of a chevron.
	let isCurrentArticle: Bool
	var state: SummarySourceRowState
	/// The summary was, or is being, written only from feed text because Use
	/// Reader View Text is off: its `.excerptOnly` reads "Feed text", not
	/// "Excerpt only", since no page was meant to be read.
	var isFromFeedTextOnly = false

	/// Left, Center or Right; nil when unlabelled.
	var side: CoverageSide? {
		leanPosition?.side
	}
}

/// A counted stage: "Reading sources… 3 of 6", "Summarizing sources… 3 of 6".
struct SummaryStageProgress: Hashable, Sendable {
	let completed: Int
	let total: Int

	/// From 0 to 1, for a linear progress view.
	var fraction: Double {
		total > 0 ? Double(completed) / Double(total) : 0
	}
}

/// The reading state (design 5.2).
struct SummaryReadingState: Hashable, Sendable {
	let scope: SummaryScope
	/// Story scope: one row per source, in the order the summary will credit
	/// them. Article scope: the article's own row.
	let sources: [SummarySourceRow]
	/// Pages finished, of all pages.
	var readingProgress: SummaryStageProgress {
		SummaryStageProgress(completed: sources.count(where: { !$0.state.isLoading }), total: sources.count)
	}
	/// On the device, the second counted stage once it has started:
	/// "Summarizing sources… %d of %d". Nil before it and for other providers.
	let condensingProgress: SummaryStageProgress?
}

/// The writing state (design 5.3): the summary so far, in its final layout.
struct SummaryWritingState: Hashable, Sendable {
	let scope: SummaryScope
	let writer: SummaryWriter
	/// What has been written so far. Sections appear when their first word arrives.
	let output: SummaryOutput
	let sources: [SummarySourceRow]
}

/// A notice at the top of a scope's content (design 6).
enum SummaryNotice: Hashable, Sendable {
	/// Sources joined the story after the summary. Has Update.
	case sourcesJoined(count: Int)
	/// Most of the summarized articles have left the story. Has Update.
	case storyChanged
	/// The article was updated after the summary. Has Update.
	case articleUpdated
	/// A summary stored by an earlier version, from headlines and excerpts. Has Update.
	case earlierVersion
	/// Written only from feed text, and Use Reader View Text has been turned
	/// on since. Has Update, which writes it again with Reader View text.
	case writtenFromFeedTextOnly
	/// Story: some sources were not read in full.
	case sourcesNotFullyRead(count: Int, total: Int)
	/// Article: the page could not be read, so the feed's text was used.
	case articleFromFeedText
	/// Text was cut at the length cap.
	case coversFirstPart
	/// Low Data Mode was on, so no page was loaded.
	case lowDataMode
	/// The story had more sources than the limit.
	case coversSomeSources(covered: Int, total: Int)

	/// Out-of-date notices are tinted orange and have an Update button.
	var isOutOfDate: Bool {
		switch self {
		case .sourcesJoined, .storyChanged, .articleUpdated, .earlierVersion, .writtenFromFeedTextOnly:
			true
		case .sourcesNotFullyRead, .articleFromFeedText, .coversFirstPart, .lowDataMode, .coversSomeSources:
			false
		}
	}

	/// Whether the notice has an Update button, which is Summarize Again.
	var hasUpdateButton: Bool {
		isOutOfDate
	}

	/// The SF Symbol at its leading edge.
	var symbolName: String {
		switch self {
		case .sourcesJoined, .storyChanged, .articleUpdated, .earlierVersion, .writtenFromFeedTextOnly:
			"arrow.triangle.2.circlepath"
		case .coversFirstPart:
			"scissors"
		case .sourcesNotFullyRead, .articleFromFeedText, .lowDataMode, .coversSomeSources:
			"exclamationmark.circle"
		}
	}
}

/// A finished summary, just written or stored (design 5.4, 5.5, 5.7, 5.8).
struct SummaryDisplay: Hashable, Sendable {
	let scope: SummaryScope
	/// The summary in parts. Empty for a summary from an earlier version.
	let output: SummaryOutput
	/// A summary from an earlier version: its plain paragraphs. Empty otherwise.
	let earlierVersionParagraphs: [String]
	let writer: SummaryWriter
	let dateCreated: Date
	/// Story: the Sources card's rows, in credited order. Article: its one row.
	let sources: [SummarySourceRow]
	let notices: [SummaryNotice]
	/// Sources read in full, and sources from their feed excerpt.
	let readCount: Int
	let excerptCount: Int
	/// How many of Left, Center and Right have a source that was read.
	let readSideCount: Int
	/// True for a summary just written (it may animate in); false for a
	/// stored one, which appears at once.
	let isNew: Bool
	/// "Limited source text.": written only from feed text, some of it short,
	/// and Use Reader View Text is still off. Replaces the notices that say
	/// the same thing. Nil otherwise.
	var incompleteDataWarning: SummaryIncompleteDataWarning?
	/// Use Reader View Text is off, so the warning's Use Reader View Text…
	/// button can be offered.
	var canOfferReaderViewText = false
	/// Written only from feed text, and Use Reader View Text is on now: the
	/// `.writtenFromFeedTextOnly` notice's Update (Summarize Again) writes it
	/// again with Reader View text. Never rewritten by itself.
	var canRewriteWithReaderViewText = false

	/// Story: whether How Coverage Differs shows side rows, rather than
	/// "The coverage does not differ in a meaningful way."
	var showsSideRows: Bool {
		output.showsSideRows(readSideCount: readSideCount)
	}

	/// The sides that get a row, in the order Left, Center, Right.
	var sidesWithRows: [LeanSide] {
		showsSideRows ? output.sidesWithText : []
	}

	/// The sources on one side, for a side row's list of names.
	func sources(on side: CoverageSide) -> [SummarySourceRow] {
		sources.filter { $0.side == side && $0.state != .notRead }
	}

	var isEarlierVersion: Bool {
		!earlierVersionParagraphs.isEmpty
	}
}

/// What the idle state shows (design 5.1, 5.1b).
struct SummaryIdleState: Hashable, Sendable {
	let scope: SummaryScope
	/// The choice in effect: Local, Private Cloud Compute or Claude.
	let choice: SummaryProviderChoice
	/// Story: the story's sources, and how many of them a summary reads
	/// (fewer when the story has more than Sources per Story). 1 and 1 for an article.
	let sourceCount: Int
	let readSourceCount: Int
	/// Claude: the model for this scope.
	let modelName: String?
	/// Set after Stop.
	let stopNote: SummaryStopNote?
	/// True when the one-time confirmation (design 5.1b) is shown instead.
	let isConfirmation: Bool
	/// Private Cloud Compute: today's limit is close (design 9b.3).
	let isCloseToDailyLimit: Bool
	/// "Limited source text.": Use Reader View Text is off and the feed text
	/// of at least one source this summary would read is short. Worked out
	/// from the feed text already stored, with no network; nil until then.
	var incompleteDataWarning: SummaryIncompleteDataWarning?
	/// Use Reader View Text is off, so the warning's Use Reader View Text…
	/// button can be offered.
	var canOfferReaderViewText = false
}

/// The extra line after Stop (design 5.1).
enum SummaryStopNote: Hashable, Sendable {
	/// "Stopped. Nothing was written."
	case nothingWritten
	/// "Stopped before anything was sent." Stop came while pages were still
	/// being read with Claude or Private Cloud Compute.
	case stoppedBeforeSent
}

/// A button on the error layout (design 5.6).
enum SummaryFailureAction: Hashable, Sendable {
	/// Open Stories Settings.
	case openSettings
	/// Try Again: Summarize Again for the same scope.
	case tryAgain
	/// Open in Browser: the article's page.
	case openInBrowser
	/// Summarize Article: from a story that could not be read.
	case summarizeArticle
	/// See Options: the system's options for Private Cloud Compute's limit.
	case seeOptions
	/// Summarize on This Device: this one request on the on-device model.
	case summarizeOnThisDevice
}

/// A summary that could not be made (design 5.6). Its words and symbol
/// come from `StorySummaryStrings.failureContent(for:)`.
struct SummaryFailure: Hashable, Sendable {
	let scope: SummaryScope
	let error: StorySummaryError
	/// The provider that was asked, so a message never names one that was not.
	let provider: SummaryProvider
	/// Claude: the model's name, for "Model Not Available".
	let modelName: String?
	/// Whether the on-device model can be used, for "Summarize on This Device".
	let isLocalAvailable: Bool
}

/// The state of one scope of the current article.
enum SummaryScopeState: Hashable, Sendable {
	/// Summaries are Disabled. The panel cannot be opened.
	case disabled
	/// The stored summary is being looked up; it takes a moment. Show nothing.
	case checking
	/// Nothing running, nothing stored; or after Stop; or the confirmation.
	case idle(SummaryIdleState)
	/// Reading pages, and on the device condensing them.
	case reading(SummaryReadingState)
	/// The summary is being written.
	case writing(SummaryWritingState)
	/// A finished or stored summary.
	case done(SummaryDisplay)
	/// The last request failed; or Claude has no key, or Local cannot be used.
	case failed(SummaryFailure)

	/// True while reading or writing: Stop is shown.
	var isWorking: Bool {
		switch self {
		case .reading, .writing:
			true
		case .disabled, .checking, .idle, .done, .failed:
			false
		}
	}
}
