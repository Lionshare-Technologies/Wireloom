//
//  CoverageGapStrings.swift
//  Wireloom
//
//  Every word Coverage Gaps shows, for both platforms, so rows, badges,
//  the article's Coverage section, the panel, the locked screen, Your Feeds by Side and the
//  settings say the same thing everywhere. Wording is from
//  Technotes/CoverageGapsDesign.md (sections 4.3–4.5, 5, 6, 7, 8.3, 9 and
//  10–11), with typographic apostrophes as in the rest of the app.
//
//  Not isolated to the main actor, so value types such as CoverageSummary
//  can build their text anywhere.
//

import Foundation
import StoryKit
import StorySummarizer

enum CoverageGapStrings {

	// MARK: - Sides

	/// "Left", "Center" or "Right".
	static func sideName(_ side: CoverageGapSide) -> String {
		side.coverageSide.name
	}

	/// The other two sides together: "Left and Right", "Left and Center", "Center and Right".
	static func otherSidesName(excluding side: CoverageGapSide) -> String {
		let others = CoverageGapSide.allCases.filter { $0 != side }
		let format = NSLocalizedString("%1$@ and %2$@", comment: "Coverage Gaps: two sides together, such as “Left and Right”")
		let first = others.first.map { sideName($0) } ?? ""
		let second = others.last.map { sideName($0) } ?? ""
		return String.localizedStringWithFormat(format, first, second)
	}

