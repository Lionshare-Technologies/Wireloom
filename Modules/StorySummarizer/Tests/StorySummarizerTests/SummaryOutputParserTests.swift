//
//  SummaryOutputParserTests.swift
//  StorySummarizerTests
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@Suite struct SummaryOutputParserTests {

	@Test func anArticleReplyIsRead() {
		let output = SummaryOutputParser.parse(articleReply)

		#expect(output.lead == "The bank raised rates.")
		#expect(output.points == ["Rates rose by half a point.", "Inflation is high."])
		#expect(output.agreements.isEmpty)
		#expect(output.sidesWithText.isEmpty)
	}

	@Test func aStoryReplyIsRead() {
		let reply = """
		LEAD: The bank raised rates.
		AGREE: Rates rose by half a point.
		AGREE: The decision was unanimous.
		LEFT: Left sources stress jobs.
		CENTER: Center sources report the numbers.
		RIGHT: Right sources stress prices.
		"""
		let output = SummaryOutputParser.parse(reply)

		#expect(output.lead == "The bank raised rates.")
		#expect(output.agreements.count == 2)
		#expect(output.sidesWithText == [.left, .center, .right])
		#expect(output.text(for: .center) == "Center sources report the numbers.")
		#expect(!output.hasNoMeaningfulDifference)
		#expect(output.showsSideRows(readSideCount: 3))
		#expect(!output.showsSideRows(readSideCount: 1))
	}

	@Test func noDifferenceIsRead() {
		let output = SummaryOutputParser.parse("LEAD: Something happened.\nAGREE: A fact.\nNODIFF:")

		#expect(output.hasNoMeaningfulDifference)
		#expect(!output.showsSideRows(readSideCount: 3))
	}

	@Test func theParserIsTolerant() {
		let reply = """
		Here is the summary:
		**LEAD:** The bank raised rates.
		- point: Rates rose.
		* POINT : Inflation is high.
		LEAD: A second lead is ignored.
		lead：Full-width colons count.
		SOMETHING: Unknown tags are ignored.
		POINT:

		  POINT:   Trimmed.
		"""
		let output = SummaryOutputParser.parse(reply)

		#expect(output.lead == "The bank raised rates.")
		#expect(output.points == ["Rates rose.", "Inflation is high.", "Trimmed."])
	}

	@Test func aColonInsideTheTextIsNotATag() {
		let output = SummaryOutputParser.parse("The minister said this: LEAD: nothing\nLEAD: Real lead: with a colon.")
		#expect(output.lead == "Real lead: with a colon.")
	}

	@Test func sideLinesSplitAcrossTagsAreJoined() {
		let output = SummaryOutputParser.parse("LEAD: L\nLEFT: First part.\nLEFT: Second part.")
		#expect(output.left == "First part. Second part.")
	}

	@Test func aReplyWithoutALeadHasNoLead() {
		let output = SummaryOutputParser.parse("POINT: Only a point.")
		#expect(!output.hasLead)
		#expect(!output.isEmpty)
		#expect(SummaryOutputParser.parse("").isEmpty)
	}

	@Test func theLineBeingWrittenCountsOnceItsTagIsComplete() {
		var parser = SummaryOutputParser()

		parser.append("LE")
		#expect(parser.output.isEmpty)

		parser.append("AD: The bank")
		#expect(parser.output.lead == "The bank")

		parser.append(" raised rates.\nPOI")
		#expect(parser.output.lead == "The bank raised rates.")
		#expect(parser.output.points.isEmpty)

		parser.append("NT: One")
		#expect(parser.output.points == ["One"])

		parser.append(" point.")
		let finished = parser.finish()
		#expect(finished.points == ["One point."])
	}

	@Test func wholeTextSoFarIsReadIncrementally() {
		var parser = SummaryOutputParser()
		parser.update(withTextSoFar: "LEAD: The")
		parser.update(withTextSoFar: "LEAD: The bank.\nPOINT: A")
		#expect(parser.output.lead == "The bank.")
		#expect(parser.output.points == ["A"])

		// Text that does not continue the earlier text starts reading again.
		parser.update(withTextSoFar: "LEAD: Another.")
		#expect(parser.output.lead == "Another.")
		#expect(parser.output.points.isEmpty)
	}

	@Test func windowsLineEndingsWork() {
		let output = SummaryOutputParser.parse("LEAD: One.\r\nPOINT: Two.\r\nPOINT: Three.")
		#expect(output.lead == "One.")
		#expect(output.points == ["Two.", "Three."])
	}

	@Test func taggedTextRoundTrips() {
		let output = SummaryOutput(lead: "Lead.", points: ["P1"], agreements: ["A1", "A2"], left: "L", center: nil, right: "R", hasNoMeaningfulDifference: false)
		#expect(SummaryOutputParser.parse(output.taggedText) == output)

		let noDifference = SummaryOutput(lead: "Lead.", agreements: ["A1"], hasNoMeaningfulDifference: true)
		#expect(SummaryOutputParser.parse(noDifference.taggedText) == noDifference)
	}

	@Test func wordsAreCounted() {
		let output = SummaryOutput(lead: "One two three.", points: ["Four five."], left: "Six.")
		#expect(output.wordCount == 6)
	}
}
