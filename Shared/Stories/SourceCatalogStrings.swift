//
//  SourceCatalogStrings.swift
//  Wireloom
//
//  Every word the source picker shows, for onboarding's Choose Your Sources
//  step and Add Feed's Browse Sources, on both platforms.
//

import Foundation
import StoryKit

enum SourceCatalogStrings {

	// MARK: - Titles and buttons

	static let chooseYourSourcesTitle = NSLocalizedString("Choose Your Sources", comment: "Source picker: title of the onboarding step that lists well-known news sources")
	static let browseSourcesTitle = NSLocalizedString("Browse Sources", comment: "Source picker: the segment of Add Feed’s switch that shows the list of well-known news sources, and the title of that list")
	static let enterAddressTitle = NSLocalizedString("Enter Address", comment: "Add Feed: the segment of the switch that shows the fields for a feed’s address")
	static let searchPrompt = NSLocalizedString("Search sources", comment: "Source picker: placeholder in the search field")
	static let skipForNowTitle = NSLocalizedString("Skip for Now", comment: "Source picker: button that leaves the onboarding step without subscribing")
	static let subscribedBadge = NSLocalizedString("Subscribed", comment: "Source picker: shown on a source the user already follows")

	static let allCategoriesTitle = NSLocalizedString("All", comment: "Source picker: the category chip that shows every category")
	static let subscribeTitle = NSLocalizedString("Subscribe", comment: "Source picker: subscribe button when nothing is selected")
	static let cancelTitle = NSLocalizedString("Cancel", comment: "Cancel button")
	static let doneTitle = NSLocalizedString("Done", comment: "Done")
	static let unlabelledTitle = NSLocalizedString("Unlabelled", comment: "Source picker: shown in place of a lean label on a source that has none")

	/// The onboarding step's introduction.
	static let introduction = NSLocalizedString("Pick a few sources to start. Choosing sources from across the scale lets Wireloom show you how the same story is covered differently.", comment: "Source picker: introduction sentence on the onboarding step")

