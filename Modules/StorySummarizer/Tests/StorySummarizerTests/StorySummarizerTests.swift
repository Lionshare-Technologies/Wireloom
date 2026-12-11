//
//  StorySummarizerTests.swift
//  StorySummarizerTests
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@MainActor @Suite struct StorySummarizerTests {

	private let storyInput = SummaryInput.story([
		makeArticle("Left Daily", positionID: "left", headline: "Bank raises rates"),
		makeArticle("Right Times", positionID: "right", headline: "Rates go up again")
	])
	private let articleInput = SummaryInput.article(makeArticle("Left Daily", positionID: "left", headline: "Bank raises rates"))
	private let limits = SummaryLimits.claude(.defaults)

	@Test func aBlankKeySendsNothing() async {
		let client = FakeSummaryClient(result: .success(storyReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.noAPIKey) {
			try await summarizer.summarize(storyInput, model: .haiku55, apiKey: "  \n", limits: limits, onEvent: recorder.handler)
		}
		#expect(client.calls.isEmpty)
	}

	@Test func nothingToSummarizeSendsNothing() async {
		let client = FakeSummaryClient(result: .success(storyReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.nothingToSummarize) {
			try await summarizer.summarize(SummaryInput.story([]), model: .haiku55, apiKey: "key", limits: limits, onEvent: recorder.handler)
		}
		// A story with one usable source is not a story summary.
		let oneUsable = SummaryInput.story([makeArticle("A"), makeArticle("B", bodyText: "", readStatus: .notRead)])
		await #expect(throws: StorySummaryError.nothingToSummarize) {
			try await summarizer.summarize(oneUsable, model: .haiku55, apiKey: "key", limits: limits, onEvent: recorder.handler)
		}
		#expect(client.calls.isEmpty)
	}

	@Test func oneRequestWithTheTrimmedKeyAndChosenModel() async throws {
		let client = FakeSummaryClient(result: .success(storyReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarize(storyInput, model: .sonnet55, apiKey: " key \n", limits: limits, onEvent: recorder.handler)

		#expect(result.output.lead == "The bank raised rates.")
		#expect(result.output.left == "Left sources stress jobs.")
		#expect(result.taggedText == result.output.taggedText)
		let calls = client.calls
		#expect(calls.count == 1)
		#expect(calls.first?.apiKey == "key")
		#expect(calls.first?.request.model == .sonnet55)
		#expect(calls.first?.request.systemPrompt == SummaryPrompt.storyInstructions)
		#expect(calls.first?.request.maximumOutputTokens == 1_500)
		#expect(calls.first?.request.userMessage.contains("Right Times") == true)
	}

	@Test func unreadSourcesAreLeftOut() async throws {
		let client = FakeSummaryClient(result: .success(storyReply))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()
		let input = SummaryInput.story([makeArticle("A"), makeArticle("B"), makeArticle("Gone", bodyText: "", readStatus: .notRead)])

		_ = try await summarizer.summarize(input, model: .opus55, apiKey: "key", limits: limits, onEvent: recorder.handler)

		#expect(client.calls.first?.request.userMessage.contains("Gone") == false)
	}

	@Test func aReplyWithoutALeadIsIncomplete() async {
		let client = FakeSummaryClient(result: .success("POINT: Only a point."))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.emptyResponse) {
			try await summarizer.summarize(articleInput, model: .opus55, apiKey: "key", limits: limits, onEvent: recorder.handler)
		}
	}

	@Test func clientErrorsArePassedOn() async {
		let client = FakeSummaryClient(result: .failure(.invalidAPIKey))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.invalidAPIKey) {
			try await summarizer.summarize(storyInput, model: .opus55, apiKey: "key", limits: limits, onEvent: recorder.handler)
		}
	}

	@Test func streamedTextIsReportedAsItGrows() async throws {
		let client = FakeStreamingClient(pieces: ["LEAD: The bank ", "raised rates.\nPOINT: One.", "\nPOINT: Two."])
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarize(articleInput, model: .sonnet55, apiKey: "key", limits: limits, onEvent: recorder.handler)

		#expect(recorder.writtenTexts.count == 3)
		#expect(recorder.writtenTexts.first == "LEAD: The bank ")
		#expect(result.output.points == ["One.", "Two."])
		#expect(client.wholeCallCount == 0)
	}

	@Test func aStreamThatCannotStartFallsBackToOneRequest() async throws {
		let client = FakeStreamingClient(pieces: [], streamError: .streamingUnavailable, wholeReply: articleReply)
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		let result = try await summarizer.summarize(articleInput, model: .sonnet55, apiKey: "key", limits: limits, onEvent: recorder.handler)

		#expect(result.output.lead == "The bank raised rates.")
		#expect(client.streamedCallCount == 1)
		#expect(client.wholeCallCount == 1)
	}

	@Test func aStreamThatFailsLaterIsNotRepeated() async {
		let client = FakeStreamingClient(pieces: ["LEAD: The"], streamError: .network)
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.network) {
			try await summarizer.summarize(articleInput, model: .sonnet55, apiKey: "key", limits: limits, onEvent: recorder.handler)
		}
		#expect(client.wholeCallCount == 0)
	}

	@Test func privateCloudComputeIsAStubThatSendsNothing() async {
		let summarizer = StorySummarizer.privateCloudCompute()
		let recorder = EventRecorder()

		await #expect(throws: StorySummaryError.privateCloudComputeUnavailable(.notBuilt)) {
			try await summarizer.summarizeWithPrivateCloudCompute(articleInput, limits: limits, onEvent: recorder.handler)
		}
		#expect(!PrivateCloudComputeSupport.isBuilt)
		#expect(!PrivateCloudComputeSupport.availability.isAvailable)
	}

	@Test func theStandardModelsAreListed() {
		#expect(SummaryModel.standard(for: .story) == .opus55)
		#expect(SummaryModel.standard(for: .article) == .sonnet55)
		#expect(SummaryModel(rawValue: "claude-opus-5-5") == .opus55)
		#expect(Set(SummaryModel.allCases.map(\.displayName)).count == SummaryModel.allCases.count)
	}
}

