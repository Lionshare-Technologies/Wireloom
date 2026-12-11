//
//  GapSummaryTests.swift
//  StorySummarizerTests
//
//  The coverage gap in story summaries (Technotes/CoverageGapsDesign.md
//  9.3 and 9.4): the GAP: line, the prompt's addendum and NODIFF rule, the
//  source selection, and fitting a large story on the device.
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@Suite struct GapSummaryTests {

	let centerGap = SummaryGapContext(primarySide: .center, secondarySide: nil, sideCounts: [
		SummaryGapContext.SideCount(side: .right, coveringSourceCount: 4, activeSourceCount: 5),
		SummaryGapContext.SideCount(side: .left, coveringSourceCount: 5, activeSourceCount: 6),
		SummaryGapContext.SideCount(side: .center, coveringSourceCount: 0, activeSourceCount: 3)
	])

	// MARK: - Output

	@Test func gapLineIsRead() {
		let output = SummaryOutputParser.parse("LEAD: Ports closed.\nAGREE: Ports closed.\nLEFT: Jobs.\nRIGHT: Trade.\nGAP: Both sides stress the closure.")
		#expect(output.gap == "Both sides stress the closure.")
		#expect(output.showsSideRows(readSideCount: 2))
	}

	@Test func gapLineIsTolerant() {
		#expect(SummaryOutputParser.parse("LEAD: A.\n- **gap:** Emphasis differs.").gap == "Emphasis differs.")
		#expect(SummaryOutputParser.parse("LEAD: A.\nGap：Full-width colon.").gap == "Full-width colon.")
	}

	@Test func gapLineAppearsWhileStreaming() {
		var parser = SummaryOutputParser()
		parser.append("LEAD: A.\nGAP: Both")
		#expect(parser.output.gap == "Both")
		parser.append(" sides stress jobs.")
		#expect(parser.output.gap == "Both sides stress jobs.")
		#expect(parser.finish().gap == "Both sides stress jobs.")
	}

	@Test func storedSummariesWithoutGapHaveNone() {
		let output = SummaryOutputParser.parse("LEAD: A.\nAGREE: B.\nNODIFF:")
		#expect(output.gap == nil)
	}

	@Test func gapRoundTripsAndCountsWords() {
		let output = SummaryOutput(lead: "One two.", agreements: ["Three."], left: "Four.", gap: "Five six.")
		#expect(output.taggedText.contains("GAP: Five six."))
		#expect(SummaryOutputParser.parse(output.taggedText) == output)
		#expect(output.wordCount == 6)
	}

	// MARK: - Prompt

	@Test func addendumNamesTheGapSideAndCounts() {
		let expected = "Among the reader's sources, the Center side covered this story less than the others: 0 of 3 Center sources; 5 of 6 Left; 4 of 5 Right. Add one line GAP: one sentence on what the available coverage emphasises, comparing the sides that have articles. Do not guess why any source did not cover the story, and do not describe any source as biased."
		#expect(centerGap.instructionsAddendum == expected)
	}

	@Test func addendumNamesBothSidesOfATwoSidedGap() {
		let gap = SummaryGapContext(primarySide: .right, secondarySide: .center, sideCounts: [
			SummaryGapContext.SideCount(side: .left, coveringSourceCount: 5, activeSourceCount: 6),
			SummaryGapContext.SideCount(side: .center, coveringSourceCount: 0, activeSourceCount: 3),
			SummaryGapContext.SideCount(side: .right, coveringSourceCount: 0, activeSourceCount: 5)
		])
		#expect(gap.instructionsAddendum.hasPrefix("Among the reader's sources, the Right and Center sides covered this story less than the others: 0 of 5 Right sources; 0 of 3 Center sources; 5 of 6 Left."))
	}

	@Test func storyInstructionsCarryTheGapOnlyWhenThereIsOne() {
		let articles = [makeArticle("Left Daily", positionID: "left"), makeArticle("Right Times", positionID: "right")]
		let plain = SummaryPrompt.prepared(for: .story(articles), limits: .claude(.defaults), style: .full)
		#expect(plain.instructions == SummaryPrompt.storyInstructions)
		#expect(!plain.instructions.contains("GAP:"))

		let withGap = SummaryPrompt.prepared(for: .story(articles, gap: centerGap), limits: .claude(.defaults), style: .full)
		#expect(withGap.instructions.hasPrefix(SummaryPrompt.storyInstructions))
		#expect(withGap.instructions.contains("Add one line GAP:"))

		let onDevice = SummaryPrompt.instructionsForStory(style: .onDevice, gap: centerGap)
		#expect(onDevice.hasPrefix(SummaryPrompt.onDeviceStoryInstructions))
		#expect(onDevice.contains("Add one line GAP:"))

		// An article never carries a gap.
		let article = SummaryInput(scope: .article, sources: [articles[0]], gap: centerGap)
		#expect(article.gap == nil)
	}

	@Test func noDifferenceRuleIsGeneralised() {
		let rule = "Write NODIFF: only if fewer than two sides have articles, or they do not differ in a meaningful way"
		#expect(SummaryPrompt.storyInstructions.contains("Write LEFT, CENTER or RIGHT lines for the sides that have articles and compare them"))
		#expect(SummaryPrompt.storyInstructions.contains(rule))
		#expect(SummaryPrompt.onDeviceStoryInstructions.contains(rule))
		#expect(!SummaryPrompt.storyInstructions.contains("If only one side has articles"))
		#expect(!SummaryPrompt.onDeviceStoryInstructions.contains("If only one side has articles"))
	}

	// MARK: - Source selection

	@Test func gapSelectionKeepsEveryGapSourceAndOnePerSide() throws {
		var members = [StoryMember]()
		var leanLabels = [String: LeanLabel]()
		for index in 0..<8 {
			members.append(makeMember("left-\(index)", feedID: "left-\(index)", date: hoursBefore(Double(30 - index))))
			leanLabels["left-\(index)"] = label("lean-left")
		}
		for index in 0..<3 {
			members.append(makeMember("right-\(index)", feedID: "right-\(index)", date: hoursBefore(Double(10 - index))))
			leanLabels["right-\(index)"] = label("right")
		}
		members.append(makeMember("center-0", feedID: "center-0", date: hoursBefore(3)))
		leanLabels["center-0"] = label("center")
		let story = try #require(Story(id: "story", members: members))

		let articles = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: 6, gapSides: [.right])
		#expect(articles.count == 6)
		#expect(articles.count(where: { $0.side == .right }) == 3)
		#expect(articles.contains { $0.side == .center })
		#expect(articles.contains { $0.side == .left })
		// Still in date order.
		#expect(articles.map(\.date) == articles.map(\.date).sorted())
	}

	@Test func selectionWithoutAGapIsUnchanged() throws {
		var members = [StoryMember]()
		var leanLabels = [String: LeanLabel]()
		for index in 0..<10 {
			members.append(makeMember("m\(index)", feedID: "feed-\(index)", date: hoursBefore(Double(20 - index))))
			leanLabels["feed-\(index)"] = label(index.isMultiple(of: 2) ? "left" : "right")
		}
		let story = try #require(Story(id: "story", members: members))
		let plain = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: 4)
		let explicit = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: 4, gapSides: [])
		#expect(plain == explicit)
	}

	// MARK: - Fitting on the device

	@Test func notesThatFitAreUnchanged() {
		let sources = [makeArticle("A", positionID: "left"), makeArticle("B", positionID: "right")]
		let fit = OnDeviceStoryFit.fitted(sources: sources, notes: ["Note A.", "Note B."], instructions: "Instructions", budget: OnDeviceStoryFit.characterBudget, headlineLength: 150)
		#expect(fit.notes == ["Note A.", "Note B."])
		#expect(fit.omittedSources.isEmpty)
		#expect(!fit.wasShortened)
	}

	@Test func notesAreShortenedEvenlyFirst() {
		let sources = [makeArticle("A", positionID: "left"), makeArticle("B", positionID: "right")]
		let note = String(repeating: "Word word word. ", count: 60)
		let budget = OnDeviceStoryFit.size(sources: sources, notes: ["", ""], instructions: "Instructions", headlineLength: 150) + 600
		let fit = OnDeviceStoryFit.fitted(sources: sources, notes: [note, note], instructions: "Instructions", budget: budget, headlineLength: 150)
		#expect(fit.omittedSources.isEmpty)
		#expect(fit.wasShortened)
		#expect(fit.notes.allSatisfy { $0.count <= 300 })
		#expect(OnDeviceStoryFit.size(sources: fit.sources, notes: fit.notes, instructions: "Instructions", headlineLength: 150) <= budget)
	}

	@Test func sourcesAreDroppedFromTheLargestSideButNeverTheLastOnASide() {
		var sources = [SummaryArticle]()
		for index in 0..<4 {
			sources.append(makeArticle("Left \(index)", positionID: "left", date: hoursBefore(Double(10 - index))))
		}
		sources.append(makeArticle("Center", positionID: "center", date: hoursBefore(2)))
		sources.append(makeArticle("Right", positionID: "right", date: hoursBefore(1)))
		let notes = [String](repeating: String(repeating: "Word word word. ", count: 30), count: sources.count)
		let overheadForThree = OnDeviceStoryFit.size(sources: Array(sources.suffix(3)), notes: ["", "", ""], instructions: "I", headlineLength: 150)
		let budget = overheadForThree + 3 * (OnDeviceStoryFit.minimumNoteLength + 10)

		let fit = OnDeviceStoryFit.fitted(sources: sources, notes: notes, instructions: "I", budget: budget, headlineLength: 150)
		#expect(fit.sources.contains { $0.side == .center })
		#expect(fit.sources.contains { $0.side == .right })
		#expect(fit.sources.contains { $0.side == .left })
		#expect(!fit.omittedSources.isEmpty)
		#expect(fit.omittedSources.allSatisfy { $0.side == .left })
		#expect(fit.sources.count + fit.omittedSources.count == sources.count)
	}

	@MainActor @Test func onDeviceStoryUsesTheGapInstructions() async throws {
		let client = FakeSummaryClient(result: .success(storyReply + "\nGAP: Both sides stress prices."))
		let summarizer = StorySummarizer(client: client)
		let recorder = EventRecorder()
		let articles = [makeArticle("Left Daily", positionID: "left", bodyText: "Short."), makeArticle("Right Times", positionID: "right", bodyText: "Short too.")]

		let result = try await summarizer.summarizeOnDevice(SummaryInput.story(articles, gap: centerGap), onEvent: recorder.handler)
		#expect(result.output.gap == "Both sides stress prices.")
		#expect(client.calls.last?.request.systemPrompt == SummaryPrompt.instructionsForStory(style: .onDevice, gap: centerGap))
		#expect(result.omittedArticleKeys.isEmpty)
	}
}
