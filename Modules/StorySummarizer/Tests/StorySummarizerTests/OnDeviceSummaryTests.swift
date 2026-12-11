//
//  OnDeviceSummaryTests.swift
//  StorySummarizerTests
//
//  Everything about on-device summaries that does not need the real model:
//  the limits, the prompt, the error mapping, the choice of provider, and
//  how the client handles availability, through a fake generator.
//

import Foundation
import Synchronization
import Testing
import StoryKit
@testable import StorySummarizer

/// A generator that records what it is asked and answers as it is told to.
private final class FakeGenerator: OnDeviceTextGenerator {

	struct Call: Sendable {
		let instructions: String
		let prompt: String
	}

	enum Answer: Sendable {
		case text(String)
		case failure(any Error)
	}

	let availability: OnDeviceModelAvailability
	private let answer: Answer
	private let recordedCalls = Mutex<[Call]>([])

	init(availability: OnDeviceModelAvailability = .available, answer: Answer = .text("Summary")) {
		self.availability = availability
		self.answer = answer
	}

	var calls: [Call] {
		recordedCalls.withLock { $0 }
	}

	func text(instructions: String, prompt: String) async throws -> String {
		recordedCalls.withLock { $0.append(Call(instructions: instructions, prompt: prompt)) }
		switch answer {
		case .text(let text):
			return text
		case .failure(let error):
			throw error
		}
	}
}

/// Stand-ins for the system's error types, which have the same case names.
private enum GenerationError: Error {
	case exceededContextWindowSize(String)
	case guardrailViolation(String)
	case assetsUnavailable(String)
	case rateLimited(String)
	case decodingFailure(String)
}

private enum LanguageModelError: Error {
	case contextSizeExceeded(Int)
	case refusal(Int)
	case unsupportedLanguageOrLocale(Int)
	case timeout(Int)
}

private struct UnreadableError: Error {
}

private let onDeviceRequest = SummaryRequest(model: nil, systemPrompt: "Instructions", userMessage: "Articles")

// MARK: - Limits

@Suite struct OnDeviceLimitsTests {

	/// One source for each of the five lean positions, and one unlabelled.
	@Test func onDeviceLimitsLeaveRoomForEverySide() {
		let positionCount = LeanAxis.builtInAxis(withID: LeanAxis.political5ID)?.positions.count ?? 0
		#expect(positionCount == 5)
		#expect(SummaryLimits.onDevice.maximumSources >= positionCount + 1)
	}

	@Test func aLargeStoryKeepsEverySideWithinTheOnDeviceLimit() throws {
		var members = [StoryMember]()
		var leanLabels = [String: LeanLabel]()
		for index in 0..<8 {
			members.append(makeMember("left-\(index)", feedID: "left-\(index)", date: hoursBefore(Double(30 - index))))
			leanLabels["left-\(index)"] = label("left")
		}
		members.append(makeMember("center-0", feedID: "center-0", date: hoursBefore(3)))
		leanLabels["center-0"] = label("center")
		members.append(makeMember("right-0", feedID: "right-0", date: hoursBefore(2)))
		leanLabels["right-0"] = label("right")
		members.append(makeMember("none-0", feedID: "none-0", date: hoursBefore(1)))
		let story = try #require(Story(id: "story", members: members))

		let limit = SummaryLimits.onDevice.maximumSources
		let articles = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: limit)

		#expect(articles.count == limit)
		#expect(articles.contains { $0.leanName == "Left" })
		#expect(articles.contains { $0.leanName == "Center" })
		#expect(articles.contains { $0.leanName == "Right" })
		#expect(articles.contains { $0.leanName == nil })
	}

	/// The final story session, with six sources of 60-word notes and the
	/// instructions, stays well inside the 4,096-token window.
	@Test func theFinalStorySessionFitsTheContextWindow() {
		let note = String(repeating: "word ", count: 60)
		var articles = [SummaryArticle]()
		for index in 0..<SummaryLimits.onDevice.maximumSources {
			articles.append(makeArticle("A News Source Name \(index)", positionID: "lean-right", headline: String(repeating: "Headline ", count: 30)))
		}
		let message = SummaryPrompt.storyMessage(for: articles, texts: Array(repeating: note, count: articles.count), headlineLength: SummaryLimits.onDevice.maximumHeadlineLength, areNotes: true)
		let characterCount = SummaryPrompt.onDeviceStoryInstructions.count + message.count
		let tokenEstimate = (characterCount + 2) / 3 + SummaryLimits.onDevice.maximumOutputTokens

		#expect(tokenEstimate <= 3_000)
		#expect(message.contains("<notes>"))
	}
}

