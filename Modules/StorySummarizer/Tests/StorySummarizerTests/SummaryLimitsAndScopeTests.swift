//
//  SummaryLimitsAndScopeTests.swift
//  StorySummarizerTests
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@Suite struct SummaryReadingLimitsTests {

	@Test func theDefaultsAreTheApprovedOnes() {
		let defaults = SummaryReadingLimits.defaults
		#expect(defaults.sourcesPerStory == 12)
		#expect(defaults.textPerSource == 6_000)
		#expect(defaults.articleLength == 40_000)
		#expect(defaults.isDefault)
		#expect(SummaryReadingLimits.textPerSourceOptions.contains(defaults.textPerSource))
		#expect(SummaryReadingLimits.articleLengthOptions.contains(defaults.articleLength))
		#expect(SummaryReadingLimits.sourcesPerStoryRange == 2...20)
	}

	@Test func valuesAreNamedInWords() {
		#expect(SummaryReadingLimits.textPerSourceOptions.compactMap { SummaryReadingLimits.approximateWords(forTextPerSource: $0) } == [500, 1_000, 2_000, 4_000])
		#expect(SummaryReadingLimits.articleLengthOptions.compactMap { SummaryReadingLimits.approximateWords(forArticleLength: $0) } == [2_000, 4_000, 6_500, 13_000])
		#expect(SummaryReadingLimits.approximateWords(forTextPerSource: 5) == nil)
	}

	@Test func storedValuesAreNormalized() {
		let odd = SummaryReadingLimits(sourcesPerStory: 50, textPerSource: 7, articleLength: 12_000)
		let normalized = odd.normalized
		#expect(normalized.sourcesPerStory == 20)
		#expect(normalized.textPerSource == 6_000)
		#expect(normalized.articleLength == 12_000)
		#expect(SummaryReadingLimits(sourcesPerStory: 0, textPerSource: 3_000, articleLength: 80_000).normalized.sourcesPerStory == 2)
	}

	@Test func claudeUsesTheLimitsAsSet() {
		let readingLimits = SummaryReadingLimits(sourcesPerStory: 20, textPerSource: 24_000, articleLength: 80_000)
		let limits = SummaryLimits.claude(readingLimits)
		#expect(limits.maximumSources == 20)
		#expect(limits.maximumTextPerSource == 24_000)
		#expect(limits.maximumArticleLength == 80_000)
		#expect(limits.maximumOutputTokens == 1_500)
	}

	@Test func privateCloudComputeShortensToFitItsContext() {
		let contextSize = 32_768
		let budget = Int(Double(contextSize) * 0.6) * 3

		// The defaults with twelve sources fit.
		let defaults = SummaryLimits.privateCloudCompute(.defaults, contextSize: contextSize, sourceCount: 12)
		#expect(defaults.maximumTextPerSource == min(6_000, budget / 12))
		#expect(defaults.maximumArticleLength == min(40_000, budget))

		// The highest settings are shortened evenly.
		let highest = SummaryReadingLimits(sourcesPerStory: 20, textPerSource: 24_000, articleLength: 80_000)
		let shortened = SummaryLimits.privateCloudCompute(highest, contextSize: contextSize, sourceCount: 20)
		#expect(shortened.maximumTextPerSource == budget / 20)
		#expect(shortened.maximumTextPerSource * 20 <= budget)
		#expect(shortened.maximumArticleLength == budget)
	}

	@Test func theOnDeviceLimitsAreFixed() {
		let limits = SummaryLimits.onDevice
		#expect(limits.maximumSources == 6)
		#expect(limits.maximumTextPerSource == 6_000)
		#expect(limits.maximumArticleLength == 24_000)
		#expect(limits.maximumOutputTokens == 500)
		#expect(SummaryLimits.onDeviceContextSize == 4_096)
	}

	/// The largest single on-device session (one part of 6,000 characters
	/// with the condensing instructions), counted at four characters a
	/// token as for English, leaves room for the reply.
	@Test func anOnDevicePartFitsTheContextWindow() {
		let message = SummaryPrompt.condenseMessage(headline: String(repeating: "Headline ", count: 30), text: String(repeating: "a", count: SummaryLimits.onDevicePartLength))
		let characterCount = SummaryPrompt.onDeviceCondenseInstructions.count + message.count
		let tokenEstimate = (characterCount + 3) / 4 + SummaryPrompt.condensedNoteWordCount * 3
		#expect(tokenEstimate < SummaryLimits.onDeviceContextSize)
	}
}

@Suite struct SummaryScopeTests {

	@Test func storyListsOpenOnStory() {
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: true, storySourceCount: 3) == .story)
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: true, storySourceCount: 2) == .story)
	}

	@Test func otherListsOpenOnArticle() {
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: false, storySourceCount: 5) == .article)
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: false, storySourceCount: 0) == .article)
	}

	/// Decision J: a story reduced to one source falls back to Article.
	@Test func aStoryReducedToOneSourceFallsBackToArticle() {
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: true, storySourceCount: 1) == .article)
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: true, storySourceCount: 0) == .article)
	}

	@Test func aRunningRequestDecidesTheScope() {
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: true, storySourceCount: 3, runningScope: .article) == .article)
		#expect(SummaryScope.scopeForToolbarPress(isShownFromStoryList: false, storySourceCount: 3, runningScope: .story) == .story)
	}

	@Test func storedSummariesAreShownAndNotSent() {
		for trigger in [SummaryTrigger.toolbarButton, .namedCommand] {
			for startsImmediately in [true, false] {
				let action = SummaryPressRule.action(trigger: trigger, hasStoredSummary: true, isRunning: false, startsImmediately: startsImmediately, needsConfirmation: true)
				#expect(action == .showStored)
			}
		}
		#expect(SummaryPressRule.action(trigger: .summarizeAgain, hasStoredSummary: true, isRunning: false, startsImmediately: false, needsConfirmation: false) == .start)
	}

	@Test func theSettingGovernsOnlyTheToolbarButton() {
		#expect(SummaryPressRule.action(trigger: .toolbarButton, hasStoredSummary: false, isRunning: false, startsImmediately: true, needsConfirmation: false) == .start)
		#expect(SummaryPressRule.action(trigger: .toolbarButton, hasStoredSummary: false, isRunning: false, startsImmediately: false, needsConfirmation: false) == .showIdle)
		// Decision I: named commands start whatever the setting.
		#expect(SummaryPressRule.action(trigger: .namedCommand, hasStoredSummary: false, isRunning: false, startsImmediately: false, needsConfirmation: false) == .start)
	}

	@Test func theConfirmationComesFirstAndARunningRequestIsShown() {
		#expect(SummaryPressRule.action(trigger: .toolbarButton, hasStoredSummary: false, isRunning: false, startsImmediately: true, needsConfirmation: true) == .askForConfirmation)
		#expect(SummaryPressRule.action(trigger: .namedCommand, hasStoredSummary: false, isRunning: false, startsImmediately: true, needsConfirmation: true) == .askForConfirmation)
		#expect(SummaryPressRule.action(trigger: .toolbarButton, hasStoredSummary: true, isRunning: true, startsImmediately: true, needsConfirmation: false) == .showRunning)
		#expect(SummaryPressRule.action(trigger: .summarizeAgain, hasStoredSummary: true, isRunning: true, startsImmediately: true, needsConfirmation: false) == .showRunning)
	}

	@Test func storiesNeedTwoSources() {
		#expect(!SummaryScope.canSummarizeStory(sourceCount: 1))
		#expect(SummaryScope.canSummarizeStory(sourceCount: 2))
	}
}
