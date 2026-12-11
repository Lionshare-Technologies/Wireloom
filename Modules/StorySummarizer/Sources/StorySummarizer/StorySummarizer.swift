//
//  StorySummarizer.swift
//  StorySummarizer
//

import Foundation
import StoryKit

/// What happens while a summary is written.
public enum SummaryGenerationEvent: Sendable, Hashable {
	/// On the device, long text is first condensed in parts: `completed` of
	/// `total` sources (story) or parts (article) are done (design 9.2).
	case condensing(completed: Int, total: Int)
	/// The reply so far: the whole text, not just the new part.
	case writing(String)
}

/// Called on the main actor for each event while a summary is written.
public typealias SummaryEventHandler = @MainActor @Sendable (SummaryGenerationEvent) -> Void

/// A finished summary.
public struct SummaryGenerationResult: Sendable, Hashable {
	/// The summary as line-tagged text, as it is stored.
	public let taggedText: String
	public let output: SummaryOutput
	/// True when some text was cut at a length cap, so the summary covers
	/// only the first part of it (design 6.2).
	public let wasShortened: Bool
	/// Sources left out on the device because the story did not fit the
	/// context window (Technotes/CoverageGapsDesign.md 9.4). The summary
	/// does not credit them.
	public let omittedArticleKeys: [ArticleKey]

	public init(taggedText: String, output: SummaryOutput, wasShortened: Bool, omittedArticleKeys: [ArticleKey] = []) {
		self.taggedText = taggedText
		self.output = output
		self.wasShortened = wasShortened
		self.omittedArticleKeys = omittedArticleKeys
	}
}

/// Writes one summary: with Claude and the user's own API key, with the
/// model on this device, or with Private Cloud Compute (a stub for now).
/// Which one runs is decided by the client the summarizer is made with and
/// the method called; the app (`StorySummaryController`) decides whether a
/// request may be made at all.
public struct StorySummarizer: Sendable {

	private let client: any StorySummaryClient

	public init(client: any StorySummaryClient = AnthropicMessagesClient()) {
		self.client = client
	}

	/// A summarizer that uses Apple's on-device model and never the network.
	public static func onDevice() -> StorySummarizer {
		StorySummarizer(client: OnDeviceSummaryClient())
	}

	/// A summarizer for Private Cloud Compute. STUB: it always fails with
	/// `.privateCloudComputeUnavailable` (see `PrivateCloudSummaryClient`).
	public static func privateCloudCompute() -> StorySummarizer {
		StorySummarizer(client: PrivateCloudSummaryClient())
	}

	// MARK: Claude

	/// A summary from Claude, streamed.
	///
	/// Throws `StorySummaryError.noAPIKey` without sending anything when
	/// `apiKey` is blank, and `.nothingToSummarize` when `input` has no text.
	public func summarize(_ input: SummaryInput, model: SummaryModel, apiKey: String, limits: SummaryLimits, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedAPIKey.isEmpty else {
			throw StorySummaryError.noAPIKey
		}
		let usableInput = try Self.checked(input)
		let prepared = SummaryPrompt.prepared(for: usableInput, limits: limits, style: .full)
		let request = SummaryRequest(model: model, systemPrompt: prepared.instructions, userMessage: prepared.userMessage, maximumOutputTokens: limits.maximumOutputTokens)
		let text = try await streamedText(for: request, apiKey: trimmedAPIKey, onEvent: onEvent)
		return try Self.result(from: text, wasShortened: prepared.wasShortened)
	}

	// MARK: Private Cloud Compute

	/// A summary from Private Cloud Compute, with the same prompts and output
	/// as Claude. STUB: the client always fails (see `PrivateCloudSummaryClient`).
	public func summarizeWithPrivateCloudCompute(_ input: SummaryInput, limits: SummaryLimits, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let usableInput = try Self.checked(input)
		let prepared = SummaryPrompt.prepared(for: usableInput, limits: limits, style: .full)
		let request = SummaryRequest(model: nil, systemPrompt: prepared.instructions, userMessage: prepared.userMessage, maximumOutputTokens: limits.maximumOutputTokens)
		let text = try await streamedText(for: request, apiKey: "", onEvent: onEvent)
		return try Self.result(from: text, wasShortened: prepared.wasShortened)
	}

	// MARK: On the device