// MARK: - Errors

@Suite struct OnDeviceErrorMappingTests {

	@Test func everyFailureHasASummaryError() {
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .contextWindowExceeded) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .guardrailViolation) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .refusal) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .assetsUnavailable) == .onDeviceModelUnavailable(.modelNotReady))
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .unsupportedLanguageOrLocale) == .unsupportedLanguage)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .rateLimited) == .rateLimited(retryAfter: nil))
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .other) == .onDeviceFailure)
	}

	@Test func failuresAreReadFromCaseNames() {
		#expect(OnDeviceErrorMapping.failure(named: "GenerationError exceededContextWindowSize") == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.failure(named: "LanguageModelError contextSizeExceeded") == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.failure(named: "guardrailViolation") == .guardrailViolation)
		#expect(OnDeviceErrorMapping.failure(named: "refusal") == .refusal)
		#expect(OnDeviceErrorMapping.failure(named: "SystemLanguageModel.Error assetsUnavailable") == .assetsUnavailable)
		#expect(OnDeviceErrorMapping.failure(named: "unsupportedLanguageOrLocale") == .unsupportedLanguageOrLocale)
		#expect(OnDeviceErrorMapping.failure(named: "rateLimited") == .rateLimited)
		#expect(OnDeviceErrorMapping.failure(named: "concurrentRequests") == .other)
		#expect(OnDeviceErrorMapping.failure(named: "") == .other)
	}

	@Test func errorsOfUnknownTypesAreReadByName() {
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.exceededContextWindowSize("details")) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.guardrailViolation("details")) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.assetsUnavailable("details")) == .onDeviceModelUnavailable(.modelNotReady))
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.rateLimited("details")) == .rateLimited(retryAfter: nil))
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.decodingFailure("details")) == .onDeviceFailure)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.contextSizeExceeded(1)) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.refusal(1)) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.unsupportedLanguageOrLocale(1)) == .unsupportedLanguage)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.timeout(1)) == .onDeviceFailure)
		#expect(OnDeviceErrorMapping.summaryError(for: UnreadableError()) == .onDeviceFailure)
	}
}

// MARK: - Provider choice

@Suite struct SummaryProviderChoiceTests {

	@Test func theStandardChoiceFollowsTheOnDeviceModel() {
		#expect(SummaryProviderChoice.standard(isOnDeviceModelAvailable: true) == .local)
		#expect(SummaryProviderChoice.standard(isOnDeviceModelAvailable: false) == .claude)
		#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: nil, isOnDeviceModelAvailable: true) == .local)
		#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: nil, isOnDeviceModelAvailable: false) == .claude)
	}

	/// Whoever turned the earlier switch on or off keeps that choice.
	@Test func theEarlierSwitchIsKept() {
		for isOnDeviceModelAvailable in [true, false] {
			#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: true, isOnDeviceModelAvailable: isOnDeviceModelAvailable) == .claude)
			#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: false, isOnDeviceModelAvailable: isOnDeviceModelAvailable) == .disabled)
		}
	}

	@Test func aStoredChoiceWins() {
		for choice in SummaryProviderChoice.allCases {
			for legacyIsEnabled in [nil, true, false] {
				for isOnDeviceModelAvailable in [true, false] {
					let resolved = SummaryProviderChoice.resolved(storedChoice: choice.rawValue, legacyIsEnabled: legacyIsEnabled, isOnDeviceModelAvailable: isOnDeviceModelAvailable)
					#expect(resolved == choice)
				}
			}
		}
		// Local stays the choice when its model is not available: nothing falls back to Claude.
		#expect(SummaryProviderChoice.resolved(storedChoice: "local", legacyIsEnabled: true, isOnDeviceModelAvailable: false) == .local)
	}