@Suite struct SummaryFreshnessTests {

	private let left = makeMember("a1", feedID: "left", date: hoursBefore(5))
	private let right = makeMember("a2", feedID: "right", date: hoursBefore(4))

	@Test func anUnchangedStoryIsCurrent() throws {
		let story = try #require(Story(id: "story", members: [left, right]))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
		#expect(SummaryFreshness.storyStaleness(story, since: [left.id, right.id]) == .current)
	}

	@Test func moreArticlesFromCoveredSourcesDoNotCount() throws {
		let laterLeft = makeMember("a3", feedID: "left", date: hoursBefore(1))
		let story = try #require(Story(id: "story", members: [left, right, laterLeft]))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
	}

	@Test func newSourcesAreCounted() throws {
		let center = makeMember("a3", feedID: "center", date: hoursBefore(1))
		let other = makeMember("a4", feedID: "other", date: hoursBefore(1))
		let story = try #require(Story(id: "story", members: [left, right, center, other]))
		#expect(SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
		#expect(SummaryFreshness.storyStaleness(story, since: [left.id, right.id]) == .sourcesJoined(count: 2))
	}

	@Test func losingMostArticlesCounts() throws {
		let story = try #require(Story(id: "story", members: [left]))
		let gone = makeMember("a9", feedID: "left", date: hoursBefore(2))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
		#expect(SummaryFreshness.storyStaleness(story, since: [left.id, right.id, gone.id]) == .storyChanged)
	}

	@Test func aSummaryWithNoRecordedArticlesIsOutOfDate() throws {
		let story = try #require(Story(id: "story", members: [left, right]))
		#expect(SummaryFreshness.storyHasChangedMaterially(story, since: []))
	}

	@Test func anArticleIsOutOfDateOnlyWhenModifiedLater() {
		let summaryDate = hoursBefore(2)
		#expect(SummaryFreshness.articleWasUpdated(articleDateModified: hoursBefore(1), since: summaryDate))
		#expect(!SummaryFreshness.articleWasUpdated(articleDateModified: hoursBefore(3), since: summaryDate))
		#expect(!SummaryFreshness.articleWasUpdated(articleDateModified: summaryDate, since: summaryDate))
		#expect(!SummaryFreshness.articleWasUpdated(articleDateModified: nil, since: summaryDate))
	}
}
