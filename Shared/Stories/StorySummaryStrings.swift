//
//  StorySummaryStrings.swift
//  Wireloom
//
//  Every word the AI summary feature shows, for both platforms, so the
//  settings, the introduction, the toolbar, menus and the AI Summary panel
//  say the same thing everywhere. Wording is from Technotes/AISummaryDesign.md
//  (sections 3, 4, 5, 6, 8, 9b and 10).
//

import Foundation
#if os(iOS)
import UIKit
#endif
import StoryKit
import StorySummarizer

@MainActor enum StorySummaryStrings {

	// MARK: - Choices (10.1)

	/// "AI Summaries": the settings section and the introduction screen.
	static var sectionTitle: String {
		NSLocalizedString("AI Summaries", comment: "Title of the settings section, and of the introduction screen, where the user chooses how AI summaries are written")
	}

	/// The name of a choice, as the settings and the introduction show it.
	static func name(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			NSLocalizedString("Apple Intelligence (Local)", comment: "AI summaries: the choice that writes summaries on this device with Apple’s on-device model (Apple Intelligence is Apple’s name, not translated)")
		case .privateCloudCompute:
			NSLocalizedString("Private Cloud Compute", comment: "AI summaries: the choice that writes summaries with Apple’s model on Private Cloud Compute (Apple’s name, not translated)")
		case .claude:
			NSLocalizedString("Claude", comment: "AI summaries: the choice that writes summaries with Anthropic’s Claude")
		case .disabled:
			NSLocalizedString("Disabled", comment: "AI summaries: the choice that turns summaries off")
		}
	}

	/// The line under a choice's name.
	static func subtitle(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			localSubtitle
		case .privateCloudCompute:
			NSLocalizedString("Apple’s larger model, on Apple’s servers", comment: "AI summaries: subtitle of the Private Cloud Compute choice")
		case .claude:
			NSLocalizedString("Anthropic’s Claude, with your own API key.", comment: "AI summaries: subtitle of the Claude choice")
		case .disabled:
			NSLocalizedString("Turns off all AI features and removes the Summarize button.", comment: "AI summaries: subtitle of the Disabled choice")
		}
	}

	/// The Local choice's subtitle names the device it runs on.
	static var localSubtitle: String {
		#if os(macOS)
		return NSLocalizedString("Runs on this Mac. Nothing leaves the device.", comment: "AI summaries: subtitle of the Local choice on a Mac")
		#else
		if UIDevice.current.userInterfaceIdiom == .pad {
			return NSLocalizedString("Runs on this iPad. Nothing leaves the device.", comment: "AI summaries: subtitle of the Local choice on an iPad")
		}
		return NSLocalizedString("Runs on this iPhone. Nothing leaves the device.", comment: "AI summaries: subtitle of the Local choice on an iPhone")
		#endif
	}

	/// What a choice means: where summaries are written and what, if anything, is sent.
	static func explanation(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			localNotice
		case .privateCloudCompute:
			privateCloudComputeNotice
		case .claude:
			claudeNotice
		case .disabled:
			disabledNotice
		}
	}

	static var localNotice: String {
		NSLocalizedString("Wireloom uses each article’s text from its feed, or from its page in Reader View if you turn on Use Reader View Text, and writes the summary on this device with Apple’s on-device model. The text is not sent to any AI service. Summaries are plainer than the other options. Summaries are written by AI and can contain mistakes.", comment: "AI summaries: explains the Local choice")
	}

	static var privateCloudComputeNotice: String {
		NSLocalizedString("When you press Summarize, Wireloom uses each article’s text from its feed, or from its page in Reader View if you turn on Use Reader View Text, and sends that text, with source names and your lean labels, to Apple’s Private Cloud Compute. Apple says the text is used only to answer your request, is not kept afterwards, and is not available to Apple. There is no key and no charge; Apple sets a daily limit. Summaries are written by AI and can contain mistakes.", comment: "AI summaries: explains the Private Cloud Compute choice")
	}

	/// What pressing Summarize sends with Claude, and to whom.
	static var claudeNotice: String {
		NSLocalizedString("When you press Summarize, Wireloom uses each article’s text from its feed, or from its page in Reader View if you turn on Use Reader View Text, and sends that text, with source names and your lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you press Summarize. Summaries are written by AI and can contain mistakes.", comment: "AI summaries: explains the Claude choice")
	}

	static var disabledNotice: String {
		#if os(macOS)
		return NSLocalizedString("Summaries are off. The Summarize button is dimmed.", comment: "AI summaries on Mac: explains the Disabled choice")
		#else
		return NSLocalizedString("Summaries are off. The Summarize button is hidden.", comment: "AI summaries on iOS: explains the Disabled choice")
		#endif
	}

	static var modelExplanation: String {
		NSLocalizedString("More capable models write better summaries and cost more for each one. Story summaries read several articles and compare them, so they gain most from a more capable model.", comment: "Stories settings: explains the choice of Claude models for AI summaries")
	}

	/// Why the Local choice cannot be used on this device right now.
	static func text(for reason: OnDeviceModelUnavailableReason) -> String {
		switch reason {
		case .deviceNotSupported:
			return NSLocalizedString("This device does not support Apple Intelligence.", comment: "AI summaries: why Local is unavailable: the device is not supported")
		case .systemTooOld:
			#if os(macOS)
			return NSLocalizedString("Apple Intelligence (Local) needs macOS 26 or later.", comment: "AI summaries: why Local is unavailable: the Mac’s system is too old")
			#else
			return NSLocalizedString("Apple Intelligence (Local) needs iOS 26 or later.", comment: "AI summaries: why Local is unavailable: the device’s system is too old")
			#endif
		case .appleIntelligenceOff:
			#if os(macOS)
			return NSLocalizedString("Apple Intelligence is turned off. Turn it on in System Settings.", comment: "AI summaries: why Local is unavailable on a Mac: Apple Intelligence is off")
			#else
			return NSLocalizedString("Apple Intelligence is turned off. Turn it on in Settings.", comment: "AI summaries: why Local is unavailable on an iPhone or iPad: Apple Intelligence is off")
			#endif
		case .modelNotReady:
			return NSLocalizedString("Apple’s on-device model is still downloading. Try again later.", comment: "AI summaries: why Local is unavailable: the model is not ready yet")
		case .other:
			return NSLocalizedString("Apple’s on-device model is not available right now.", comment: "AI summaries: why Local is unavailable: another reason")
		}
	}

	/// Why the Private Cloud Compute choice cannot be used (design 9b.3).
	static func text(for reason: PrivateCloudComputeUnavailableReason) -> String {
		switch reason {
		case .systemTooOld, .notBuilt:
			#if os(macOS)
			return NSLocalizedString("Needs macOS 27 or later.", comment: "AI summaries: why Private Cloud Compute is unavailable on a Mac: the system is too old")
			#else
			return NSLocalizedString("Needs iOS 27 or later.", comment: "AI summaries: why Private Cloud Compute is unavailable: the system is too old")
			#endif
		case .deviceNotEligible:
			return NSLocalizedString("This device does not support Apple Intelligence.", comment: "AI summaries: why Private Cloud Compute is unavailable: the device is not supported")
		case .notReady, .other:
			return NSLocalizedString("Not ready yet. Try again later.", comment: "AI summaries: why Private Cloud Compute is unavailable: not ready")
		}
	}

	// MARK: - Introduction (10.6)

	static var introductionTitle: String {
		sectionTitle
	}

	static var introductionText: String {
		NSLocalizedString("Wireloom can summarize the article you are reading, or a whole story across its sources. Choose how summaries are written.", comment: "AI summaries: the introduction text above the choices, in Settings and in the introduction")
	}

	/// Where the same settings are, named exactly.
	static var introductionSettingsNote: String {
		#if os(macOS)
		return NSLocalizedString("You can change these settings at any time in Wireloom > Settings > Stories.", comment: "Story summaries introduction on Mac: where the settings are")
		#else
		return NSLocalizedString("You can change these settings at any time in Settings › AI Summaries.", comment: "Story summaries introduction on iOS: where the settings are")
		#endif
	}

	// MARK: - Start setting (10.1b)

	static var startsImmediatelyLabel: String {
		NSLocalizedString("Start Summarizing Immediately when the AI Summary button is pressed.", comment: "Stories settings: switch (iOS) or checkbox (Mac) that makes the toolbar’s Summarize button start a summary at once")
	}

	static var startsImmediatelyFooter: String {
		NSLocalizedString("When this is on, pressing Summarize starts writing straight away: the story summary in Stories and Coverage Gaps, the article summary everywhere else. When it is off, the panel opens and waits for you to press Summarize Article or Summarize Story. Opening an article never starts a summary.", comment: "Stories settings: explains the setting that makes the Summarize button start at once")
	}

	// MARK: - Claude settings (10.2, 10.4, 10.5)

	static var claudeSectionTitle: String {
		name(for: .claude)
	}

	static var apiKeyLabel: String {
		NSLocalizedString("Anthropic API Key", comment: "Stories settings on iOS: the API key field")
	}

	static var storyModelLabel: String {
		NSLocalizedString("Model for Stories", comment: "Stories settings on iOS: the Claude model for story summaries")
	}

	static var articleModelLabel: String {
		NSLocalizedString("Model for Articles", comment: "Stories settings on iOS: the Claude model for article summaries")
	}

	// MARK: - Reading Limits (10.3)

	static var readingLimitsTitle: String {
		NSLocalizedString("Reading Limits", comment: "Stories settings on iOS: section of the limits on how much text a summary reads")
	}

	static var sourcesPerStoryLabel: String {
		NSLocalizedString("Sources per Story", comment: "Stories settings on iOS: how many sources a story summary reads")
	}

	static var textPerSourceLabel: String {
		NSLocalizedString("Text per Source", comment: "Stories settings on iOS: how much text a story summary reads from each source")
	}

	static var articleLengthLabel: String {
		NSLocalizedString("Article Length", comment: "Stories settings on iOS: how much of an article an article summary reads")
	}

	static var resetToDefaultsTitle: String {
		NSLocalizedString("Reset to Defaults", comment: "Stories settings: button that puts the three Reading Limits back to their defaults")
	}

	/// A Text per Source menu item, such as "About 1,000 words".
	static func textPerSourceOptionTitle(_ characters: Int) -> String {
		aboutWords(SummaryReadingLimits.approximateWords(forTextPerSource: characters) ?? characters / 6)
	}

	/// An Article Length menu item, such as "About 6,500 words".
	static func articleLengthOptionTitle(_ characters: Int) -> String {
		aboutWords(SummaryReadingLimits.approximateWords(forArticleLength: characters) ?? characters / 6)
	}

	/// The Reading Limits footer, which depends on the choice. Nil when the
	/// limits are hidden (Local and Disabled).
	static func readingLimitsFooter(for choice: SummaryProviderChoice) -> String? {
		switch choice {
		case .claude:
			NSLocalizedString("Wireloom reads at most this much before a summary is written. Higher limits give fuller summaries and use more of your Anthropic credit. When a story has more sources than the limit, Wireloom keeps at least one source from every lean.", comment: "Stories settings: footer of Reading Limits with Claude chosen")
		case .privateCloudCompute:
			NSLocalizedString("Wireloom reads at most this much before a summary is written. Higher limits give fuller summaries and use more of your daily limit. Apple’s model has its own size limit, so Wireloom shortens further when it has to.", comment: "Stories settings: footer of Reading Limits with Private Cloud Compute chosen")
		case .local, .disabled:
			nil
		}
	}

	// MARK: Mac settings labels (10.5)

	static var macSummariesLabel: String {
		NSLocalizedString("Summaries:", comment: "Stories settings on Mac: label of the pop-up button that chooses how AI summaries are written")
	}

	static var macAPIKeyLabel: String {
		NSLocalizedString("Anthropic API key:", comment: "Stories settings on Mac: label of the API key field")
	}

	static var macAPIKeyPlaceholder: String {
		NSLocalizedString("Paste your API key", comment: "Stories preferences: placeholder in the Anthropic API key field")
	}

	static var macStoryModelLabel: String {
		NSLocalizedString("Model for stories:", comment: "Stories settings on Mac: label of the Claude model for story summaries")
	}

	static var macArticleModelLabel: String {
		NSLocalizedString("Model for articles:", comment: "Stories settings on Mac: label of the Claude model for article summaries")
	}

	static var macSourcesPerStoryLabel: String {
		NSLocalizedString("Sources per story:", comment: "Stories settings on Mac: label of the number of sources a story summary reads")
	}

	static var macTextPerSourceLabel: String {
		NSLocalizedString("Text per source:", comment: "Stories settings on Mac: label of how much text is read from each source")
	}

	static var macArticleLengthLabel: String {
		NSLocalizedString("Article length:", comment: "Stories settings on Mac: label of how much of an article is read")
	}

	// MARK: - Toolbar, menus and links (3)

	/// The toolbar item's visible label on Mac.
	static var summarizeTitle: String {
		NSLocalizedString("Summarize", comment: "Toolbar button that opens the AI Summary panel and starts a summary")
	}

	static var summarizeArticleTitle: String {
		NSLocalizedString("Summarize Article", comment: "Command and button that summarizes the article being read")
	}

	static var summarizeStoryTitle: String {
		NSLocalizedString("Summarize Story", comment: "Command and button that summarizes the story of the article being read")
	}

	/// The Coverage section's link when a story summary is stored.
	static var showStorySummaryTitle: String {
		NSLocalizedString("Show Story Summary", comment: "Link in an article’s Coverage section that shows the stored story summary")
	}

	/// The toolbar button's tooltip and accessibility label: what a press does there.
	static func toolbarTitle(for scope: SummaryScope) -> String {
		scope == .story ? summarizeStoryTitle : summarizeArticleTitle
	}

	/// The Mac toolbar item's tooltip with summaries Disabled.
	static var disabledToolbarTooltip: String {
		NSLocalizedString("AI summaries are off. Turn them on in Settings > Stories.", comment: "Tooltip of the dimmed Summarize toolbar item on Mac when summaries are Disabled")
	}

	static var summarizingAccessibilityValue: String {
		NSLocalizedString("Summarizing", comment: "Accessibility value of the Summarize toolbar button while a summary is being made")
	}

	static var summaryAvailableAccessibilityValue: String {
		NSLocalizedString("Summary available", comment: "Accessibility value of the Summarize toolbar button when a summary exists for the article or its story")
	}

	// MARK: - Panel (4)

	static var panelTitle: String {
		NSLocalizedString("AI Summary", comment: "Title of the AI Summary panel")
	}

	static var summarizeAgainTitle: String {
		NSLocalizedString("Summarize Again", comment: "AI Summary panel’s More menu: writes a new summary")
	}

	static var copySummaryTitle: String {
		NSLocalizedString("Copy Summary", comment: "AI Summary panel’s More menu: copies the summary")
	}

	static var shareSummaryTitle: String {
		NSLocalizedString("Share Summary…", comment: "AI Summary panel’s More menu: shares the summary")
	}

	static var storiesSettingsTitle: String {
		#if os(macOS)
		return NSLocalizedString("Stories Settings…", comment: "AI Summary panel’s More menu: opens the Stories settings")
		#else
		return NSLocalizedString("AI Summaries Settings…", comment: "AI Summary panel’s More menu on iOS: opens the AI Summaries settings")
		#endif
	}

	/// The header's menu button.
	static var moreTitle: String {
		NSLocalizedString("More", comment: "AI Summary panel: accessibility label of the button that opens the menu with Summarize Again, Copy Summary, Share Summary and Stories Settings")
	}

	/// The sheet's close button.
	static var closeTitle: String {
		NSLocalizedString("Close", comment: "AI Summary panel: accessibility label of the button that closes the sheet")
	}

	/// A segment of the scope switch.
	static func scopeTitle(_ scope: SummaryScope) -> String {
		switch scope {
		case .article:
			NSLocalizedString("Article", comment: "AI Summary panel: the scope switch’s segment for the article’s summary")
		case .story:
			NSLocalizedString("Story", comment: "AI Summary panel: the scope switch’s segment for the story’s summary")
		}
	}

	// MARK: - Idle (5.1)

	static func idleTitle(for scope: SummaryScope) -> String {
		switch scope {
		case .article:
			NSLocalizedString("Summarize This Article", comment: "AI Summary panel: title of the idle state for an article")
		case .story:
			NSLocalizedString("Summarize This Story", comment: "AI Summary panel: title of the idle state for a story")
		}
	}

	/// The idle state's primary button.
	static func idleButtonTitle(for scope: SummaryScope) -> String {
		scope == .story ? summarizeStoryTitle : summarizeArticleTitle
	}

	/// The idle state's message (design 5.1).
	static func idleMessage(for idle: SummaryIdleState) -> String {
		let isSubset = idle.readSourceCount < idle.sourceCount
		let modelName = idle.modelName ?? ""
		switch (idle.choice, idle.scope) {
		case (.local, .article):
			return NSLocalizedString("Wireloom reads this article and writes a short summary on this device.", comment: "AI Summary idle message: Local, article")
		case (.local, .story):
			if isSubset {
				let format = NSLocalizedString("Wireloom reads %d of this story’s %d sources, then writes what happened and how coverage differs, on this device.", comment: "AI Summary idle message: Local, story with more sources than the limit; the numbers are sources read and the story’s sources")
				return String.localizedStringWithFormat(format, idle.readSourceCount, idle.sourceCount)
			}
			let format = NSLocalizedString("Wireloom reads all %d sources, then writes what happened and how coverage differs, on this device.", comment: "AI Summary idle message: Local, story; %d is the number of sources")
			return String.localizedStringWithFormat(format, idle.sourceCount)
		case (.privateCloudCompute, .article):
			return NSLocalizedString("Wireloom reads this article and sends its text to Apple’s Private Cloud Compute, where Apple’s larger model writes a short summary.", comment: "AI Summary idle message: Private Cloud Compute, article")
		case (.privateCloudCompute, .story):
			if isSubset {
				let format = NSLocalizedString("Wireloom reads %d of this story’s %d sources and sends their text, with source names and your lean labels, to Apple’s Private Cloud Compute, where Apple’s larger model writes the summary.", comment: "AI Summary idle message: Private Cloud Compute, story with more sources than the limit")
				return String.localizedStringWithFormat(format, idle.readSourceCount, idle.sourceCount)
			}
			let format = NSLocalizedString("Wireloom reads all %d sources and sends their text, with source names and your lean labels, to Apple’s Private Cloud Compute, where Apple’s larger model writes the summary.", comment: "AI Summary idle message: Private Cloud Compute, story; %d is the number of sources")
			return String.localizedStringWithFormat(format, idle.sourceCount)
		case (.claude, .article):
			let format = NSLocalizedString("Wireloom reads this article and sends its text to Anthropic, where %@ writes a short summary.", comment: "AI Summary idle message: Claude, article; %@ is the model, such as Claude Sonnet 5.5")
			return String.localizedStringWithFormat(format, modelName)
		case (.claude, .story):
			if isSubset {
				let format = NSLocalizedString("Wireloom reads %1$d of this story’s %2$d sources and sends their text, with source names and your lean labels, to Anthropic, where %3$@ writes the summary.", comment: "AI Summary idle message: Claude, story with more sources than the limit; sources read, the story’s sources, and the model")
				return String.localizedStringWithFormat(format, idle.readSourceCount, idle.sourceCount, modelName)
			}
			let format = NSLocalizedString("Wireloom reads all %1$d sources and sends their text, with source names and your lean labels, to Anthropic, where %2$@ writes the summary.", comment: "AI Summary idle message: Claude, story; the number of sources and the model, such as Claude Opus 5.5")
			return String.localizedStringWithFormat(format, idle.sourceCount, modelName)
		case (.disabled, _):
			return disabledNotice
		}
	}

	/// The provider line under the idle state's button: its text.
	static func providerLine(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			NSLocalizedString("On this device. Nothing is sent to an AI service.", comment: "AI Summary idle: provider line for Local")
		case .privateCloudCompute:
			NSLocalizedString("Sent to Apple’s Private Cloud Compute. No key, no charge.", comment: "AI Summary idle: provider line for Private Cloud Compute")
		case .claude:
			NSLocalizedString("Uses your Anthropic API key. Billed to your account.", comment: "AI Summary idle: provider line for Claude")
		case .disabled:
			""
		}
	}

	/// The provider line's SF Symbol.
	static func providerSymbolName(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			"lock.fill"
		case .privateCloudCompute:
			"cloud"
		case .claude:
			"key.fill"
		case .disabled:
			"nosign"
		}
	}

	/// The line under the coverage bar: "5 sources · 2 Left · 1 Center · 2 Right",
	/// and "· 1 unlabelled" when the story has sources with no lean label.
	static func coverageLine(for summary: CoverageSummary) -> String {
		var parts = [summary.sourceCountText]
		for side in CoverageSide.allCases {
			let sideCount = summary.count(for: side)
			if sideCount > 0 {
				let format = NSLocalizedString("%1$lld %2$@", comment: "AI Summary coverage line: a number of sources and their side, such as “2 Left”")
				parts.append(String.localizedStringWithFormat(format, sideCount, side.name))
			}
		}
		if summary.unlabelledCount > 0 {
			let format = NSLocalizedString("%lld unlabelled", comment: "AI Summary coverage line: the number of sources with no lean label, such as “1 unlabelled”")
			parts.append(String.localizedStringWithFormat(format, summary.unlabelledCount))
		}
		return parts.joined(separator: CoverageSummary.separator)
	}

	/// The line after Stop.
	static func text(for stopNote: SummaryStopNote) -> String {
		switch stopNote {
		case .nothingWritten:
			NSLocalizedString("Stopped. Nothing was written.", comment: "AI Summary idle: shown after Stop")
		case .stoppedBeforeSent:
			NSLocalizedString("Stopped before anything was sent.", comment: "AI Summary idle: shown after Stop while pages were still being read with Claude or Private Cloud Compute")
		}
	}

	/// Private Cloud Compute near its limit (design 9b.3), in orange.
	static var closeToDailyLimitText: String {
		NSLocalizedString("Close to today’s limit for Private Cloud Compute.", comment: "AI Summary: shown when Private Cloud Compute is close to its daily limit")
	}

	// MARK: - One-time confirmation (5.1b)

	static var confirmationTitle: String {
		NSLocalizedString("Summaries Now Use Article Text", comment: "AI Summary: title of the one-time notice for people who chose Claude before summaries read full pages")
	}

	static var confirmationMessage: String {
		NSLocalizedString("Wireloom now sends each article’s text to Anthropic, instead of headlines and excerpts. From now on, pressing Summarize sends the article straight away.", comment: "AI Summary: message of the one-time notice for people who chose Claude before summaries read full pages")
	}

	static var openStoriesSettingsTitle: String {
		#if os(macOS)
		return NSLocalizedString("Open Stories Settings", comment: "AI Summary: button that opens the Stories settings")
		#else
		return NSLocalizedString("Open AI Summaries Settings", comment: "AI Summary on iOS: button that opens the AI Summaries settings")
		#endif
	}

	/// The screen with the AI summary settings, as a sentence names it: "Add it in Stories settings."
	static var summarySettingsName: String {
		#if os(macOS)
		return NSLocalizedString("Stories settings", comment: "AI Summary errors on Mac: the name of the settings pane with the AI summary settings, inside a sentence")
		#else
		return NSLocalizedString("AI Summaries settings", comment: "AI Summary errors on iOS: the name of the settings screen with the AI summary settings, inside a sentence")
		#endif
	}

	// MARK: - Reading and writing (5.2, 5.3)

	static var readingArticleStatus: String {
		NSLocalizedString("Reading the article…", comment: "AI Summary: status while the article’s page is read")
	}

	static func readingSourcesStatus(_ progress: SummaryStageProgress) -> String {
		let format = NSLocalizedString("Reading sources… %1$d of %2$d", comment: "AI Summary: status while a story’s pages are read; pages done and all pages")
		return String.localizedStringWithFormat(format, progress.completed, progress.total)
	}

	/// The on-device second stage. "Summarizing sources…" in both scopes, as
	/// the design names it.
	static func condensingStatus(_ progress: SummaryStageProgress) -> String {
		let format = NSLocalizedString("Summarizing sources… %1$d of %2$d", comment: "AI Summary: status while the on-device model condenses long text in parts; parts done and all parts")
		return String.localizedStringWithFormat(format, progress.completed, progress.total)
	}

	static func writingStatus(for writer: SummaryWriter) -> String {
		switch writer {
		case .onDevice:
			return NSLocalizedString("Writing on this device…", comment: "AI Summary: status while the on-device model writes")
		case .privateCloudCompute:
			return NSLocalizedString("Apple’s cloud model is writing…", comment: "AI Summary: status while Private Cloud Compute writes")
		case .claude(let modelName):
			let format = NSLocalizedString("%@ is writing…", comment: "AI Summary: status while Claude writes; %@ is the model, such as Claude Opus 5.5")
			return String.localizedStringWithFormat(format, modelName)
		}
	}

	static var stopTitle: String {
		NSLocalizedString("Stop", comment: "AI Summary: button that stops a summary being made")
	}

	/// A source row's state word, or nil when it shows a spinner or a checkmark.
	/// "Feed text" rather than "Excerpt only" when the summary works only from
	/// feed text because Use Reader View Text is off.
	static func text(for row: SummarySourceRow) -> String? {
		text(for: row.state, isFromFeedTextOnly: row.isFromFeedTextOnly)
	}

	static func text(for state: SummarySourceRowState, isFromFeedTextOnly: Bool = false) -> String? {
		switch state {
		case .excerptOnly where isFromFeedTextOnly:
			NSLocalizedString("Feed text", comment: "AI Summary source row: Use Reader View Text is off, so the source was read from the text in its feed")
		case .excerptOnly:
			NSLocalizedString("Excerpt only", comment: "AI Summary source row: the page could not be read and the feed’s excerpt was used")
		case .notRead:
			NSLocalizedString("Not read", comment: "AI Summary source row: the source could not be read and was left out")
		case .waiting, .reading, .read:
			nil
		}
	}

	// MARK: - Finished summary (5.4, 5.5)

	static var keyPointsHeader: String {
		NSLocalizedString("Key Points", comment: "AI Summary: section header of an article summary’s points")
	}

	static var sourcesAgreeHeader: String {
		NSLocalizedString("Sources Agree", comment: "AI Summary: section header of what a story’s sources agree on")
	}

	static var howCoverageDiffersHeader: String {
		NSLocalizedString("How Coverage Differs", comment: "AI Summary: section header of how coverage differs by side")
	}

	static var sourcesHeader: String {
		NSLocalizedString("Sources", comment: "AI Summary: section header of a story summary’s source list")
	}

	static var noDifferenceText: String {
		NSLocalizedString("The coverage does not differ in a meaningful way.", comment: "AI Summary: shown instead of side rows when coverage does not differ, or only one side was read")
	}

	/// The row of the article being read, in place of a chevron.
	static var thisArticleTitle: String {
		NSLocalizedString("This article", comment: "AI Summary source row: marks the article being read")
	}

	static var unlabelledTitle: String {
		NSLocalizedString("Unlabelled", comment: "AI Summary source row: the source has no lean label")
	}

	/// The lean name in a source row: "Lean Left", or "Unlabelled".
	static func leanName(for row: SummarySourceRow) -> String {
		row.leanPosition?.name ?? unlabelledTitle
	}

	/// A side row's name: "Left", "Center" or "Right".
	static func sideName(_ side: LeanSide) -> String {
		coverageSide(side).name
	}

	static func coverageSide(_ side: LeanSide) -> CoverageSide {
		switch side {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	// MARK: - Attribution (5.7)

	/// The attribution line of a finished summary.
	static func attribution(for display: SummaryDisplay) -> String {
		attribution(writer: display.writer, scope: display.scope, readCount: display.readCount, excerptCount: display.excerptCount)
	}

	static func attribution(writer: SummaryWriter, scope: SummaryScope, readCount: Int, excerptCount: Int) -> String {
		switch scope {
		case .article:
			articleAttribution(writer: writer, isFromFeedText: readCount == 0 && excerptCount > 0)
		case .story:
			storyAttribution(writer: writer, readCount: readCount, excerptCount: excerptCount)
		}
	}

	/// "Summarized %@" with a relative date: "today at 09:41", "yesterday", "3 Dec".
	static func timestamp(for date: Date, now: Date = Date()) -> String {
		let format = NSLocalizedString("Summarized %@", comment: "AI Summary: when a summary was written; %@ is a relative date, such as “today at 09:41”, “yesterday” or “3 Dec”")
		return String.localizedStringWithFormat(format, relativeDate(date, now: now))
	}

	// MARK: - Earlier versions (5.8)

	static var earlierVersionNoticeText: String {
		NSLocalizedString("This summary was written from headlines and excerpts by an earlier version.", comment: "AI Summary notice on a summary stored by an earlier version")
	}

	static var updateTitle: String {
		NSLocalizedString("Update", comment: "AI Summary notice button: writes a new summary")
	}

	// MARK: - Notices (6)

	static func text(for notice: SummaryNotice) -> String {
		switch notice {
		case .sourcesJoined(let count):
			if count == 1 {
				return NSLocalizedString("1 source joined this story after this summary was written.", comment: "AI Summary notice: one source joined the story after the summary")
			}
			let format = NSLocalizedString("%d sources joined this story after this summary was written.", comment: "AI Summary notice: sources joined the story after the summary; %d is how many")
			return String.localizedStringWithFormat(format, count)
		case .storyChanged:
			return NSLocalizedString("This story has changed since this summary was written.", comment: "AI Summary notice: most of the summarized articles have left the story")
		case .articleUpdated:
			return NSLocalizedString("This article was updated after this summary was written.", comment: "AI Summary notice: the article changed after its summary")
		case .earlierVersion:
			return earlierVersionNoticeText
		case .writtenFromFeedTextOnly:
			return NSLocalizedString("This summary was written only from the text in the feed.", comment: "AI Summary notice, with Update: the summary was written from feed text, and Use Reader View Text has been turned on since")
		case .sourcesNotFullyRead(let count, let total):
			let format = NSLocalizedString("Wireloom could not read %1$d of %2$d sources in full.", comment: "AI Summary notice: some of a story’s sources were not read in full")
			return String.localizedStringWithFormat(format, count, total)
		case .articleFromFeedText:
			return NSLocalizedString("The page could not be read, so this summary is from the feed’s text.", comment: "AI Summary notice: the article’s page could not be read")
		case .coversFirstPart:
			return NSLocalizedString("This article is long. The summary covers its first part.", comment: "AI Summary notice: text was cut at the length limit")
		case .lowDataMode:
			return NSLocalizedString("Low Data Mode is on, so this summary is from feed text.", comment: "AI Summary notice: no pages were loaded because of Low Data Mode")
		case .coversSomeSources(let covered, let total):
			let format = NSLocalizedString("This summary covers %1$d of the story’s %2$d sources, chosen to include every lean.", comment: "AI Summary notice: the story had more sources than the limit")
			return String.localizedStringWithFormat(format, covered, total)
		}
	}

	// MARK: - Errors (5.6)

	/// The words, symbol and buttons of the error layout.
	struct FailureContent: Hashable, Sendable {
		let symbolName: String
		let title: String
		let message: String
		/// Primary first.
		let actions: [SummaryFailureAction]
	}

	static func failureContent(for failure: SummaryFailure) -> FailureContent {
		switch failure.error {
		case .pageUnreadable:
			return FailureContent(symbolName: "doc.text.magnifyingglass", title: NSLocalizedString("Could Not Read This Page", comment: "AI Summary error title"), message: NSLocalizedString("Reader View could not find the article’s text. The page may need a subscription or sign-in.", comment: "AI Summary error: the page could not be read and the feed has no text"), actions: [.tryAgain, .openInBrowser])
		case .noFeedText:
			return FailureContent(symbolName: "doc.text.magnifyingglass", title: NSLocalizedString("No Text in the Feed", comment: "AI Summary error title: the feed has no text for the article, and only feed text may be used"), message: NSLocalizedString("The feed has no text for this article, and Wireloom is working only from the text in the feed.", comment: "AI Summary error: the feed has no text for the article, and Use Reader View Text is off"), actions: [.openInBrowser])
		case .pageNotLoaded:
			return FailureContent(symbolName: "wifi.slash", title: noConnectionTitle, message: NSLocalizedString("Wireloom could not load the article’s page. Check your internet connection.", comment: "AI Summary error: the page could not be loaded"), actions: [.tryAgain])
		case .notEnoughSourcesRead(let readCount, let totalCount):
			let format = NSLocalizedString("Wireloom could read only %1$d of %2$d sources. A story summary needs at least two.", comment: "AI Summary error: too few of a story’s sources could be read")
			return FailureContent(symbolName: "doc.text.magnifyingglass", title: NSLocalizedString("Not Enough Sources Could Be Read", comment: "AI Summary error title"), message: String.localizedStringWithFormat(format, readCount, totalCount), actions: [.tryAgain, .summarizeArticle])
		default:
			switch failure.provider {
			case .claude:
				return claudeFailureContent(for: failure)
			case .onDevice:
				return onDeviceFailureContent(for: failure)
			case .privateCloudCompute:
				return privateCloudFailureContent(for: failure)
			}
		}
	}

	/// A button of the error layout.
	static func title(for action: SummaryFailureAction) -> String {
		switch action {
		case .openSettings:
			openStoriesSettingsTitle
		case .tryAgain:
			NSLocalizedString("Try Again", comment: "AI Summary error button: asks again")
		case .openInBrowser:
			NSLocalizedString("Open in Browser", comment: "AI Summary error button: opens the article’s page")
		case .summarizeArticle:
			summarizeArticleTitle
		case .seeOptions:
			NSLocalizedString("See Options", comment: "AI Summary error button: shows the system’s options for Private Cloud Compute’s limit")
		case .summarizeOnThisDevice:
			NSLocalizedString("Summarize on This Device", comment: "AI Summary error button: runs this request on the on-device model")
		}
	}

	// MARK: - Accessibility (8)

	static var scopeAccessibilityLabel: String {
		NSLocalizedString("Summary scope", comment: "Accessibility label of the AI Summary panel’s Article | Story switch")
	}

	/// The lead sentence's label: "Summary." then the sentence.
	static func leadAccessibilityLabel(_ lead: String) -> String {
		let format = NSLocalizedString("Summary. %@", comment: "Accessibility label of a summary’s lead sentence; %@ is the sentence")
		return String.localizedStringWithFormat(format, lead)
	}

	/// A Sources card row: "Meridian Post, Lean Left, read in full. Opens the article."
	static func sourceRowAccessibilityLabel(_ row: SummarySourceRow) -> String {
		let positionName = leanName(for: row)
		let format: String
		switch row.state {
		case .excerptOnly where row.isFromFeedTextOnly:
			format = NSLocalizedString("%1$@, %2$@, feed text. Opens the article.", comment: "Accessibility label of an AI Summary source row read from its feed text because Use Reader View Text is off; source name and lean")
		case .excerptOnly:
			format = NSLocalizedString("%1$@, %2$@, excerpt only. Opens the article.", comment: "Accessibility label of an AI Summary source row read from its excerpt; source name and lean")
		case .notRead:
			format = NSLocalizedString("%1$@, %2$@, not read. Opens the article.", comment: "Accessibility label of an AI Summary source row that was not read; source name and lean")
		case .read, .waiting, .reading:
			format = NSLocalizedString("%1$@, %2$@, read in full. Opens the article.", comment: "Accessibility label of an AI Summary source row read in full; source name and lean")
		}
		return String.localizedStringWithFormat(format, row.sourceName, positionName)
	}

	/// The Sources card row of the article being read, which opens nothing:
	/// "Meridian Post, Lean Left, this article."
	static func currentArticleRowAccessibilityLabel(_ row: SummarySourceRow) -> String {
		let format = NSLocalizedString("%1$@, %2$@, this article.", comment: "Accessibility label of the AI Summary source row of the article being read; source name and lean")
		return String.localizedStringWithFormat(format, row.sourceName, leanName(for: row))
	}

	/// A source row while the sources are read: "Meridian Post, Lean Left".
	static func readingRowAccessibilityLabel(_ row: SummarySourceRow) -> String {
		let format = NSLocalizedString("%1$@, %2$@", comment: "Accessibility label of an AI Summary source row while sources are read; source name and lean")
		return String.localizedStringWithFormat(format, row.sourceName, leanName(for: row))
	}

	/// A source row's accessibility value while the sources are read.
	static func readingRowAccessibilityValue(_ row: SummarySourceRow) -> String {
		switch row.state {
		case .waiting, .reading:
			NSLocalizedString("Reading", comment: "Accessibility value of an AI Summary source row whose page is being read")
		case .read:
			NSLocalizedString("Read", comment: "Accessibility value of an AI Summary source row whose page was read")
		case .excerptOnly, .notRead:
			text(for: row) ?? ""
		}
	}

	/// A side row as one element: "Left. Meridian Post and Open Current. …text".
	static func sideRowAccessibilityLabel(sideName: String, sourceNames: [String], text: String) -> String {
		guard !sourceNames.isEmpty else {
			let format = NSLocalizedString("%1$@. %2$@", comment: "Accessibility label of an AI Summary side row with no source names; the side and its text")
			return String.localizedStringWithFormat(format, sideName, text)
		}
		let format = NSLocalizedString("%1$@. %2$@. %3$@", comment: "Accessibility label of an AI Summary side row; the side, its source names and its text")
		return String.localizedStringWithFormat(format, sideName, ListFormatter.localizedString(byJoining: sourceNames), text)
	}

	static var readingSourcesAnnouncement: String {
		NSLocalizedString("Reading sources", comment: "VoiceOver announcement when an AI summary starts reading pages")
	}

	static var writingSummaryAnnouncement: String {
		NSLocalizedString("Writing summary", comment: "VoiceOver announcement when an AI summary starts being written")
	}

	static var summaryReadyAnnouncement: String {
		NSLocalizedString("Summary ready", comment: "VoiceOver announcement when an AI summary is finished")
	}

	// MARK: - Use Reader View Text (PrePublishPlan B)

	/// The warning's title, in bold before its text.
	static var incompleteDataWarningTitle: String {
		NSLocalizedString("Limited source text.", comment: "AI Summary and Coverage Gap panel: title of the warning that the feed text is short")
	}

	/// The warning's text. `isCoverageGap` is the Coverage Gap panel's What
	/// the Coverage Emphasises section, which says "analysis".
	static func incompleteDataWarningText(for warning: SummaryIncompleteDataWarning, isCoverageGap: Bool = false) -> String {
		let shortText: String
		if warning.isArticleScope {
			shortText = NSLocalizedString("Wireloom is working only from the text in the feed, which is short for this article.", comment: "AI Summary warning: the article’s feed text is short")
		} else if warning.isEverySource {
			let format = NSLocalizedString("Wireloom is working only from the text in the feed, which is short for all %d sources.", comment: "AI Summary warning: the feed text of every source is short; %d is the number of sources")
			shortText = String.localizedStringWithFormat(format, warning.totalSourceCount)
		} else {
			let format = NSLocalizedString("Wireloom is working only from the text in the feed, which is short for %1$d of %2$d sources.", comment: "AI Summary warning: some sources’ feed text is short; sources with short text and all sources")
			shortText = String.localizedStringWithFormat(format, warning.shortSourceCount, warning.totalSourceCount)
		}
		let incompleteText = isCoverageGap
			? NSLocalizedString("This analysis may be incomplete.", comment: "Coverage Gap panel warning: the AI comparison may be incomplete because the feed text is short")
			: NSLocalizedString("This summary may be incomplete.", comment: "AI Summary warning: the summary may be incomplete because the feed text is short")
		return "\(shortText) \(incompleteText)"
	}

	/// The warning's button, which opens the disclaimer.
	static var useReaderViewTextButtonTitle: String {
		NSLocalizedString("Use Reader View Text…", comment: "AI Summary warning: button that opens the disclaimer for Use Reader View Text")
	}

	static var readerViewTextDisclaimerTitle: String {
		NSLocalizedString("Use Reader View Text for AI Summaries?", comment: "Title of the disclaimer shown before Use Reader View Text is turned on")
	}

	/// The disclaimer's message for the current choice, the same on every
	/// platform: three paragraphs, with a sentence after the first that says
	/// where the text goes when it leaves the device.
	static var readerViewTextDisclaimerMessage: String {
		readerViewTextDisclaimerMessage(for: StorySummarySettings.choice)
	}

	static func readerViewTextDisclaimerMessage(for choice: SummaryProviderChoice) -> String {
		var firstParagraph = NSLocalizedString("Wireloom will load each article’s web page on this device and use its full text to write AI Summaries and Coverage Gap analysis, instead of only the text in the feed.", comment: "Use Reader View Text disclaimer: first paragraph")
		switch choice {
		case .claude:
			firstParagraph += " " + NSLocalizedString("That text is sent to Anthropic with your API key.", comment: "Use Reader View Text disclaimer: added after the first paragraph when summaries are written by Claude")
		case .privateCloudCompute:
			firstParagraph += " " + NSLocalizedString("That text is sent to Apple’s Private Cloud Compute.", comment: "Use Reader View Text disclaimer: added after the first paragraph when summaries are written with Private Cloud Compute")
		case .local, .disabled:
			break
		}
		let termsParagraph = NSLocalizedString("Some publishers’ terms of service do not allow their pages to be read or processed by automated tools or AI. Turning this on could violate the terms of service of some of your feeds. You are responsible for checking the terms of the sources you subscribe to.", comment: "Use Reader View Text disclaimer: second paragraph")
		#if os(macOS)
		let settingsParagraph = NSLocalizedString("You can turn this off at any time in Settings > Stories.", comment: "Use Reader View Text disclaimer: last paragraph")
		#else
		let settingsParagraph = NSLocalizedString("You can turn this off at any time in Settings > AI Summaries.", comment: "Use Reader View Text disclaimer on iOS: last paragraph")
		#endif
		return [firstParagraph, termsParagraph, settingsParagraph].joined(separator: "\n\n")
	}

	/// The disclaimer's default button, which changes nothing.
	static var readerViewTextDisclaimerCancelTitle: String {
		NSLocalizedString("Cancel", comment: "Use Reader View Text disclaimer: button that leaves the setting off")
	}

	/// The disclaimer's button that turns the setting on.
	static var readerViewTextDisclaimerAcceptTitle: String {
		NSLocalizedString("I Understand, Turn On", comment: "Use Reader View Text disclaimer: button that accepts and turns the setting on")
	}

	/// The switch (iOS) or checkbox (Mac) in Settings > Stories.
	static var readerViewTextSettingLabel: String {
		NSLocalizedString("Use Reader View Text", comment: "Stories settings: switch (iOS) or checkbox (Mac) that lets AI Summaries and Coverage Gap analysis load article pages")
	}

	static var readerViewTextSettingFooter: String {
		NSLocalizedString("When off, AI Summaries and Coverage Gap analysis use only the text in each feed. When on, Wireloom loads each article’s page on this device and uses its full text.", comment: "Stories settings: explains Use Reader View Text")
	}

	// MARK: - Hiding the warning (PrePublishDesign 5.2)

	/// The accessibility label of the warning's close button (`xmark`).
	static var hideWarningAccessibilityLabel: String {
		NSLocalizedString("Hide warning", comment: "AI Summary and Coverage Gap panel: accessibility label of the close button on the Limited source text warning")
	}

	/// The text of the popover the close button opens.
	static var hideWarningPopoverText: String {
		NSLocalizedString("Hide this warning?", comment: "AI Summary and Coverage Gap panel: question in the popover opened by the warning’s close button")
	}

	/// The popover's first button: hides the warning for this article or story.
	static var hideWarningJustThisOneTitle: String {
		NSLocalizedString("Just This One", comment: "AI Summary and Coverage Gap panel: popover button that hides the Limited source text warning for this article or story only")
	}

	/// The popover's second button: turns Warn About Limited Source Text off.
	static var hideWarningEverywhereTitle: String {
		NSLocalizedString("For All Articles and Stories", comment: "AI Summary and Coverage Gap panel: popover button that turns off the Limited source text warning everywhere")
	}

	/// The switch (iOS) or checkbox (Mac) in Settings > Stories, under Use Reader View Text.
	static var limitedSourceTextWarningSettingLabel: String {
		NSLocalizedString("Warn About Limited Source Text", comment: "Stories settings: switch (iOS) or checkbox (Mac) that shows the Limited source text warning")
	}

	static var limitedSourceTextWarningSettingFooter: String {
		NSLocalizedString("Shows a warning in AI Summary and Coverage Gap analysis when a feed carries too little text.", comment: "Stories settings: explains Warn About Limited Source Text")
	}

	// MARK: - Copy and Share (4.1)

	/// The summary as plain text for Copy Summary and Share Summary…, with
	/// the attribution line at the end.
	static func plainText(for display: SummaryDisplay) -> String {
		var paragraphs = [String]()
		if display.isEarlierVersion {
			paragraphs.append(contentsOf: display.earlierVersionParagraphs)
		} else {
			if let lead = display.output.lead {
				paragraphs.append(lead)
			}
			switch display.scope {
			case .article:
				if !display.output.points.isEmpty {
					paragraphs.append(([keyPointsHeader] + display.output.points.map { "• \($0)" }).joined(separator: "\n"))
				}
			case .story:
				if !display.output.agreements.isEmpty {
					paragraphs.append(([sourcesAgreeHeader] + display.output.agreements.map { "• \($0)" }).joined(separator: "\n"))
				}
				var differences = [howCoverageDiffersHeader]
				if display.showsSideRows {
					for side in display.sidesWithRows {
						if let sideText = display.output.text(for: side) {
							differences.append("\(sideName(side)): \(sideText)")
						}
					}
				} else {
					differences.append(noDifferenceText)
				}
				paragraphs.append(differences.joined(separator: "\n"))
			}
		}
		// An earlier version's summary was written from headlines and excerpts, not reader text.
		paragraphs.append(display.isEarlierVersion ? earlierVersionNoticeText : attribution(for: display))
		return paragraphs.joined(separator: "\n\n")
	}
}

// MARK: - Private

private extension StorySummaryStrings {

	static var noConnectionTitle: String {
		NSLocalizedString("No Connection", comment: "AI Summary error title")
	}

	static var couldNotSummarizeTitle: String {
		NSLocalizedString("Could Not Summarize", comment: "AI Summary error title")
	}

	static var summaryDeclinedTitle: String {
		NSLocalizedString("Summary Declined", comment: "AI Summary error title")
	}

	static var notAvailableOnThisDeviceTitle: String {
		#if os(macOS)
		return NSLocalizedString("Not Available on This Mac", comment: "AI Summary error title on Mac")
		#else
		return NSLocalizedString("Not Available on This Device", comment: "AI Summary error title on iPhone and iPad")
		#endif
	}

	static var needsNewerSystemTitle: String {
		NSLocalizedString("Needs a Newer System", comment: "AI Summary error title")
	}

	static var languageNotSupportedTitle: String {
		NSLocalizedString("Language Not Supported", comment: "AI Summary error title")
	}

	static func aboutWords(_ words: Int) -> String {
		let format = NSLocalizedString("About %@ words", comment: "Stories settings: a Reading Limits menu item; %@ is a number of words, such as 1,000")
		return String.localizedStringWithFormat(format, words.formatted())
	}

	static func claudeFailureContent(for failure: SummaryFailure) -> FailureContent {
		let isStory = failure.scope == .story
		switch failure.error {
		case .noAPIKey:
			return FailureContent(symbolName: "key", title: NSLocalizedString("Add Your Anthropic API Key", comment: "AI Summary error title"), message: String.localizedStringWithFormat(NSLocalizedString("Claude summaries use your own Anthropic API key. Add it in %@. Nothing has been sent.", comment: "AI Summary error: Claude chosen and no key stored; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName), actions: [.openSettings])
		case .invalidAPIKey:
			return FailureContent(symbolName: "key.slash", title: NSLocalizedString("API Key Not Accepted", comment: "AI Summary error title"), message: String.localizedStringWithFormat(NSLocalizedString("Anthropic did not accept your API key. Check it in %@.", comment: "AI Summary error: the API key was rejected; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName), actions: [.openSettings, .tryAgain])
		case .billing:
			return FailureContent(symbolName: "creditcard", title: NSLocalizedString("Billing Problem", comment: "AI Summary error title"), message: NSLocalizedString("Anthropic reported a billing problem with your account.", comment: "AI Summary error: billing problem"), actions: [.tryAgain])
		case .permissionDenied:
			return FailureContent(symbolName: "lock", title: NSLocalizedString("Key Not Allowed", comment: "AI Summary error title"), message: NSLocalizedString("Your Anthropic API key is not allowed to make this request.", comment: "AI Summary error: permission denied"), actions: [.openSettings])
		case .modelUnavailable:
			let format = NSLocalizedString("%1$@ is not available to your Anthropic account. Choose another model in %2$@.", comment: "AI Summary error: the model is not available; %1$@ is the model, such as Claude Opus 5.5; %2$@ is where the settings are, such as AI Summaries settings")
			return FailureContent(symbolName: "questionmark.circle", title: NSLocalizedString("Model Not Available", comment: "AI Summary error title"), message: String.localizedStringWithFormat(format, failure.modelName ?? "", summarySettingsName), actions: [.openSettings])
		case .rateLimited:
			return FailureContent(symbolName: "hourglass", title: NSLocalizedString("Too Many Requests", comment: "AI Summary error title"), message: NSLocalizedString("Anthropic is limiting requests from your account. Try again in a minute.", comment: "AI Summary error: rate limited"), actions: [.tryAgain])
		case .overloaded, .serverError:
			return FailureContent(symbolName: "exclamationmark.icloud", title: NSLocalizedString("Anthropic Is Busy", comment: "AI Summary error title"), message: NSLocalizedString("Anthropic is busy or unavailable right now. Try again later.", comment: "AI Summary error: overloaded or server error"), actions: [.tryAgain])
		case .network:
			return FailureContent(symbolName: "wifi.slash", title: noConnectionTitle, message: NSLocalizedString("Wireloom could not reach Anthropic. Check your internet connection.", comment: "AI Summary error: network failure reaching Anthropic"), actions: [.tryAgain])
		case .refused:
			let message = isStory ? NSLocalizedString("Claude declined to summarize this story.", comment: "AI Summary error: Claude declined, story") : NSLocalizedString("Claude declined to summarize this article.", comment: "AI Summary error: Claude declined, article")
			return FailureContent(symbolName: "hand.raised", title: summaryDeclinedTitle, message: message, actions: [.tryAgain])
		case .truncated, .emptyResponse:
			return FailureContent(symbolName: "exclamationmark.triangle", title: NSLocalizedString("Summary Incomplete", comment: "AI Summary error title"), message: NSLocalizedString("Claude did not return a complete summary.", comment: "AI Summary error: the reply was cut off or empty"), actions: [.tryAgain])
		default:
			let message = isStory ? NSLocalizedString("Anthropic could not summarize this story.", comment: "AI Summary error: another Anthropic failure, story") : NSLocalizedString("Anthropic could not summarize this article.", comment: "AI Summary error: another Anthropic failure, article")
			return FailureContent(symbolName: "exclamationmark.triangle", title: couldNotSummarizeTitle, message: message, actions: [.tryAgain])
		}
	}

	static func onDeviceFailureContent(for failure: SummaryFailure) -> FailureContent {
		let isStory = failure.scope == .story
		switch failure.error {
		case .onDeviceModelUnavailable(.deviceNotSupported):
			return FailureContent(symbolName: "exclamationmark.triangle", title: notAvailableOnThisDeviceTitle, message: String.localizedStringWithFormat(NSLocalizedString("This device does not support Apple Intelligence (Local). You can choose another option in %@.", comment: "AI Summary error: Local, device not supported; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName), actions: [.openSettings])
		case .onDeviceModelUnavailable(.systemTooOld):
			#if os(macOS)
			let message = String.localizedStringWithFormat(NSLocalizedString("Apple Intelligence (Local) needs macOS 26 or later. You can choose another option in %@.", comment: "AI Summary error on Mac: Local, system too old; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName)
			#else
			let message = String.localizedStringWithFormat(NSLocalizedString("Apple Intelligence (Local) needs iOS 26 or later. You can choose another option in %@.", comment: "AI Summary error: Local, system too old; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName)
			#endif
			return FailureContent(symbolName: "exclamationmark.triangle", title: needsNewerSystemTitle, message: message, actions: [.openSettings])
		case .onDeviceModelUnavailable(.appleIntelligenceOff):
			#if os(macOS)
			let message = NSLocalizedString("Apple Intelligence (Local) uses Apple’s on-device model. Turn on Apple Intelligence in System Settings, then try again.", comment: "AI Summary error on Mac: Local, Apple Intelligence off")
			#else
			let message = NSLocalizedString("Apple Intelligence (Local) uses Apple’s on-device model. Turn on Apple Intelligence in Settings, then try again.", comment: "AI Summary error: Local, Apple Intelligence off")
			#endif
			return FailureContent(symbolName: "switch.2", title: NSLocalizedString("Apple Intelligence Is Off", comment: "AI Summary error title"), message: message, actions: [.tryAgain])
		case .onDeviceModelUnavailable(.modelNotReady):
			return FailureContent(symbolName: "arrow.down.circle", title: NSLocalizedString("Model Still Downloading", comment: "AI Summary error title"), message: NSLocalizedString("Apple’s on-device model is still downloading. Try again in a little while.", comment: "AI Summary error: Local, model downloading"), actions: [.tryAgain])
		case .contextWindowExceeded:
			let message = isStory ? NSLocalizedString("This story is too long for Apple’s on-device model to summarize.", comment: "AI Summary error: Local, too long, story") : NSLocalizedString("This article is too long for Apple’s on-device model to summarize.", comment: "AI Summary error: Local, too long, article")
			return FailureContent(symbolName: "text.justify.leading", title: NSLocalizedString("Too Long for This Device", comment: "AI Summary error title"), message: message, actions: [.tryAgain])
		case .unsupportedLanguage:
			let message = isStory ? NSLocalizedString("Apple’s on-device model does not support this story’s language.", comment: "AI Summary error: Local, language, story") : NSLocalizedString("Apple’s on-device model does not support this article’s language.", comment: "AI Summary error: Local, language, article")
			return FailureContent(symbolName: "globe", title: languageNotSupportedTitle, message: message, actions: [])
		case .refused:
			let message = isStory ? NSLocalizedString("The on-device model declined to summarize this story.", comment: "AI Summary error: Local declined, story") : NSLocalizedString("The on-device model declined to summarize this article.", comment: "AI Summary error: Local declined, article")
			return FailureContent(symbolName: "hand.raised", title: summaryDeclinedTitle, message: message, actions: [.tryAgain])
		case .rateLimited, .overloaded:
			return FailureContent(symbolName: "hourglass", title: NSLocalizedString("Model Is Busy", comment: "AI Summary error title"), message: NSLocalizedString("The on-device model is busy. Try again in a minute.", comment: "AI Summary error: Local busy"), actions: [.tryAgain])
		default:
			let message = isStory ? NSLocalizedString("The on-device model could not summarize this story.", comment: "AI Summary error: another Local failure, story") : NSLocalizedString("The on-device model could not summarize this article.", comment: "AI Summary error: another Local failure, article")
			return FailureContent(symbolName: "exclamationmark.triangle", title: couldNotSummarizeTitle, message: message, actions: [.tryAgain])
		}
	}

	static func privateCloudFailureContent(for failure: SummaryFailure) -> FailureContent {
		let isStory = failure.scope == .story
		let onDeviceAction: [SummaryFailureAction] = failure.isLocalAvailable ? [.summarizeOnThisDevice] : []
		switch failure.error {
		case .dailyLimitReached(let resetDate):
			let message: String
			if let resetDate {
				let format = NSLocalizedString("You have reached today’s limit for Apple’s Private Cloud Compute. It resets %@.", comment: "AI Summary error: Private Cloud Compute daily limit; %@ is when it resets, such as “today at 21:00”")
				message = String.localizedStringWithFormat(format, relativeDate(resetDate, now: Date()))
			} else {
				message = NSLocalizedString("You have reached today’s limit for Apple’s Private Cloud Compute. It resets tomorrow.", comment: "AI Summary error: Private Cloud Compute daily limit, no reset time")
			}
			// See Options appears only when the system offers one, which this build cannot ask.
			return FailureContent(symbolName: "gauge.with.dots.needle.100percent", title: NSLocalizedString("Daily Limit Reached", comment: "AI Summary error title"), message: message, actions: onDeviceAction)
		case .privateCloudComputeUnavailable(.deviceNotEligible):
			return FailureContent(symbolName: "exclamationmark.triangle", title: notAvailableOnThisDeviceTitle, message: String.localizedStringWithFormat(NSLocalizedString("This device does not support Apple Intelligence, which Private Cloud Compute needs. You can choose another option in %@.", comment: "AI Summary error: Private Cloud Compute, device not eligible; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName), actions: [.openSettings])
		case .privateCloudComputeUnavailable(.systemTooOld), .privateCloudComputeUnavailable(.notBuilt):
			#if os(macOS)
			let message = String.localizedStringWithFormat(NSLocalizedString("Private Cloud Compute needs macOS 27 or later. You can choose another option in %@.", comment: "AI Summary error on Mac: Private Cloud Compute, system too old; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName)
			#else
			let message = String.localizedStringWithFormat(NSLocalizedString("Private Cloud Compute needs iOS 27 or later. You can choose another option in %@.", comment: "AI Summary error: Private Cloud Compute, system too old; %@ is where the settings are, such as AI Summaries settings"), summarySettingsName)
			#endif
			return FailureContent(symbolName: "exclamationmark.triangle", title: needsNewerSystemTitle, message: message, actions: [.openSettings])
		case .privateCloudComputeUnavailable(.notReady), .privateCloudComputeUnavailable(.other):
			return FailureContent(symbolName: "hourglass", title: NSLocalizedString("Not Ready Yet", comment: "AI Summary error title"), message: NSLocalizedString("Apple’s Private Cloud Compute is not ready on this device yet. Try again in a little while.", comment: "AI Summary error: Private Cloud Compute not ready"), actions: [.tryAgain])
		case .network:
			return FailureContent(symbolName: "wifi.slash", title: noConnectionTitle, message: NSLocalizedString("Wireloom could not reach Apple’s Private Cloud Compute. Check your internet connection.", comment: "AI Summary error: network failure reaching Private Cloud Compute"), actions: [.tryAgain] + onDeviceAction)
		case .unsupportedLanguage:
			let message = isStory ? NSLocalizedString("Apple’s cloud model does not support this story’s language.", comment: "AI Summary error: Private Cloud Compute, language, story") : NSLocalizedString("Apple’s cloud model does not support this article’s language.", comment: "AI Summary error: Private Cloud Compute, language, article")
			return FailureContent(symbolName: "globe", title: languageNotSupportedTitle, message: message, actions: [])
		case .refused:
			let message = isStory ? NSLocalizedString("Apple’s cloud model declined to summarize this story.", comment: "AI Summary error: Private Cloud Compute declined, story") : NSLocalizedString("Apple’s cloud model declined to summarize this article.", comment: "AI Summary error: Private Cloud Compute declined, article")
			return FailureContent(symbolName: "hand.raised", title: summaryDeclinedTitle, message: message, actions: [.tryAgain])
		default:
			let message = isStory ? NSLocalizedString("Apple’s Private Cloud Compute could not summarize this story.", comment: "AI Summary error: another Private Cloud Compute failure, story") : NSLocalizedString("Apple’s Private Cloud Compute could not summarize this article.", comment: "AI Summary error: another Private Cloud Compute failure, article")
			return FailureContent(symbolName: "exclamationmark.triangle", title: couldNotSummarizeTitle, message: message, actions: [.tryAgain])
		}
	}

	static func articleAttribution(writer: SummaryWriter, isFromFeedText: Bool) -> String {
		switch writer {
		case .onDevice:
			if isFromFeedText {
				return NSLocalizedString("Written on this device by Apple’s on-device model from this article’s feed text. AI summaries can contain mistakes.", comment: "AI Summary attribution: on-device, article, from feed text")
			}
			return NSLocalizedString("Written on this device by Apple’s on-device model from this article’s reader text. AI summaries can contain mistakes.", comment: "AI Summary attribution: on-device, article")
		case .privateCloudCompute:
			if isFromFeedText {
				return NSLocalizedString("Written by Apple’s model on Private Cloud Compute from this article’s feed text. AI summaries can contain mistakes.", comment: "AI Summary attribution: Private Cloud Compute, article, from feed text")
			}
			return NSLocalizedString("Written by Apple’s model on Private Cloud Compute from this article’s reader text. AI summaries can contain mistakes.", comment: "AI Summary attribution: Private Cloud Compute, article")
		case .claude(let modelName):
			let format: String
			if isFromFeedText {
				format = NSLocalizedString("Written by %@ from this article’s feed text. AI summaries can contain mistakes.", comment: "AI Summary attribution: Claude, article, from feed text; %@ is the model")
			} else {
				format = NSLocalizedString("Written by %@ from this article’s reader text. AI summaries can contain mistakes.", comment: "AI Summary attribution: Claude, article; %@ is the model")
			}
			return String.localizedStringWithFormat(format, modelName)
		}
	}

	static func storyAttribution(writer: SummaryWriter, readCount: Int, excerptCount: Int) -> String {
		if readCount == 0 && excerptCount > 0 {
			return storyFeedTextAttribution(writer: writer, sourceCount: excerptCount)
		}
		let usesExcerpts = excerptCount > 0
		switch writer {
		case .onDevice:
			if usesExcerpts {
				let format = NSLocalizedString("Written on this device by Apple’s on-device model from the reader text of %1$d sources and the feed excerpts of %2$d. AI summaries can contain mistakes.", comment: "AI Summary attribution: on-device, story, with feed excerpts; sources read and sources from excerpts")
				return String.localizedStringWithFormat(format, readCount, excerptCount)
			}
			let format = NSLocalizedString("Written on this device by Apple’s on-device model from the reader text of %d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: on-device, story; %d is the number of sources")
			return String.localizedStringWithFormat(format, readCount)
		case .privateCloudCompute:
			if usesExcerpts {
				let format = NSLocalizedString("Written by Apple’s model on Private Cloud Compute from the reader text of %1$d sources and the feed excerpts of %2$d. AI summaries can contain mistakes.", comment: "AI Summary attribution: Private Cloud Compute, story, with feed excerpts")
				return String.localizedStringWithFormat(format, readCount, excerptCount)
			}
			let format = NSLocalizedString("Written by Apple’s model on Private Cloud Compute from the reader text of %d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: Private Cloud Compute, story; %d is the number of sources")
			return String.localizedStringWithFormat(format, readCount)
		case .claude(let modelName):
			if usesExcerpts {
				let format = NSLocalizedString("Written by %1$@ from the reader text of %2$d sources and the feed excerpts of %3$d. AI summaries can contain mistakes.", comment: "AI Summary attribution: Claude, story, with feed excerpts; the model, sources read and sources from excerpts")
				return String.localizedStringWithFormat(format, modelName, readCount, excerptCount)
			}
			let format = NSLocalizedString("Written by %1$@ from the reader text of %2$d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: Claude, story; the model and the number of sources")
			return String.localizedStringWithFormat(format, modelName, readCount)
		}
	}

	/// A story summary written from feed text alone: no page was read.
	static func storyFeedTextAttribution(writer: SummaryWriter, sourceCount: Int) -> String {
		switch writer {
		case .onDevice:
			let format = NSLocalizedString("Written on this device by Apple’s on-device model from the feed text of %d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: on-device, story, from feed text only; %d is the number of sources")
			return String.localizedStringWithFormat(format, sourceCount)
		case .privateCloudCompute:
			let format = NSLocalizedString("Written by Apple’s model on Private Cloud Compute from the feed text of %d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: Private Cloud Compute, story, from feed text only; %d is the number of sources")
			return String.localizedStringWithFormat(format, sourceCount)
		case .claude(let modelName):
			let format = NSLocalizedString("Written by %1$@ from the feed text of %2$d sources. AI summaries can contain mistakes.", comment: "AI Summary attribution: Claude, story, from feed text only; the model and the number of sources")
			return String.localizedStringWithFormat(format, modelName, sourceCount)
		}
	}

	/// "today at 09:41", "yesterday", or "3 Dec", in the middle of a sentence.
	static func relativeDate(_ date: Date, now: Date) -> String {
		let calendar = Calendar.current
		let formatter = DateFormatter()
		formatter.formattingContext = .middleOfSentence
		if calendar.isDate(date, inSameDayAs: now) {
			formatter.doesRelativeDateFormatting = true
			formatter.dateStyle = .medium
			formatter.timeStyle = .short
		} else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
			formatter.doesRelativeDateFormatting = true
			formatter.dateStyle = .medium
			formatter.timeStyle = .none
		} else {
			formatter.setLocalizedDateFormatFromTemplate("dMMM")
		}
		return formatter.string(from: date)
	}
}