	@Test func anUnreadableStoredChoiceIsIgnored() {
		#expect(SummaryProviderChoice.resolved(storedChoice: "something else", legacyIsEnabled: false, isOnDeviceModelAvailable: true) == .disabled)
		#expect(SummaryProviderChoice.resolved(storedChoice: "", legacyIsEnabled: nil, isOnDeviceModelAvailable: false) == .claude)
	}

	/// Private Cloud Compute is hidden in builds without its condition, and
	/// a stored choice of it is ignored there.
	@Test func privateCloudComputeIsHiddenUnlessBuilt() {
		#expect(!PrivateCloudComputeSupport.isBuilt)
		#expect(!SummaryProviderChoice.allCases.contains(.privateCloudCompute))
		#expect(SummaryProviderChoice.resolved(storedChoice: "privateCloudCompute", legacyIsEnabled: nil, isOnDeviceModelAvailable: true) == .local)
		#expect(SummaryProviderChoice.privateCloudCompute.provider == .privateCloudCompute)
		#expect(SummaryProviderChoice.privateCloudCompute.sendsTextOffDevice)
		#expect(SummaryProviderChoice.claude.usesReadingLimits)
		#expect(!SummaryProviderChoice.local.usesReadingLimits)
	}

	@Test func choicesMapToProviders() {
		#expect(SummaryProviderChoice.local.provider == .onDevice)
		#expect(SummaryProviderChoice.claude.provider == .claude)
		#expect(SummaryProviderChoice.disabled.provider == nil)
	}

	/// These are stored, in the settings and with each summary.
	@Test func storedValuesDoNotChange() {
		#expect(SummaryProviderChoice.allCases.map(\.rawValue) == ["local", "claude", "disabled"])
		#expect(SummaryProvider.onDevice.rawValue == "apple-on-device")
		#expect(SummaryProvider.claude.rawValue == "anthropic")
		#expect(SummaryProvider.privateCloudCompute.rawValue == "apple-private-cloud-compute")
		#expect(PrivateCloudComputeSupport.modelIdentifier == "apple-afm-cloud")
		#expect(OnDeviceSummaryModel.modelIdentifier == "apple-system-language-model")
		#expect(SummaryModel(rawValue: OnDeviceSummaryModel.modelIdentifier) == nil)
	}
}

// MARK: - Availability and the client

@Suite struct OnDeviceSummaryClientTests {

	@Test func availabilityReportsItsReason() {
		#expect(OnDeviceModelAvailability.available.isAvailable)
		#expect(OnDeviceModelAvailability.available.unavailableReason == nil)
		for reason in OnDeviceModelUnavailableReason.allCases {
			let availability = OnDeviceModelAvailability.unavailable(reason)
			#expect(!availability.isAvailable)
			#expect(availability.unavailableReason == reason)
		}
	}

	/// Asks the real system. The answer depends on the machine, but asking
	/// must always work, including on systems without the framework.
	@Test func theSystemCanAlwaysBeAsked() {
		let availability = OnDeviceSummaryModel.availability
		#expect(availability.isAvailable == (availability.unavailableReason == nil))
	}