	/// A summary from the on-device model. It needs no key and gives the
	/// client none.
	///
	/// Text that does not fit the model's 4,096-token window is handled in
	/// stages (design 9.2): a story's sources (at most six) are each condensed
	/// to about 60 words in a session of their own, then a final session
	/// writes the summary from those notes; an article longer than 6,000
	/// characters is condensed the same way in up to four parts. A part that
	/// still does not fit is tried once more at half its length.
	///
	/// Throws `.nothingToSummarize` when `input` has no text, and
	/// `.onDeviceModelUnavailable` when the model cannot be used.
	public func summarizeOnDevice(_ input: SummaryInput, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let usableInput = try Self.checked(input)
		switch usableInput.scope {
		case .article:
			return try await summarizeArticleOnDevice(usableInput.sources[0], onEvent: onEvent)
		case .story:
			return try await summarizeStoryOnDevice(usableInput.sources, gap: usableInput.gap, onEvent: onEvent)
		}
	}
}

// MARK: - Private

private extension StorySummarizer {

	/// Texts this short are used as notes as they are, without a session.
	static let condensingThreshold = 400

	/// `input` with only its usable sources. Throws `.nothingToSummarize`
	/// when there is nothing to write from.
	static func checked(_ input: SummaryInput) throws -> SummaryInput {
		let sources = input.usableSources
		switch input.scope {
		case .article:
			guard !sources.isEmpty else {
				throw StorySummaryError.nothingToSummarize
			}
		case .story:
			guard sources.count >= SummaryScope.minimumStorySourceCount else {
				throw StorySummaryError.nothingToSummarize
			}
		}
		return SummaryInput(scope: input.scope, sources: sources, gap: input.gap)
	}

	static func result(from text: String, wasShortened: Bool, omittedArticleKeys: [ArticleKey] = []) throws -> SummaryGenerationResult {
		let output = SummaryOutputParser.parse(text)
		// A reply without a lead is incomplete (design 9.3).
		guard output.hasLead else {
			throw StorySummaryError.emptyResponse
		}
		return SummaryGenerationResult(taggedText: output.taggedText, output: output, wasShortened: wasShortened, omittedArticleKeys: omittedArticleKeys)
	}

	/// The reply to `request`, streamed when the client can. When a stream
	/// could not start, asks once more without streaming.
	func streamedText(for request: SummaryRequest, apiKey: String, onEvent: SummaryEventHandler) async throws -> String {
		var latestText = ""
		do {
			for try await textSoFar in client.streamedSummary(for: request, apiKey: apiKey) {
				latestText = textSoFar
				await onEvent(.writing(textSoFar))
			}
		} catch StorySummaryError.streamingUnavailable where latestText.isEmpty {
			try Task.checkCancellation()
			let text = try await client.summary(for: request, apiKey: apiKey)
			await onEvent(.writing(text))
			return text
		}
		// A cancelled stream ends without an error.
		try Task.checkCancellation()
		return latestText
	}

	func summarizeArticleOnDevice(_ article: SummaryArticle, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let limits = SummaryLimits.onDevice
		let text = SummaryText.normalized(article.bodyText)

		if text.count <= SummaryLimits.onDevicePartLength {
			let message = SummaryPrompt.articleMessage(for: article, text: text, headlineLength: limits.maximumHeadlineLength, isNotes: false)
			let request = SummaryRequest(model: nil, systemPrompt: SummaryPrompt.onDeviceArticleInstructions, userMessage: message, maximumOutputTokens: limits.maximumOutputTokens)
			do {
				let reply = try await streamedText(for: request, apiKey: "", onEvent: onEvent)
				return try Self.result(from: reply, wasShortened: false)
			} catch StorySummaryError.contextWindowExceeded {
				// Too dense for one session: fall through to parts of half the size.
				return try await summarizeArticleOnDeviceInParts(article, text: text, partLength: SummaryLimits.onDevicePartLength / 2, onEvent: onEvent)
			}
		}
		return try await summarizeArticleOnDeviceInParts(article, text: text, partLength: SummaryLimits.onDevicePartLength, onEvent: onEvent)
	}