	/// "the Left", "the Center" or "the Right", as the subject of a sentence.
	static func sideAsSubject(_ side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("The Left", comment: "Coverage Gaps: the Left side as the subject of a sentence, such as “The Left has since covered this story.”")
		case .center:
			NSLocalizedString("The Center", comment: "Coverage Gaps: the Center side as the subject of a sentence")
		case .right:
			NSLocalizedString("The Right", comment: "Coverage Gaps: the Right side as the subject of a sentence")
		}
	}

	/// "on the Left", "in the Center" or "on the Right".
	static func sidePlace(_ side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("on the Left", comment: "Coverage Gaps: where a side is, as in “one source on the Left”")
		case .center:
			NSLocalizedString("in the Center", comment: "Coverage Gaps: where the Center side is, as in “one source in the Center”")
		case .right:
			NSLocalizedString("on the Right", comment: "Coverage Gaps: where a side is, as in “one source on the Right”")
		}
	}

	/// "3 Center sources", "1 Right source".
	static func sourcesPhrase(_ count: Int, sideText: String) -> String {
		let format = count == 1
			? NSLocalizedString("%1$lld %2$@ source", comment: "Coverage Gaps: one source on a side, such as “1 Right source”")
			: NSLocalizedString("%1$lld %2$@ sources", comment: "Coverage Gaps: a number of sources on a side, such as “3 Center sources” or “11 Left and Right sources”")
		return String.localizedStringWithFormat(format, count, sideText)
	}

	// MARK: - Flags (10)

	/// The long flag: "Coverage Gap on the Left", "Coverage Gap in the Center", "Coverage Gap on the Right".
	static func flagText(for side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("Coverage Gap on the Left", comment: "Flag on a story that one side of the reader’s sources covered much less than the others: the Left")
		case .center:
			NSLocalizedString("Coverage Gap in the Center", comment: "Flag on a story that one side of the reader’s sources covered much less than the others: the Center")
		case .right:
			NSLocalizedString("Coverage Gap on the Right", comment: "Flag on a story that one side of the reader’s sources covered much less than the others: the Right")
		}
	}

	/// The same in sentence case for VoiceOver: "Coverage gap on the Right".
	static func gapPhrase(for side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("Coverage gap on the Left", comment: "VoiceOver: a coverage gap on the Left")
		case .center:
			NSLocalizedString("Coverage gap in the Center", comment: "VoiceOver: a coverage gap in the Center")
		case .right:
			NSLocalizedString("Coverage gap on the Right", comment: "VoiceOver: a coverage gap on the Right")
		}
	}

	/// A row's source count when its badge has no room, so the row shows there is more: "6 sources…".
	static func countWithMoreMarker(_ countText: String) -> String {
		let format = NSLocalizedString("%@…", comment: "Timeline row: the source count when the coverage gap badge has no room, such as “6 sources…”")
		return String.localizedStringWithFormat(format, countText)
	}

	// MARK: - Strength

	/// The capsule: "Strong", "Clear" or "Slight".
	static func strengthTitle(_ strength: CoverageGapStrength) -> String {
		switch strength {
		case .strong:
			NSLocalizedString("Strong", comment: "Coverage gap strength capsule")
		case .clear:
			NSLocalizedString("Clear", comment: "Coverage gap strength capsule")
		case .slight:
			NSLocalizedString("Slight", comment: "Coverage gap strength capsule")
		}
	}

	/// The capsule of a closed gap: "Closed".
	static var closedTitle: String {
		NSLocalizedString("Closed", comment: "Coverage gap capsule: the side has since covered the story")
	}

	/// For VoiceOver: "strong", "clear", "slight", or "closed".
	static func strengthWord(_ strength: CoverageGapStrength, isClosed: Bool) -> String {
		if isClosed {
			return NSLocalizedString("closed", comment: "VoiceOver: a coverage gap that has closed, as in “Coverage gap on the Right, closed”")
		}
		switch strength {
		case .strong:
			return NSLocalizedString("strong", comment: "VoiceOver: coverage gap strength, as in “Coverage gap on the Right, strong”")
		case .clear:
			return NSLocalizedString("clear", comment: "VoiceOver: coverage gap strength")
		case .slight:
			return NSLocalizedString("slight", comment: "VoiceOver: coverage gap strength")
		}
	}

	// MARK: - Rows (6, 10.1)

	/// "0 of 5".
	static func countText(covering: Int, active: Int) -> String {
		let format = NSLocalizedString("%1$lld of %2$lld", comment: "Coverage Gaps row: sources on a side that covered the story, of the reader’s sources on that side, such as “0 of 5”")
		return String.localizedStringWithFormat(format, covering, active)
	}

	/// "later", after the count of a closed gap.
	static var laterText: String {
		NSLocalizedString("later", comment: "Coverage Gaps row: marks a gap that has since closed, as in “Right 2 of 5 · later”")
	}

	/// The row's count: "0 of 5", or "2 of 5 · later" for a closed gap.
	static func rowCountText(covering: Int, active: Int, isClosed: Bool) -> String {
		let count = countText(covering: covering, active: active)
		guard isClosed else {
			return count
		}
		return count + CoverageSummary.separator + laterText
	}

	/// "Right 0 of 5", "Right 2 of 5 · later".
	static func rowText(side: CoverageGapSide, covering: Int, active: Int, isClosed: Bool) -> String {
		sideName(side) + " " + rowCountText(covering: covering, active: active, isClosed: isClosed)
	}

	/// The optional tail: "· Center 0 of 3" (secondary side) or "· Left 4 of 6" (comparison).
	static func rowTailText(side: CoverageGapSide, covering: Int, active: Int) -> String {
		let count = countText(covering: covering, active: active)
		return "· \(sideName(side)) \(count)"
	}

	/// Accessibility sizes, first line: "Center: 0 of your 3 sources".
	static func accessibilitySizeSideText(side: CoverageGapSide, covering: Int, active: Int) -> String {
		let format = active == 1
			? NSLocalizedString("%1$@: %2$lld of your %3$lld source", comment: "Coverage Gaps row at accessibility sizes: the gap side, such as “Center: 0 of your 1 source”")
			: NSLocalizedString("%1$@: %2$lld of your %3$lld sources", comment: "Coverage Gaps row at accessibility sizes: the gap side, such as “Center: 0 of your 3 sources”")
		return String.localizedStringWithFormat(format, sideName(side), covering, active)
	}

	/// Accessibility sizes, second line: "Left and Right: 9 of 11".
	static func accessibilitySizeRestText(excluding side: CoverageGapSide, covering: Int, active: Int) -> String {
		otherSidesName(excluding: side) + ": " + countText(covering: covering, active: active)
	}

	/// A Coverage Gaps row for VoiceOver: "Coverage gap in the Center, strong:
	/// 0 of your 3 Center sources covered this story; 9 of your 11 Left and
	/// Right sources did."
	static func rowAccessibilityLabel(side: CoverageGapSide, strength: CoverageGapStrength, isClosed: Bool, covering: Int, active: Int, restCovering: Int, restActive: Int) -> String {
		let format = NSLocalizedString("%1$@, %2$@: %3$lld of your %4$@ covered this story; %5$lld of your %6$@ did.", comment: "VoiceOver for a Coverage Gaps row: the gap, its strength, the gap side’s count, and the other sides’ count, such as “Coverage gap in the Center, strong: 0 of your 3 Center sources covered this story; 9 of your 11 Left and Right sources did.”")
		let sidePhrase = sourcesPhrase(active, sideText: sideName(side))
		let restPhrase = sourcesPhrase(restActive, sideText: otherSidesName(excluding: side))
		return String.localizedStringWithFormat(format, gapPhrase(for: side), strengthWord(strength, isClosed: isClosed), covering, sidePhrase, restCovering, restPhrase)
	}

	/// The badge for VoiceOver: "Coverage gap on the Right, strong."
	static func badgeAccessibilityLabel(side: CoverageGapSide, strength: CoverageGapStrength) -> String {
		let format = NSLocalizedString("%1$@, %2$@.", comment: "VoiceOver for the coverage gap badge, such as “Coverage gap on the Right, strong.”")
		return String.localizedStringWithFormat(format, gapPhrase(for: side), strengthWord(strength, isClosed: false))
	}

	/// The context menu item, the Mac menu item, the custom action and the
	/// Coverage section's link: "Show Coverage Gap".
	static var showCoverageGapTitle: String {
		NSLocalizedString("Show Coverage Gap", comment: "Menu item, VoiceOver action and link that open the Coverage Gap panel")
	}

	/// The badge's SF Symbol.
	static let badgeSymbolName = "circle.lefthalf.filled"

	// MARK: - Gap card (10.2)

	/// "Show Details".
	static var showDetailsTitle: String {
		NSLocalizedString("Show Details", comment: "Gap card in an article: opens the Coverage Gap panel")
	}

	/// "None of your 3 Center sources has covered this story." or "Only 2 of
	/// your 8 Right sources have covered this story."
	static func sideCoveredSentence(side: CoverageGapSide, covering: Int, active: Int) -> String {
		let phrase = sourcesPhrase(active, sideText: sideName(side))
		if covering == 0 {
			let format = NSLocalizedString("None of your %@ has covered this story.", comment: "Coverage gap: no source on the gap side covered the story, such as “None of your 3 Center sources has covered this story.”")
			return String.localizedStringWithFormat(format, phrase)
		}
		let format = covering == 1
			? NSLocalizedString("Only %1$lld of your %2$@ has covered this story.", comment: "Coverage gap: one source on the gap side covered the story, such as “Only 1 of your 8 Right sources has covered this story.”")
			: NSLocalizedString("Only %1$lld of your %2$@ have covered this story.", comment: "Coverage gap: few sources on the gap side covered the story, such as “Only 2 of your 8 Right sources have covered this story.”")
		return String.localizedStringWithFormat(format, covering, phrase)
	}

	/// "9 of your 11 Left and Right sources have."
	static func restCoveredSentence(excluding side: CoverageGapSide, covering: Int, active: Int) -> String {
		restCoveredSentence(sideText: otherSidesName(excluding: side), covering: covering, active: active)
	}

	/// "5 of your 6 Left sources have."
	static func restCoveredSentence(sideText: String, covering: Int, active: Int) -> String {
		let phrase = sourcesPhrase(active, sideText: sideText)
		let format = covering == 1
			? NSLocalizedString("%1$lld of your %2$@ has.", comment: "Coverage gap: one of the other sides’ sources covered the story, such as “1 of your 9 Left and Center sources has.”")
			: NSLocalizedString("%1$lld of your %2$@ have.", comment: "Coverage gap: how many of the other sides’ sources covered the story, such as “9 of your 11 Left and Right sources have.”")
		return String.localizedStringWithFormat(format, covering, phrase)
	}

	/// The card's sentence for an open gap: "None of your 3 Center sources
	/// has covered this story. 9 of your 11 Left and Right sources have."
	static func cardSentence(side: CoverageGapSide, covering: Int, active: Int, restCovering: Int, restActive: Int) -> String {
		sideCoveredSentence(side: side, covering: covering, active: active) + " " + restCoveredSentence(excluding: side, covering: restCovering, active: restActive)
	}

	/// The card's sentence for a closed gap: "The Right has since covered
	/// this story: 2 of your 5 Right sources, the first 31 hours after the first report."
	static func closedCardSentence(side: CoverageGapSide, covering: Int, active: Int, hoursAfterFirstReport: Int) -> String {
		let format = NSLocalizedString("%1$@ has since covered this story: %2$lld of your %3$@, %4$@ after the first report.", comment: "Gap card for a closed gap, such as “The Right has since covered this story: 2 of your 5 Right sources, the first 31 hours after the first report.”")
		return String.localizedStringWithFormat(format, sideAsSubject(side), covering, sourcesPhrase(active, sideText: sideName(side)), firstHoursPhrase(hoursAfterFirstReport))
	}

	/// "the first 31 hours".
	static func firstHoursPhrase(_ hours: Int) -> String {
		let format = hours == 1
			? NSLocalizedString("the first %lld hour", comment: "Coverage gap: when a side first covered a story, as in “the first 1 hour after the first report”")
			: NSLocalizedString("the first %lld hours", comment: "Coverage gap: when a side first covered a story, as in “the first 31 hours after the first report”")
		return String.localizedStringWithFormat(format, hours)
	}

	/// The card's title with its capsule: "Coverage Gap on the Right · Strong", "Coverage Gap on the Right · Closed".
	static func cardTitle(side: CoverageGapSide, strength: CoverageGapStrength, isClosed: Bool) -> String {
		let capsule = isClosed ? closedTitle : strengthTitle(strength)
		return flagText(for: side) + CoverageSummary.separator + capsule
	}

	// MARK: - Panel (8, 10.3)

	static var panelTitle: String {
		NSLocalizedString("Coverage Gap", comment: "Title of the Coverage Gap panel")
	}

	/// The status capsule: "Strong Gap", or "Strong Gap · 2 sides" with a secondary side.
	static func statusCapsule(strength: CoverageGapStrength, hasSecondarySide: Bool) -> String {
		let title: String
		switch strength {
		case .strong:
			title = NSLocalizedString("Strong Gap", comment: "Coverage Gap panel: status capsule")
		case .clear:
			title = NSLocalizedString("Clear Gap", comment: "Coverage Gap panel: status capsule")
		case .slight:
			title = NSLocalizedString("Slight Gap", comment: "Coverage Gap panel: status capsule")
		}
		guard hasSecondarySide else {
			return title
		}
		return title + CoverageSummary.separator + NSLocalizedString("2 leans", comment: "Coverage Gap panel: status capsule suffix when two leans are thin, as in “Strong Gap · 2 leans”")
	}

	/// Status sentence, gap with none on the side: "9 of your 11 Left and
	/// Right sources have. If coverage matched your mix of sources, about 2
	/// Center sources would have."
	static func noneStatusSentence(side: CoverageGapSide, expected: Int, restCovering: Int, restActive: Int) -> String {
		let rest = restCoveredSentence(excluding: side, covering: restCovering, active: restActive)
		let format = NSLocalizedString("If coverage matched your mix of sources, about %@ would have.", comment: "Coverage Gap panel: how many sources on the gap side would have covered the story if coverage matched the reader’s mix, such as “about 2 Center sources”")
		let expectedText = String.localizedStringWithFormat(format, sourcesPhrase(expected, sideText: sideName(side)))
		return rest + " " + expectedText
	}

	/// Headline for two gap sides: "None of your 5 Right sources and none of
	/// your 3 Center sources has covered this story."
	static func twoSidesHeadline(primary: CoverageGapSide, primaryCovering: Int, primaryActive: Int, secondary: CoverageGapSide, secondaryCovering: Int, secondaryActive: Int) -> String {
		let firstPart = sidePart(side: primary, covering: primaryCovering, active: primaryActive, isFirst: true)
		let secondPart = sidePart(side: secondary, covering: secondaryCovering, active: secondaryActive, isFirst: false)
		let format = primaryCovering == 0 && secondaryCovering == 0
			? NSLocalizedString("%1$@ and %2$@ has covered this story.", comment: "Coverage Gap panel: two thin sides, none covering, such as “None of your 5 Right sources and none of your 3 Center sources has covered this story.”")
			: NSLocalizedString("%1$@ and %2$@ have covered this story.", comment: "Coverage Gap panel: two thin sides, such as “Only 1 of your 5 Right sources and none of your 3 Center sources have covered this story.”")
		return String.localizedStringWithFormat(format, firstPart, secondPart)
	}

	/// "None of your 5 Right sources" / "none of your 3 Center sources" / "Only 1 of your 5 Right sources".
	static func sidePart(side: CoverageGapSide, covering: Int, active: Int, isFirst: Bool) -> String {
		let phrase = sourcesPhrase(active, sideText: sideName(side))
		if covering == 0 {
			let format = isFirst
				? NSLocalizedString("None of your %@", comment: "Coverage Gap panel: start of a two-sided headline, such as “None of your 5 Right sources”")
				: NSLocalizedString("none of your %@", comment: "Coverage Gap panel: second part of a two-sided headline, such as “none of your 3 Center sources”")
			return String.localizedStringWithFormat(format, phrase)
		}
		let format = isFirst
			? NSLocalizedString("Only %1$lld of your %2$@", comment: "Coverage Gap panel: start of a two-sided headline, such as “Only 1 of your 5 Right sources”")
			: NSLocalizedString("only %1$lld of your %2$@", comment: "Coverage Gap panel: second part of a two-sided headline, such as “only 1 of your 3 Center sources”")
		return String.localizedStringWithFormat(format, covering, phrase)
	}

	/// Closed: "The Right has since covered this story."
	static func closedHeadline(side: CoverageGapSide) -> String {
		let format = NSLocalizedString("%@ has since covered this story.", comment: "Coverage Gap panel: a closed gap, such as “The Right has since covered this story.”")
		return String.localizedStringWithFormat(format, sideAsSubject(side))
	}

	/// Closed: "2 of your 5 Right sources covered it, the first 31 hours after the first report."
	static func closedStatusSentence(side: CoverageGapSide, covering: Int, active: Int, hoursAfterFirstReport: Int) -> String {
		let format = NSLocalizedString("%1$lld of your %2$@ covered it, %3$@ after the first report.", comment: "Coverage Gap panel: a closed gap, such as “2 of your 5 Right sources covered it, the first 31 hours after the first report.”")
		return String.localizedStringWithFormat(format, covering, sourcesPhrase(active, sideText: sideName(side)), firstHoursPhrase(hoursAfterFirstReport))
	}

	static var tooFewLabelledHeadline: String {
		NSLocalizedString("Too few labelled sources to tell.", comment: "Coverage Gap panel: a story with fewer than 3 labelled sources")
	}

	/// "A story needs at least 3 sources with a lean label. This one has 2, and 3 without a label."
	static func tooFewLabelledSentence(minimum: Int, labelled: Int, unlabelled: Int) -> String {
		let needsFormat = NSLocalizedString("A story needs at least %lld sources with a lean label.", comment: "Coverage Gap panel: the minimum number of labelled sources")
		let needs = String.localizedStringWithFormat(needsFormat, minimum)
		let has: String
		if unlabelled > 0 {
			let format = NSLocalizedString("This one has %1$lld, and %2$lld without a label.", comment: "Coverage Gap panel: the story’s labelled and unlabelled sources, such as “This one has 2, and 3 without a label.”")
			has = String.localizedStringWithFormat(format, labelled, unlabelled)
		} else {
			let format = NSLocalizedString("This one has %lld.", comment: "Coverage Gap panel: the story’s labelled sources, such as “This one has 2.”")
			has = String.localizedStringWithFormat(format, labelled)
		}
		return needs + " " + has
	}

	/// "You follow only one source on the Right that was publishing at the time."
	static func sideNotTestableHeadline(side: CoverageGapSide, activeCount: Int) -> String {
		if activeCount == 0 {
			let format = NSLocalizedString("You follow no source %@ that was publishing at the time.", comment: "Coverage Gap panel: no active source on a side, such as “You follow no source on the Right that was publishing at the time.”")
			return String.localizedStringWithFormat(format, sidePlace(side))
		}
		let format = NSLocalizedString("You follow only one source %@ that was publishing at the time.", comment: "Coverage Gap panel: one active source on a side, such as “You follow only one source on the Right that was publishing at the time.”")
		return String.localizedStringWithFormat(format, sidePlace(side))
	}

	/// "So Wireloom can’t tell whether the Right covered this story less than your other sources."
	static func sideNotTestableSentence(side: CoverageGapSide) -> String {
		let format = NSLocalizedString("So Wireloom can’t tell whether %@ covered this story less than your other sources.", comment: "Coverage Gap panel: why a side with fewer than 2 sources cannot be judged; %@ is “the Right”, “the Center” or “the Left”")
		return String.localizedStringWithFormat(format, sideAsObject(side))
	}

	/// "the Left", "the Center" or "the Right" inside a sentence.
	static func sideAsObject(_ side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("the Left", comment: "Coverage Gaps: the Left side inside a sentence")
		case .center:
			NSLocalizedString("the Center", comment: "Coverage Gaps: the Center side inside a sentence")
		case .right:
			NSLocalizedString("the Right", comment: "Coverage Gaps: the Right side inside a sentence")
		}
	}

	static var tooEarlyHeadline: String {
		NSLocalizedString("Too early to tell.", comment: "Coverage Gap panel: a story younger than 12 hours")
	}

	/// "Wireloom waits 12 hours after the first report before calling a gap. This story is 5 hours old."
	static func tooEarlySentence(holdHours: Int, ageHours: Int) -> String {
		let waitsFormat = NSLocalizedString("Wireloom waits %lld hours after the first report before calling a gap.", comment: "Coverage Gap panel: the hold before a story is judged")
		let waits = String.localizedStringWithFormat(waitsFormat, holdHours)
		let age: String
		if ageHours < 1 {
			age = NSLocalizedString("This story is less than an hour old.", comment: "Coverage Gap panel: the age of a story younger than an hour")
		} else if ageHours == 1 {
			age = NSLocalizedString("This story is 1 hour old.", comment: "Coverage Gap panel: the age of a story")
		} else {
			let format = NSLocalizedString("This story is %lld hours old.", comment: "Coverage Gap panel: the age of a story, such as “This story is 5 hours old.”")
			age = String.localizedStringWithFormat(format, ageHours)
		}
		return waits + " " + age
	}

	// MARK: Panel sections and buttons (10.3)

	static var yourSourcesTitle: String {
		NSLocalizedString("Your Sources", comment: "Coverage Gap panel: section header of the chart of the reader’s sources by side")
	}

	static var whenEachSideReportedTitle: String {
		NSLocalizedString("When Each Lean Reported", comment: "Coverage Gap panel: section header of the timeline chart")
	}

	static var headlinesBySideTitle: String {
		NSLocalizedString("Headlines by Lean", comment: "Coverage Gap panel: section header")
	}

	static var wordsAndNamesTitle: String {
		NSLocalizedString("Words and Names", comment: "Coverage Gap panel: section header")
	}

	static var whatTheCoverageEmphasisesTitle: String {
		NSLocalizedString("What the Coverage Emphasises", comment: "Coverage Gap panel: section header of the AI comparison")
	}

	static var sourcesThatCoveredItTitle: String {
		NSLocalizedString("Sources That Covered It", comment: "Coverage Gap panel: section header")
	}

	/// "Your Center Sources That Haven’t".
	static func sourcesThatHaventTitle(side: CoverageGapSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("Your Left Sources That Haven’t", comment: "Coverage Gap panel: section header listing the reader’s Left sources that have not covered the story")
		case .center:
			NSLocalizedString("Your Center Sources That Haven’t", comment: "Coverage Gap panel: section header listing the reader’s Center sources that have not covered the story")
		case .right:
			NSLocalizedString("Your Right Sources That Haven’t", comment: "Coverage Gap panel: section header listing the reader’s Right sources that have not covered the story")
		}
	}

	static var yourFeedsBySideLinkTitle: String {
		NSLocalizedString("Your Feeds by Lean…", comment: "Link and sidebar menu item that open Your Feeds by Lean")
	}

	static var yourFeedsBySideMenuTitle: String {
		NSLocalizedString("Your Feeds by Lean", comment: "Coverage Gap panel’s More menu item that opens Your Feeds by Lean")
	}

	static var copyTitle: String {
		NSLocalizedString("Copy", comment: "Coverage Gap panel’s More menu: copies the panel’s text")
	}

	/// "about 2 expected if coverage matched your mix of sources".
	static func expectedCaption(_ expected: Int) -> String {
		let format = NSLocalizedString("about %lld expected if coverage matched your mix of sources", comment: "Coverage Gap panel: caption of the expected tick on the Your Sources chart")
		return String.localizedStringWithFormat(format, expected)
	}

	/// "+ 3 sources with no lean label".
	static func unlabelledNote(_ count: Int) -> String {
		let format = count == 1
			? NSLocalizedString("+ %lld source with no lean label", comment: "Coverage Gap panel: under the Your Sources chart, one covering source has no label")
			: NSLocalizedString("+ %lld sources with no lean label", comment: "Coverage Gap panel: under the Your Sources chart, covering sources with no label, such as “+ 3 sources with no lean label”")
		return String.localizedStringWithFormat(format, count)
	}

	static var searchForThisStoryTitle: String {
		NSLocalizedString("Search for This Story", comment: "Coverage Gap panel: button that searches all articles for the story")
	}

	static var labelFeedsTitle: String {
		NSLocalizedString("Label Feeds…", comment: "Button that opens Feed Lean Labels")
	}

	static var addFeedTitle: String {
		NSLocalizedString("Add Feed…", comment: "Coverage Gaps locked screen: button that opens the Add Feed sheet")
	}

	static var compareCoverageWithAITitle: String {
		NSLocalizedString("Compare Coverage with AI", comment: "Coverage Gap panel: button that starts a story summary with a comparison")
	}

	static var openAISummaryTitle: String {
		NSLocalizedString("Open AI Summary", comment: "Coverage Gap panel: link that opens the AI Summary panel on the story")
	}

	static var tryAgainTitle: String {
		NSLocalizedString("Try Again", comment: "AI Summary error button: asks again")
	}

	static var storiesSettingsTitle: String {
		#if os(macOS)
		return NSLocalizedString("Stories Settings…", comment: "AI Summary panel’s More menu: opens the Stories settings")
		#else
		return NSLocalizedString("Coverage Gaps Settings…", comment: "Coverage Gap panel’s More menu on iOS: opens the Coverage Gaps settings")
		#endif
	}

	static var noComparisonWrittenText: String {
		NSLocalizedString("No AI comparison was written for this story.", comment: "Coverage Gap panel: the summary was written without a GAP line")
	}

	static var writtenWithoutComparisonText: String {
		NSLocalizedString("This story’s summary was written without a comparison.", comment: "Coverage Gap panel: the stored story summary has no comparison")
	}

	static var addAPIKeyText: String {
		#if os(macOS)
		return NSLocalizedString("Add an Anthropic API key in Settings › Stories to use Claude.", comment: "Coverage Gap panel: Claude is chosen but no key is stored")
		#else
		return NSLocalizedString("Add an Anthropic API key in Settings › AI Summaries to use Claude.", comment: "Coverage Gap panel on iOS: Claude is chosen but no key is stored")
		#endif
	}

	/// The line under Compare Coverage with AI: "Uses Claude Opus 5.5 with
	/// your API key." / "On this device." / "On Apple’s Private Cloud Compute."
	static func aiProviderLine(choice: SummaryProviderChoice, modelName: String?) -> String {
		switch choice {
		case .claude:
			let format = NSLocalizedString("Uses %@ with your API key.", comment: "Coverage Gap panel: provider line under Compare Coverage with AI; %@ is the model, such as Claude Opus 5.5")
			return String.localizedStringWithFormat(format, modelName ?? "Claude")
		case .local:
			return NSLocalizedString("On this device.", comment: "Coverage Gap panel: provider line under Compare Coverage with AI for Local")
		case .privateCloudCompute:
			return NSLocalizedString("On Apple’s Private Cloud Compute.", comment: "Coverage Gap panel: provider line under Compare Coverage with AI for Private Cloud Compute")
		case .disabled:
			return ""
		}
	}

	/// The status while the comparison is written: "Writing comparison…".
	static var writingComparisonStatus: String {
		NSLocalizedString("Writing comparison…", comment: "Coverage Gap panel: status while the story summary with its comparison is written")
	}

	/// VoiceOver announcements (12).
	static var readingSourcesAnnouncement: String {
		NSLocalizedString("Reading sources", comment: "VoiceOver announcement when the coverage comparison starts reading sources")
	}

	static var writingComparisonAnnouncement: String {
		NSLocalizedString("Writing comparison", comment: "VoiceOver announcement when the coverage comparison starts being written")
	}

	static var comparisonReadyAnnouncement: String {
		NSLocalizedString("Comparison ready", comment: "VoiceOver announcement when the coverage comparison is finished")
	}

	static var footnote: String {
		NSLocalizedString("Compared with the sources you follow that were publishing at the time. It says nothing about outlets you don’t follow. A source may also have covered this in an article Wireloom grouped as another story.", comment: "Coverage Gap panel: footnote")
	}

	// MARK: Charts (5)

	/// Chart A for VoiceOver: "Your sources. Left: 5 of 6 covered it. Center:
	/// 0 of 3; about 2 would be expected if coverage matched your mix of
	/// sources. Right: 4 of 5."
	static func sourcesChartAccessibility(rows: [(side: CoverageGapSide, covering: Int, active: Int)], gapSide: CoverageGapSide?, expected: Int) -> String {
		var parts = [NSLocalizedString("Your sources.", comment: "VoiceOver: start of the Your Sources chart’s description")]
		var isFirst = true
		for row in rows {
			let count = countText(covering: row.covering, active: row.active)
			if row.side == gapSide {
				let format = NSLocalizedString("%1$@: %2$@; about %3$lld would be expected if coverage matched your mix of sources.", comment: "VoiceOver: the gap side in the Your Sources chart, such as “Center: 0 of 3; about 2 would be expected if coverage matched your mix of sources.”")
				parts.append(String.localizedStringWithFormat(format, sideName(row.side), count, expected))
			} else if isFirst {
				let format = NSLocalizedString("%1$@: %2$@ covered it.", comment: "VoiceOver: the first side in the Your Sources chart, such as “Left: 5 of 6 covered it.”")
				parts.append(String.localizedStringWithFormat(format, sideName(row.side), count))
			} else {
				let format = NSLocalizedString("%1$@: %2$@.", comment: "VoiceOver: a side in the Your Sources chart, such as “Right: 4 of 5.”")
				parts.append(String.localizedStringWithFormat(format, sideName(row.side), count))
			}
			if row.side != gapSide {
				isFirst = false
			}
		}
		return parts.joined(separator: " ")
	}

	/// Chart B for VoiceOver, and in its place at accessibility text sizes
	/// (design 12): "When each side reported. Left: 4 reports, from 0 to 20
	/// hours after the first report. Center: no reports. Right: 1 report, 31
	/// hours after the first report."
	static func timelineAccessibility(rows: [(side: CoverageGapSide, firstHours: Int?, lastHours: Int?, count: Int)]) -> String {
		var parts = [NSLocalizedString("When each lean reported.", comment: "VoiceOver: start of the When Each Lean Reported chart’s description")]
		for row in rows {
			let name = sideName(row.side)
			guard row.count > 0, let firstHours = row.firstHours else {
				let format = NSLocalizedString("%@: no reports.", comment: "VoiceOver: a side with no report in the When Each Side Reported chart, such as “Center: no reports.”")
				parts.append(String.localizedStringWithFormat(format, name))
				continue
			}
			let lastHours = row.lastHours ?? firstHours
			if row.count == 1 || lastHours == firstHours {
				let format = row.count == 1
					? NSLocalizedString("%1$@: 1 report, %2$lld hours after the first report.", comment: "VoiceOver: a side with one report in the When Each Side Reported chart, such as “Right: 1 report, 31 hours after the first report.”")
					: NSLocalizedString("%1$@: %3$lld reports, %2$lld hours after the first report.", comment: "VoiceOver: a side whose reports came at the same hour, such as “Left: 2 reports, 3 hours after the first report.”")
				parts.append(String.localizedStringWithFormat(format, name, firstHours, row.count))
			} else {
				let format = NSLocalizedString("%1$@: %2$lld reports, from %3$lld to %4$lld hours after the first report.", comment: "VoiceOver: a side in the When Each Side Reported chart, such as “Left: 4 reports, from 0 to 20 hours after the first report.”")
				parts.append(String.localizedStringWithFormat(format, name, row.count, firstHours, lastHours))
			}
		}
		return parts.joined(separator: " ")
	}

	/// Chart B's early band: "Too early to tell".
	static var tooEarlyBandLabel: String {
		NSLocalizedString("Too early to tell", comment: "When Each Side Reported chart: the first 12 hours")
	}

	/// Chart B's dashed line: "Now".
	static var nowLabel: String {
		NSLocalizedString("Now", comment: "When Each Side Reported chart: the current time")
	}

	/// Chart B's annotation of a closed gap's first thin-side report: "31 h".
	static func hoursAnnotation(_ hours: Int) -> String {
		let format = NSLocalizedString("%lld h", comment: "When Each Side Reported chart: hours after the first report, such as “31 h”")
		return String.localizedStringWithFormat(format, hours)
	}

	// MARK: - Locked screen and Your Feeds by Side (4.3–4.5, 10.5)

	static var lockedTitle: String {
		NSLocalizedString("Coverage Gaps Needs Two Leans to Compare", comment: "Coverage Gaps locked screen: title")
	}

	static var lockedBodyFirstParagraph: String {
		NSLocalizedString("Coverage Gaps shows where your news feed is thin: the leans you follow few sources from, and stories your sources from one lean covered while those from another didn’t.", comment: "Coverage Gaps locked screen: first paragraph")
	}

	static var lockedBodySecondParagraph: String {
		NSLocalizedString("To compare, it needs 2 labelled feeds in each of at least 2 leans: Left, Center or Right. You don’t need all three, and this isn’t asking you to follow anything. With every feed in one lean, there is nothing to compare.", comment: "Coverage Gaps locked screen: second paragraph")
	}

	static var yourFeedsChartTitle: String {
		NSLocalizedString("Your Feeds", comment: "Coverage Gaps locked screen: title of the chart of the reader’s feeds by side")
	}

	static var dashedCirclesCaption: String {
		NSLocalizedString("Dashed circles: the 2 labelled feeds a lean needs before it can be compared.", comment: "Your Feeds chart: caption")
	}

	static var noLabelRowTitle: String {
		NSLocalizedString("No label", comment: "Your Feeds chart: the row of feeds with no lean label")
	}

	/// The count of a Your Feeds row with no feed: "none".
	static var noneCountText: String {
		NSLocalizedString("none", comment: "Your Feeds chart: the count of a side or of the No label row with no feed")
	}

	/// "+9" after twelve rings.
	static func moreCountText(_ count: Int) -> String {
		let format = NSLocalizedString("+%lld", comment: "Your Feeds chart: feeds beyond the twelve drawn, such as “+9”")
		return String.localizedStringWithFormat(format, count)
	}

	/// The locked screen's status: one or two sentences built from counts.
	static func lockedStatus(for mix: CoverageGapFeedMix) -> String {
		guard mix.labelledCount > 0 else {
			let format = NSLocalizedString("None of your %lld feeds has a lean label yet.", comment: "Coverage Gaps locked screen: no feed has a label, such as “None of your 14 feeds has a lean label yet.”")
			return String.localizedStringWithFormat(format, mix.totalCount)
		}
		var sentence = followSentence(for: mix)
		if mix.unlabelledCount > 0 {
			sentence += " " + unlabelledSentence(mix.unlabelledCount)
		}
		return sentence
	}

	/// "You follow 5 Left sources and no Center or Right sources." / "You
	/// follow 6 Left sources and 1 Right source."
	static func followSentence(for mix: CoverageGapFeedMix) -> String {
		let withFeeds = mix.sidesWithFeeds.compactMap { CoverageGapSide(leanSide: $0) }
		var parts = withFeeds.map { side in
			sourcesPhrase(mix.count(for: side.leanSide), sideText: sideName(side))
		}
		// With every labelled feed on one side, the other sides are named too.
		let without = CoverageGapSide.allCases.filter { !withFeeds.contains($0) }
		if withFeeds.count == 1 && !without.isEmpty {
			let names = without.map { sideName($0) }
			let joinedNames: String
			if names.count == 2 {
				let pairFormat = NSLocalizedString("%1$@ or %2$@", comment: "Coverage Gaps locked screen: two sides, as in “no Center or Right sources”")
				joinedNames = String.localizedStringWithFormat(pairFormat, names[0], names[1])
			} else {
				joinedNames = names.joined()
			}
			let noneFormat = NSLocalizedString("no %@ sources", comment: "Coverage Gaps locked screen: sides with no labelled feed, such as “no Center or Right sources”")
			parts.append(String.localizedStringWithFormat(noneFormat, joinedNames))
		}
		let format = NSLocalizedString("You follow %@.", comment: "Coverage Gaps locked screen: the reader’s labelled feeds, such as “You follow 6 Left sources and 1 Right source.”")
		return String.localizedStringWithFormat(format, listJoined(parts))
	}

	/// "9 of your feeds have no label yet. Labelling them may be all that’s needed."
	static func unlabelledSentence(_ count: Int) -> String {
		let format = count == 1
			? NSLocalizedString("%lld of your feeds has no label yet. Labelling it may be all that’s needed.", comment: "Coverage Gaps locked screen: one feed has no label")
			: NSLocalizedString("%lld of your feeds have no label yet. Labelling them may be all that’s needed.", comment: "Coverage Gaps locked screen: feeds with no label, such as “9 of your feeds have no label yet. Labelling them may be all that’s needed.”")
		return String.localizedStringWithFormat(format, count)
	}

	static var yourFeedsBySideTitle: String {
		NSLocalizedString("Your Feeds by Lean", comment: "Title of the Your Feeds by Lean view")
	}

	/// "You follow 6 Left, 2 Center and 5 Right sources with labels, and 3 without."
	static func feedsBySideSentence(for mix: CoverageGapFeedMix) -> String {
		var counts = [String]()
		for side in CoverageGapSide.allCases {
			let format = NSLocalizedString("%1$lld %2$@", comment: "Your Feeds by Side: a number of feeds and their side, such as “6 Left”")
			counts.append(String.localizedStringWithFormat(format, mix.count(for: side.leanSide), sideName(side)))
		}
		let format = mix.labelledCount == 1
			? NSLocalizedString("You follow %@ source with labels", comment: "Your Feeds by Side: start of the sentence with one labelled feed")
			: NSLocalizedString("You follow %@ sources with labels", comment: "Your Feeds by Side: start of the sentence, such as “You follow 6 Left, 2 Center and 5 Right sources with labels”")
		let start = String.localizedStringWithFormat(format, listJoined(counts))
		guard mix.unlabelledCount > 0 else {
			return start + "."
		}
		let endFormat = NSLocalizedString("%1$@, and %2$lld without.", comment: "Your Feeds by Side: the sentence with the number of feeds without labels, such as “…sources with labels, and 3 without.”")
		return String.localizedStringWithFormat(endFormat, start, mix.unlabelledCount)
	}

	static var feedsBySideNote: String {
		NSLocalizedString("Counts every labelled feed you follow. A story’s Your Sources counts only those publishing at the time.", comment: "Your Feeds by Side: note under the chart")
	}

	/// The chart for VoiceOver: "Your feeds. Left: 5. Center: none; 2 needed to compare. Right: none; 2 needed. No label: 0."
	static func feedsChartAccessibility(for mix: CoverageGapFeedMix) -> String {
		var parts = [NSLocalizedString("Your feeds.", comment: "VoiceOver: start of the Your Feeds chart’s description")]
		var hasNamedNeed = false
		for side in CoverageGapSide.allCases {
			let count = mix.count(for: side.leanSide)
			let countWord = count == 0
				? NSLocalizedString("none", comment: "VoiceOver: a side with no labelled feed in the Your Feeds chart")
				: String(count)
			if count < CoverageGapUnlockRule.minimumFeedsPerSide {
				let format = hasNamedNeed
					? NSLocalizedString("%1$@: %2$@; %3$lld needed.", comment: "VoiceOver: a side with too few feeds, after the first, such as “Right: none; 2 needed.”")
					: NSLocalizedString("%1$@: %2$@; %3$lld needed to compare.", comment: "VoiceOver: the first side with too few feeds, such as “Center: none; 2 needed to compare.”")
				parts.append(String.localizedStringWithFormat(format, sideName(side), countWord, CoverageGapUnlockRule.minimumFeedsPerSide))
				hasNamedNeed = true
			} else {
				let format = NSLocalizedString("%1$@: %2$@.", comment: "VoiceOver: a side in the Your Feeds chart, such as “Left: 5.”")
				parts.append(String.localizedStringWithFormat(format, sideName(side), countWord))
			}
		}
		let format = NSLocalizedString("No label: %lld.", comment: "VoiceOver: feeds with no label in the Your Feeds chart")
		parts.append(String.localizedStringWithFormat(format, mix.unlabelledCount))
		return parts.joined(separator: " ")
	}

	/// "6 Left, 2 Center and 5 Right"; "6 Left and 1 Right source".
	static func listJoined(_ items: [String]) -> String {
		guard items.count > 1, let last = items.last else {
			return items.joined()
		}
		let head = items.dropLast().joined(separator: ", ")
		let format = NSLocalizedString("%1$@ and %2$@", comment: "A list’s last two items, such as “6 Left, 2 Center and 5 Right”")
		return String.localizedStringWithFormat(format, head, last)
	}

	// MARK: - List (10.6)

	static var tipTitle: String {
		NSLocalizedString("Compared with Your Sources", comment: "Coverage Gaps list tip: title")
	}

	static var tipMessage: String {
		NSLocalizedString("Each row shows how many of your sources from one lean covered the story. Center 0 of 3 means none of the 3 Center sources you follow did, while your other sources did.", comment: "Coverage Gaps list tip: message")
	}

	/// The tip's close button, for VoiceOver.
	static var dismissTipTitle: String {
		NSLocalizedString("Dismiss", comment: "Coverage Gaps list tip: the close button’s VoiceOver label")
	}

	static var emptyTitle: String {
		NSLocalizedString("No Coverage Gaps", comment: "Coverage Gaps list: empty state title")
	}

	static var emptyMessage: String {
		NSLocalizedString("No recent story was covered much less by your sources from one lean than by the rest.", comment: "Coverage Gaps list: empty state message")
	}

	// MARK: - Coverage section (10.4)

	/// "Summarize Story · Show Coverage Gap", "Show Story Summary · Show
	/// Coverage Gap", or "Show Coverage Gap" when summaries are Disabled.
	static func coverageSectionFirstLine(summaryLinkTitle: String?) -> String {
		guard let summaryLinkTitle else {
			return showCoverageGapTitle
		}
		return summaryLinkTitle + CoverageSummary.separator + showCoverageGapTitle
	}

	/// An empty column: "None of your 3 Center sources has covered this story."
	static func emptyColumnText(side: CoverageGapSide, active: Int) -> String {
		sideCoveredSentence(side: side, covering: 0, active: active)
	}

	// MARK: - Language (9.2)

	/// A side with no headline: "None of your 3 Center sources".
	static func noHeadlinesText(side: CoverageGapSide, active: Int) -> String {
		sidePart(side: side, covering: 0, active: active, isFirst: true)
	}

	/// "workers · 5 of 6 Left, 0 of 2 Right".
	static func distinctiveItemText(_ item: DistinctiveItem) -> String {
		guard let side = CoverageGapSide(leanSide: item.side), let otherSide = CoverageGapSide(leanSide: item.otherSide) else {
			return item.text
		}
		let format = NSLocalizedString("%1$@ · %2$@ %3$@, %4$@ %5$@", comment: "Words and Names: an item with its counts, such as “workers · 5 of 6 Left, 0 of 2 Right”")
		let sideCount = countText(covering: item.sourceCount, active: item.sideSourceCount)
		let otherCount = countText(covering: item.otherSourceCount, active: item.otherSideSourceCount)
		return String.localizedStringWithFormat(format, item.text, sideCount, sideName(side), otherCount, sideName(otherSide))
	}

	/// The counts of a Words and Names item, beside the item: "5 of 6 Left, 0 of 2 Right".
	static func distinctiveItemCountsText(_ item: DistinctiveItem) -> String {
		guard let side = CoverageGapSide(leanSide: item.side), let otherSide = CoverageGapSide(leanSide: item.otherSide) else {
			return countText(covering: item.sourceCount, active: item.sideSourceCount)
		}
		let format = NSLocalizedString("%1$@ %2$@, %3$@ %4$@", comment: "Words and Names: an item’s counts, such as “5 of 6 Left, 0 of 2 Right”")
		let sideCount = countText(covering: item.sourceCount, active: item.sideSourceCount)
		let otherCount = countText(covering: item.otherSourceCount, active: item.otherSideSourceCount)
		return String.localizedStringWithFormat(format, sideCount, sideName(side), otherCount, sideName(otherSide))
	}

	/// The label over one side's words and names: "Used more on the Left
	/// than the Right", "Used more in the Center than the Right".
	static func usedMoreText(side: CoverageGapSide, than otherSide: CoverageGapSide) -> String {
		let format = NSLocalizedString("Used more %1$@ than %2$@", comment: "Words and Names: the label over one side’s items, such as “Used more on the Left than the Right”; %1$@ is “on the Left”, “in the Center” or “on the Right”, %2$@ is “the Left”, “the Center” or “the Right”")
		return String.localizedStringWithFormat(format, sidePlace(side), sideAsObject(otherSide))
	}

	static var tooFewArticlesText: String {
		NSLocalizedString("Too few articles from each lean to compare wording. Compare the headlines above.", comment: "Words and Names: not enough articles to compare")
	}

	// MARK: - Settings (11)

	static func sensitivityExplanation(for sensitivity: CoverageGapSensitivity) -> String {
		switch sensitivity {
		case .low:
			NSLocalizedString("Lists strong gaps only: stories your sources from one lean covered far less than your other sources did.", comment: "Explains the Low coverage gap sensitivity")
		case .standard:
			NSLocalizedString("Lists clear and strong gaps.", comment: "Explains the Standard coverage gap sensitivity")
		case .high:
			NSLocalizedString("Also lists slight gaps, some of which can be chance.", comment: "Explains the High coverage gap sensitivity")
		}
	}

	static var includeClosedGapsTitle: String {
		NSLocalizedString("Include Closed Gaps", comment: "Stories settings: switch that keeps gaps that have closed in Coverage Gaps for a day")
	}

	/// Under the switch: "Closed gaps stay for a day after sources from the missing lean cover the story, marked as later."
	static var includeClosedGapsExplanation: String {
		NSLocalizedString("Closed gaps stay for a day after sources from the missing lean cover the story, marked as later.", comment: "Stories settings: explains Include Closed Gaps")
	}
}