	@Test func anUnavailableModelIsNotAsked() async {
		for reason in OnDeviceModelUnavailableReason.allCases {
			let generator = FakeGenerator(availability: .unavailable(reason))
			let client = OnDeviceSummaryClient(generator: generator)

			await #expect(throws: StorySummaryError.onDeviceModelUnavailable(reason)) {
				try await client.summary(for: onDeviceRequest, apiKey: "")
			}
			#expect(generator.calls.isEmpty)
		}
	}

	@Test func anAvailableModelGetsTheInstructionsAndThePrompt() async throws {
		let generator = FakeGenerator(answer: .text("  First paragraph.\n\nSecond paragraph.\n"))
		let client = OnDeviceSummaryClient(generator: generator)

		let summary = try await client.summary(for: onDeviceRequest, apiKey: "")

		#expect(summary == "First paragraph.\n\nSecond paragraph.")
		#expect(generator.calls.count == 1)
		#expect(generator.calls.first?.instructions == "Instructions")
		#expect(generator.calls.first?.prompt == "Articles")
	}

	@Test func theStreamEndsWithTheTrimmedReply() async throws {
		let client = OnDeviceSummaryClient(generator: FakeGenerator(answer: .text(" LEAD: Streamed. \n")))
		var texts = [String]()
		for try await text in client.streamedSummary(for: onDeviceRequest, apiKey: "") {
			texts.append(text)
		}
		#expect(texts.last == "LEAD: Streamed.")
	}

	@Test func anUnavailableModelEndsTheStream() async {
		let generator = FakeGenerator(availability: .unavailable(.modelNotReady))
		let client = OnDeviceSummaryClient(generator: generator)

		await #expect(throws: StorySummaryError.onDeviceModelUnavailable(.modelNotReady)) {
			for try await _ in client.streamedSummary(for: onDeviceRequest, apiKey: "") {
			}
		}
		#expect(generator.calls.isEmpty)
	}

	@Test func aRequestForClaudeIsNotRunOnDevice() async {
		let generator = FakeGenerator()
		let client = OnDeviceSummaryClient(generator: generator)
		let claudeRequest = SummaryRequest(model: .haiku55, systemPrompt: "System", userMessage: "Articles")

		await #expect(throws: StorySummaryError.invalidRequest) {
			try await client.summary(for: claudeRequest, apiKey: "key")
		}
		#expect(generator.calls.isEmpty)
	}

	@Test func anEmptyReplyIsAnError() async {
		let client = OnDeviceSummaryClient(generator: FakeGenerator(answer: .text(" \n ")))

		await #expect(throws: StorySummaryError.emptyResponse) {
			try await client.summary(for: onDeviceRequest, apiKey: "")
		}
	}

	@Test func theGeneratorsErrorsAreMapped() async {
		let contextClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(GenerationError.exceededContextWindowSize("details"))))
		await #expect(throws: StorySummaryError.contextWindowExceeded) {
			try await contextClient.summary(for: onDeviceRequest, apiKey: "")
		}

		let passedOnClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(StorySummaryError.unsupportedLanguage)))
		await #expect(throws: StorySummaryError.unsupportedLanguage) {
			try await passedOnClient.summary(for: onDeviceRequest, apiKey: "")
		}

		let unreadableClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(UnreadableError())))
		await #expect(throws: StorySummaryError.onDeviceFailure) {
			try await unreadableClient.summary(for: onDeviceRequest, apiKey: "")
		}
	}

	@Test func cancellationIsPassedOn() async {
		let client = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(CancellationError())))

		await #expect(throws: CancellationError.self) {
			try await client.summary(for: onDeviceRequest, apiKey: "")
		}
	}
}

// MARK: - The summarizer

@MainActor @Suite struct OnDeviceSummarizerTests {

	private let longText = String(repeating: "The bank raised rates again today. ", count: 60)