	func summarizeArticleOnDeviceInParts(_ article: SummaryArticle, text: String, partLength: Int, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let limits = SummaryLimits.onDevice
		let split = SummaryText.parts(of: text, partLength: partLength, maximumParts: SummaryLimits.onDeviceMaximumParts)
		let parts = split.parts
		var notes = [String]()
		await onEvent(.condensing(completed: 0, total: parts.count))
		for (index, part) in parts.enumerated() {
			let note = try await condensedNotes(headline: article.headline, text: part)
			notes.append(note)
			await onEvent(.condensing(completed: index + 1, total: parts.count))
		}

		let joinedNotes = notes.joined(separator: "\n")
		let message = SummaryPrompt.articleMessage(for: article, text: joinedNotes, headlineLength: limits.maximumHeadlineLength, isNotes: true)
		let request = SummaryRequest(model: nil, systemPrompt: SummaryPrompt.onDeviceArticleInstructions, userMessage: message, maximumOutputTokens: limits.maximumOutputTokens)
		let reply = try await streamedText(for: request, apiKey: "", onEvent: onEvent)
		return try Self.result(from: reply, wasShortened: split.wasCut)
	}

	func summarizeStoryOnDevice(_ articles: [SummaryArticle], gap: SummaryGapContext?, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let limits = SummaryLimits.onDevice
		let sources = Array(articles.prefix(limits.maximumSources))
		var notes = [String]()
		var wasShortened = false
		await onEvent(.condensing(completed: 0, total: sources.count))
		for (index, source) in sources.enumerated() {
			let cutText = SummaryText.cut(source.bodyText, toLength: limits.maximumTextPerSource)
			wasShortened = wasShortened || cutText.wasCut
			let note = try await condensedNotes(headline: source.headline, text: cutText.text)
			notes.append(note)
			await onEvent(.condensing(completed: index + 1, total: sources.count))
		}

		// The final session must fit the context window (design 9.4): the
		// notes are shortened evenly, then sources dropped from the largest
		// side. When the model still finds it too large, once more at half the budget.
		let instructions = SummaryPrompt.instructionsForStory(style: .onDevice, gap: gap)
		do {
			return try await finalStorySession(sources: sources, notes: notes, instructions: instructions, budget: OnDeviceStoryFit.characterBudget, wasShortened: wasShortened, onEvent: onEvent)
		} catch StorySummaryError.contextWindowExceeded {
			return try await finalStorySession(sources: sources, notes: notes, instructions: instructions, budget: OnDeviceStoryFit.characterBudget / 2, wasShortened: wasShortened, onEvent: onEvent)
		}
	}

	func finalStorySession(sources: [SummaryArticle], notes: [String], instructions: String, budget: Int, wasShortened: Bool, onEvent: SummaryEventHandler) async throws -> SummaryGenerationResult {
		let limits = SummaryLimits.onDevice
		let fit = OnDeviceStoryFit.fitted(sources: sources, notes: notes, instructions: instructions, budget: budget, headlineLength: limits.maximumHeadlineLength)
		let message = SummaryPrompt.storyMessage(for: fit.sources, texts: fit.notes, headlineLength: limits.maximumHeadlineLength, areNotes: true)
		let request = SummaryRequest(model: nil, systemPrompt: instructions, userMessage: message, maximumOutputTokens: limits.maximumOutputTokens)
		let reply = try await streamedText(for: request, apiKey: "", onEvent: onEvent)
		let omittedKeys = fit.omittedSources.compactMap(\.articleKey)
		return try Self.result(from: reply, wasShortened: wasShortened || fit.wasShortened, omittedArticleKeys: omittedKeys)
	}

	/// About 60 words of notes on `text`, from a session of its own. Short
	/// text is its own note. Text that does not fit is tried once at half length.
	func condensedNotes(headline: String, text: String) async throws -> String {
		guard text.count > Self.condensingThreshold else {
			return text
		}
		do {
			return try await condensed(headline: headline, text: text)
		} catch StorySummaryError.contextWindowExceeded {
			let half = SummaryText.cut(text, toLength: text.count / 2)
			return try await condensed(headline: headline, text: half.text)
		}
	}

	func condensed(headline: String, text: String) async throws -> String {
		let request = SummaryRequest(model: nil, systemPrompt: SummaryPrompt.onDeviceCondenseInstructions, userMessage: SummaryPrompt.condenseMessage(headline: headline, text: text), maximumOutputTokens: SummaryPrompt.condensedNoteWordCount * 3)
		let note = try await client.summary(for: request, apiKey: "")
		return SummaryText.normalized(note).replacingOccurrences(of: "\n", with: " ")
	}
}
