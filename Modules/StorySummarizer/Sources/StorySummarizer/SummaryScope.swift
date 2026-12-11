//
//  SummaryScope.swift
//  StorySummarizer
//
//  What a summary covers (one article, or a whole story), and the rules
//  for what a press on Summarize does (design 3.1, 5.1b; decisions 7, A, I, J).
//

import Foundation

/// What a summary covers.
public enum SummaryScope: String, Sendable, Hashable, CaseIterable, Codable {

	/// The article being read.
	case article
	/// The article's story, across its sources.
	case story

	/// A story summary needs at least this many sources.
	public static let minimumStorySourceCount = 2

	/// Whether a story with `sourceCount` sources can have a story summary.
	public static func canSummarizeStory(sourceCount: Int) -> Bool {
		sourceCount >= minimumStorySourceCount
	}

	/// The scope a press on the toolbar's Summarize button opens on.
	///
	/// - A request already running for either scope of this article: that scope.
	/// - The article is shown from the Stories or Coverage Gaps list: Story,
	///   unless its story has dropped to fewer than two sources, when it falls
	///   back to Article (decision J).
	/// - Any other list, including search results: Article.
	///
	/// - Parameters:
	///   - isShownFromStoryList: True when the list selected in the window's
	///     sidebar is Stories or Coverage Gaps (`isStoryFeed`).
	///   - storySourceCount: The number of sources of the article's story
	///     now; 0 or 1 when it has no story or a single source.
	///   - runningScope: The scope of a request running for this article, if any.
	public static func scopeForToolbarPress(isShownFromStoryList: Bool, storySourceCount: Int, runningScope: SummaryScope? = nil) -> SummaryScope {
		if let runningScope {
			return runningScope
		}
		guard isShownFromStoryList, canSummarizeStory(sourceCount: storySourceCount) else {
			return .article
		}
		return .story
	}
}

/// How a summary was asked for.
public enum SummaryTrigger: Sendable, Hashable {

	/// The toolbar's Summarize button. Whether it starts depends on the
	/// setting "Start Summarizing Immediately when the AI Summary button is pressed."
	case toolbarButton
	/// A command or button that names its scope: Summarize Article and
	/// Summarize Story in a menu, a shortcut, the long-press or context
	/// menu, the Coverage section link, or the panel's own button. These
	/// start whatever the setting (decision I).
	case namedCommand
	/// Summarize Again, Update or Try Again: a new summary replaces the stored one.
	case summarizeAgain
}

/// What a press does for the scope it opens on.
public enum SummaryPressAction: Sendable, Hashable {

	/// A summary is stored for the scope: show it. Nothing is generated or sent.
	case showStored
	/// A request for the scope is already running: show its progress.
	case showRunning
	/// Start a summary.
	case start
	/// Open on the scope's idle state and wait for the user to press its
	/// Summarize button (the automatic start is off).
	case showIdle
	/// Show the one-time confirmation (design 5.1b) and wait.
	case askForConfirmation
}

/// The rule that turns a press into an action (design 3.1 and 5.1b).
public enum SummaryPressRule {

	/// - Parameters:
	///   - trigger: How the summary was asked for.
	///   - hasStoredSummary: Whether a summary is stored for the scope.
	///   - isRunning: Whether a request for the scope is running.
	///   - startsImmediately: The setting "Start Summarizing Immediately when
	///     the AI Summary button is pressed."
	///   - needsConfirmation: Whether the one-time confirmation is still owed.
	public static func action(trigger: SummaryTrigger, hasStoredSummary: Bool, isRunning: Bool, startsImmediately: Bool, needsConfirmation: Bool) -> SummaryPressAction {
		if isRunning {
			return .showRunning
		}
		if trigger != .summarizeAgain && hasStoredSummary {
			return .showStored
		}
		if needsConfirmation {
			return .askForConfirmation
		}
		if trigger == .toolbarButton && !startsImmediately {
			return .showIdle
		}
		return .start
	}
}
