//
//  StoryTextCleanerTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

@Suite struct StoryTextCleanerTests {

	@Test func everyPatternCompiles() {
		#expect(StoryTextCleaner.patternsAreValid)
	}

	@Test func newsAboutSubscriptionsIsNotBoilerplate() {
		let lead = "Streaming service subscribers fell for a second quarter. Thousands sign up for the draft lottery."
		#expect(StoryTextCleaner.cleanedLeadText(lead) == lead)
	}

	@Test func titleLabelsAreRemoved() {
		#expect(StoryTextCleaner.cleanedTitle("Live updates: Quake hits Peru") == "Quake hits Peru")
		#expect(StoryTextCleaner.cleanedTitle("Opinion | The bank was right") == "The bank was right")
		#expect(StoryTextCleaner.cleanedTitle("Morning briefing: rates, rain and a royal visit") == "rates, rain and a royal visit")
		#expect(StoryTextCleaner.cleanedTitle("LIVE - Election night") == "Election night")
	}

	@Test func titlesWithoutALabelAreKept() {
		#expect(StoryTextCleaner.cleanedTitle("Watchdog fines Orbis") == "Watchdog fines Orbis")
		#expect(StoryTextCleaner.cleanedTitle("Live music returns to Lisbon") == "Live music returns to Lisbon")
		#expect(StoryTextCleaner.cleanedTitle("Live updates") == "Live updates")
	}

	@Test func bylinesAndDatelinesAreRemoved() {
		#expect(StoryTextCleaner.cleanedLeadText("By Mara Quint, Staff Writer The council voted to close the bridge.") == "The council voted to close the bridge.")
		#expect(StoryTextCleaner.cleanedLeadText("LISBON (Quarry Gazette) - The council voted to close the bridge.") == "The council voted to close the bridge.")
		#expect(StoryTextCleaner.cleanedLeadText("NEW YORK, March 3 — Stocks fell.") == "Stocks fell.")
		#expect(StoryTextCleaner.cleanedLeadText("Updated 3:42 p.m. By Leo Hart | Stocks fell.") == "Stocks fell.")
	}

	@Test func boilerplateSentencesAreRemoved() {
		let lead = "Stocks fell sharply. Subscribe to our markets newsletter. Read more at the Ledger."
		#expect(StoryTextCleaner.cleanedLeadText(lead) == "Stocks fell sharply.")
		#expect(StoryTextCleaner.cleanedLeadText("Listen to this article (3 min). Stocks fell.") == "Stocks fell.")
	}

	@Test func ordinaryLeadsAreKept() {
		let lead = "Rescue teams worked overnight — and into the morning — to reach the village. By Friday, 40 people had been found."
		#expect(StoryTextCleaner.cleanedLeadText(lead) == lead)
		#expect(StoryTextCleaner.cleanedLeadText("ECB policymakers held rates at 2.5 percent.") == "ECB policymakers held rates at 2.5 percent.")
		#expect(StoryTextCleaner.cleanedLeadText("") == "")
	}
}