	/// "Subscribe to 1 Source", "Subscribe to 5 Sources".
	static func subscribeButtonTitle(count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Subscribe to 1 Source", comment: "Source picker: subscribe button when one feed is selected")
		}
		let format = NSLocalizedString("Subscribe to %d Sources", comment: "Source picker: subscribe button; %d is the number of selected feeds")
		return String.localizedStringWithFormat(format, count)
	}

	/// "Add 1 Source", "Add 4 Sources": the introduction's button on iPhone and iPad.
	static func addSourcesButtonTitle(count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Add 1 Source", comment: "Introduction, Choose Your Sources: the button when one source is selected")
		}
		let format = NSLocalizedString("Add %d Sources", comment: "Introduction, Choose Your Sources: the button; %d is the number of selected sources")
		return String.localizedStringWithFormat(format, count)
	}

	/// The introduction's button on iPhone and iPad while nothing is selected.
	static let continueWithoutSourcesTitle = NSLocalizedString("Continue Without Sources", comment: "Introduction, Choose Your Sources: the button when no source is selected")

	/// "Subscribing… 3 of 10".
	static func progressText(completed: Int, total: Int) -> String {
		let format = NSLocalizedString("Subscribing… %1$d of %2$d", comment: "Source picker: progress while subscribing; the numbers are feeds done and feeds selected")
		return String.localizedStringWithFormat(format, completed, total)
	}

	/// "1 source could not be added", "3 sources could not be added".
	static func failureSummary(count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 source could not be added", comment: "Source picker: summary after subscribing when one feed failed")
		}
		let format = NSLocalizedString("%d sources could not be added", comment: "Source picker: summary after subscribing when several feeds failed; %d is the number")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - Balance strip

	static let enoughForStoriesAndCoverageGaps = NSLocalizedString("Enough for Stories and Coverage Gaps.", comment: "Source picker: shown under the balance strip, and read for its status symbol, once the selection plus the feeds already followed would show Stories and unlock Coverage Gaps")

	/// The one line under the balance strip for `readiness`, also the status
	/// symbol's accessibility label. `sourceCount` is the distinct sources
	/// selected or followed; `mix` is the coverage of the same feeds.
	static func statusText(readiness: SourceSelectionReadiness, sourceCount: Int, mix: CoverageGapFeedMix) -> String {
		switch readiness {
		case .notEnoughForStories:
			readinessText(sourceCount: sourceCount)
		case .storiesOnly:
			coverageGapsHint(leftNeeded: mix.feedsNeeded(on: .left), centerNeeded: mix.feedsNeeded(on: .center), rightNeeded: mix.feedsNeeded(on: .right))
		case .storiesAndCoverageGaps:
			enoughForStoriesAndCoverageGaps
		}
	}

	/// "Add 2 sources to start seeing Stories." or, with one source, "Add 1 more source to start seeing Stories."
	static func readinessText(sourceCount: Int) -> String {
		let needed = max(0, SourceSelectionReadiness.minimumSourcesForStories - sourceCount)
		if needed == 1 && sourceCount > 0 {
			return NSLocalizedString("Add 1 more source to start seeing Stories.", comment: "Source picker: under the balance strip when one more source is needed before stories can form")
		}
		let format = NSLocalizedString("Add %d sources to start seeing Stories.", comment: "Source picker: under the balance strip when no source is selected or followed; %d is how many sources stories need")
		return String.localizedStringWithFormat(format, needed)
	}

	/// "3 Left · 1 Center · 0 Right".
	static func sideCountsLine(left: Int, center: Int, right: Int) -> String {
		let format = NSLocalizedString("%1$d Left · %2$d Center · %3$d Right", comment: "Source picker: under the balance strip, the number of selected and followed sources on each side")
		return String.localizedStringWithFormat(format, left, center, right)
	}

	/// What is still missing before Coverage Gaps unlocks (2 of the 3 sides
	/// with 2 labelled sources each). Each parameter is how many more sources
	/// that side needs. Left and Right are named before Center, because a
	/// coverage gap is most often between those two.
	static func coverageGapsHint(leftNeeded: Int, centerNeeded: Int, rightNeeded: Int) -> String {
		if leftNeeded == 0 && rightNeeded > 0 {
			return addMoreOnTheRight(rightNeeded)
		}
		if rightNeeded == 0 && leftNeeded > 0 {
			return addMoreOnTheLeft(leftNeeded)
		}
		if centerNeeded == 0 && leftNeeded > 0 && rightNeeded > 0 {
			return rightNeeded < leftNeeded ? addMoreOnTheRight(rightNeeded) : addMoreOnTheLeft(leftNeeded)
		}
		return NSLocalizedString("Add 2 sources from each of two leans to unlock Coverage Gaps.", comment: "Source picker: under the balance strip while no lean has enough sources")
	}

	private static func addMoreOnTheLeft(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Add 1 more source on the Left to unlock Coverage Gaps.", comment: "Source picker: under the balance strip when the left side needs one more source")
		}
		let format = NSLocalizedString("Add %d more sources on the Left to unlock Coverage Gaps.", comment: "Source picker: under the balance strip; %d is how many more sources the left side needs")
		return String.localizedStringWithFormat(format, count)
	}

	private static func addMoreOnTheRight(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Add 1 more source on the Right to unlock Coverage Gaps.", comment: "Source picker: under the balance strip when the right side needs one more source")
		}
		let format = NSLocalizedString("Add %d more sources on the Right to unlock Coverage Gaps.", comment: "Source picker: under the balance strip; %d is how many more sources the right side needs")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - Rows

	/// "Lean Left · Full text".
	static func rowDetail(lean: String, textLevel: String) -> String {
		let format = NSLocalizedString("%1$@ · %2$@", comment: "Source picker: under a source’s name, its lean label and how much text its feed carries, such as “Lean Left · Full text”")
		return String.localizedStringWithFormat(format, lean, textLevel)
	}

	/// "The Example Times. Lean Left. Full text."
	static func rowAccessibilityLabel(name: String, lean: String, textLevel: String) -> String {
		let format = NSLocalizedString("%1$@. %2$@. %3$@.", comment: "Source picker, accessibility: a source’s name, lean label and text level, such as “The Example Times. Lean Left. Full text.”")
		return String.localizedStringWithFormat(format, name, lean, textLevel)
	}

	static func showMoreFeedsAccessibilityLabel(sourceName: String) -> String {
		let format = NSLocalizedString("Show more feeds from %@", comment: "Source picker, accessibility: the button that shows a source’s other feeds; %@ is the source’s name")
		return String.localizedStringWithFormat(format, sourceName)
	}

	static func hideMoreFeedsAccessibilityLabel(sourceName: String) -> String {
		let format = NSLocalizedString("Hide more feeds from %@", comment: "Source picker, accessibility: the button that hides a source’s other feeds; %@ is the source’s name")
		return String.localizedStringWithFormat(format, sourceName)
	}

	static let aboutLeanLabelsAccessibilityLabel = NSLocalizedString("About Lean Labels", comment: "Source picker, accessibility: the question mark button that explains lean labels")
	static let clearSearchAccessibilityLabel = NSLocalizedString("Clear Search", comment: "Source picker, accessibility: the button that empties the search field")

	// MARK: - Categories and text levels

	static func categoryName(_ category: SourceCatalogCategory) -> String {
		switch category {
		case .national:
			NSLocalizedString("National", comment: "Source picker category: general news from national outlets")
		case .world:
			NSLocalizedString("World", comment: "Source picker category: international news and wire services")
		case .politics:
			NSLocalizedString("Politics", comment: "Source picker category")
		case .business:
			NSLocalizedString("Business", comment: "Source picker category")
		case .technology:
			NSLocalizedString("Technology", comment: "Source picker category")
		case .scienceAndHealth:
			NSLocalizedString("Science & Health", comment: "Source picker category")
		case .localAndRegional:
			NSLocalizedString("Local & Regional", comment: "Source picker category: large metro newspapers")
		case .opinionAndAnalysis:
			NSLocalizedString("Opinion & Analysis", comment: "Source picker category: magazines and commentary")
		}
	}

	static func textLevelName(_ level: SourceTextLevel) -> String {
		switch level {
		case .full:
			NSLocalizedString("Full text", comment: "Source picker: the feed carries whole articles")
		case .partial:
			NSLocalizedString("Partial text", comment: "Source picker: the feed carries part of each article")
		case .excerpt:
			NSLocalizedString("Short excerpts", comment: "Source picker: the feed carries only a short excerpt of each article")
		}
	}

	// MARK: - Filters

	static let sideFilterTitle = NSLocalizedString("Lean", comment: "Source picker: the menu button that filters sources by lean (Left, Center or Right)")
	static let textLevelFilterTitle = NSLocalizedString("Feed Text", comment: "Source picker: the menu button that filters sources by how much text their feed carries")
	static let noSourcesMatch = NSLocalizedString("No sources match.", comment: "Source picker: shown when the filters and search leave no sources")
	static let clearFiltersTitle = NSLocalizedString("Clear Filters", comment: "Source picker: button that resets the category, side, feed text and search filters")

	/// "All Sides", "Left", "Center", "Right" or "Unlabelled".
	static func sideFilterName(_ filter: SourceSideFilter) -> String {
		switch filter {
		case .all:
			NSLocalizedString("All Leans", comment: "Source picker: the Lean filter’s choice that shows sources from every lean, and those with no label")
		case .left:
			CoverageSide.left.name
		case .center:
			CoverageSide.center.name
		case .right:
			CoverageSide.right.name
		case .unlabelled:
			unlabelledTitle
		}
	}

	/// "Any Length", "Full text", "Partial text" or "Short excerpts".
	static func textLevelFilterName(_ filter: SourceTextLevelFilter) -> String {
		guard let textLevel = filter.textLevel else {
			return NSLocalizedString("Any Length", comment: "Source picker: the Feed Text filter’s choice that shows sources whatever their feed carries")
		}
		return textLevelName(textLevel)
	}

	/// The Side menu button's title: "Side: Left", "Side: All Sides".
	static func sideFilterButtonTitle(_ filter: SourceSideFilter) -> String {
		let format = NSLocalizedString("Lean: %@", comment: "Source picker: the Lean menu button; %@ is the current choice, such as “Left” or “All Leans”")
		return String.localizedStringWithFormat(format, sideFilterName(filter))
	}

	/// The Feed Text menu button's title: "Feed Text: Full text", "Feed Text: Any Length".
	static func textLevelFilterButtonTitle(_ filter: SourceTextLevelFilter) -> String {
		let format = NSLocalizedString("Feed Text: %@", comment: "Source picker: the Feed Text menu button; %@ is the current choice, such as “Full text” or “Any Length”")
		return String.localizedStringWithFormat(format, textLevelFilterName(filter))
	}

	// MARK: - Feed names and failures

	/// The name a non-default feed is given when subscribed: "The New York Times: World".
	static func feedName(sourceName: String, feedTitle: String) -> String {
		let format = NSLocalizedString("%1$@: %2$@", comment: "Source picker: name given to a section feed; the source’s name, then the feed’s title, such as “The New York Times: World”")
		return String.localizedStringWithFormat(format, sourceName, feedTitle)
	}

	static let failureNoFeedFound = NSLocalizedString("No feed was found at this address.", comment: "Source picker: why a feed could not be added")
	static let failureNoAccount = NSLocalizedString("There is no account to add feeds to.", comment: "Source picker: why a feed could not be added")
	static let failureCancelled = NSLocalizedString("Cancelled before it was added.", comment: "Source picker: why a feed was not added")
}