	@Test func noTextAsksNothing() async {
		let client = FakeSummaryClient(result: .success(articleReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.nothingToSummarize) {
			try await summarizer.summarizeOnDevice(SummaryInput.article(makeArticle("A", bodyText: "", readStatus: .notRead)), onEvent: recorder.handler)
		}
		#expect(client.calls.isEmpty)
	}

	@Test func aShortArticleIsOneSessionWithNoKeyAndNoClaudeModel() async throws {
		let client = FakeSummaryClient(result: .success(articleReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarizeOnDevice(SummaryInput.article(makeArticle("Left Daily", bodyText: "A short article.")), onEvent: recorder.handler)

		#expect(result.output.lead == "The bank raised rates.")
		#expect(!result.wasShortened)
		#expect(client.calls.count == 1)
		#expect(client.calls.first?.apiKey == "")
		#expect(client.calls.first?.request.model == nil)
		#expect(client.calls.first?.request.systemPrompt == SummaryPrompt.onDeviceArticleInstructions)
		#expect(recorder.condensingEvents.isEmpty)
	}

	/// Decision 4: a long article is condensed in parts, then summarized from the notes.
	@Test func aLongArticleIsCondensedInParts() async throws {
		let paragraph = String(repeating: "word ", count: 200)
		let article = Array(repeating: paragraph, count: 40).joined(separator: "\n")
		let client = FakeSummaryClient(results: [.success("Note one."), .success("Note two."), .success("Note three."), .success("Note four."), .success(articleReply)])
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarizeOnDevice(SummaryInput.article(makeArticle("Source", bodyText: article)), onEvent: recorder.handler)

		let calls = client.calls
		#expect(calls.count == 5)
		#expect(calls.prefix(4).allSatisfy { $0.request.systemPrompt == SummaryPrompt.onDeviceCondenseInstructions })
		#expect(calls.last?.request.systemPrompt == SummaryPrompt.onDeviceArticleInstructions)
		#expect(calls.last?.request.userMessage.contains("<notes>Note one.\nNote two.") == true)
		#expect(result.wasShortened)
		#expect(recorder.condensingEvents.first == .condensing(completed: 0, total: 4))
		#expect(recorder.condensingEvents.last == .condensing(completed: 4, total: 4))
	}

	@Test func aStoryCondensesEachSourceThenWritesFromTheNotes() async throws {
		let articles = [
			makeArticle("Left Daily", positionID: "left", bodyText: longText),
			makeArticle("Right Times", positionID: "right", bodyText: longText),
			makeArticle("Short News", bodyText: "Only a short excerpt.", readStatus: .excerptOnly)
		]
		let client = FakeSummaryClient(results: [.success("Left note."), .success("Right note."), .success(storyReply)])
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarizeOnDevice(SummaryInput.story(articles), onEvent: recorder.handler)

		let calls = client.calls
		// The short excerpt is its own note: two condensing sessions and the final one.
		#expect(calls.count == 3)
		#expect(calls.last?.request.systemPrompt == SummaryPrompt.onDeviceStoryInstructions)
		#expect(calls.last?.request.userMessage.contains("<notes>Left note.</notes>") == true)
		#expect(calls.last?.request.userMessage.contains("<notes>Only a short excerpt.</notes>") == true)
		#expect(result.output.right == "Right sources stress prices.")
		#expect(recorder.condensingEvents.last == .condensing(completed: 3, total: 3))
	}

	@Test func aPartThatDoesNotFitIsTriedOnceAtHalfLength() async throws {
		let articles = [
			makeArticle("Left Daily", positionID: "left", bodyText: longText),
			makeArticle("Right Times", positionID: "right", bodyText: "Short.")
		]
		let client = FakeSummaryClient(results: [.failure(.contextWindowExceeded), .success("Left note."), .success(storyReply)])
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		_ = try await summarizer.summarizeOnDevice(SummaryInput.story(articles), onEvent: recorder.handler)

		let calls = client.calls
		#expect(calls.count == 3)
		let firstLength = calls[0].request.userMessage.count
		let secondLength = calls[1].request.userMessage.count
		#expect(secondLength < firstLength)
	}

	@Test func otherErrorsAreNotTriedAgain() async {
		let client = FakeSummaryClient(result: .failure(.onDeviceModelUnavailable(.appleIntelligenceOff)))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.onDeviceModelUnavailable(.appleIntelligenceOff)) {
			try await summarizer.summarizeOnDevice(SummaryInput.article(makeArticle("A", bodyText: "Short.")), onEvent: recorder.handler)
		}
		#expect(client.calls.count == 1)
	}

	/// An on-device request that reached the Anthropic client would not be sent.
	@Test func theAnthropicClientSendsNothingForAnOnDeviceRequest() {
		let request = SummaryRequest(model: nil, systemPrompt: SummaryPrompt.onDeviceArticleInstructions, userMessage: "Articles")

		#expect(throws: StorySummaryError.invalidRequest) {
			try AnthropicMessagesClient.urlRequest(for: request, apiKey: "sk-ant-test")
		}
	}
}
