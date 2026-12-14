//
//  SourceCatalogStrings.swift
//  Wireloom
//
//  Every word the source picker shows, for onboarding's Choose Your Sources
//  step and Add Feed's Browse Sources, on both platforms.
//

import Foundation

enum SourceCatalogStrings {

	// MARK: - Titles and buttons

	static let chooseYourSourcesTitle = NSLocalizedString("Choose Your Sources", comment: "Source picker: title of the onboarding step that lists well-known news sources")
	static let browseSourcesTitle = NSLocalizedString("Browse Sources", comment: "Source picker: button beside the address field in Add Feed, and the title of the picker it opens")
	static let balancedStartTitle = NSLocalizedString("Balanced Start", comment: "Source picker: button that selects about ten general news sources from across the lean scale")
	static let searchPrompt = NSLocalizedString("Search sources", comment: "Source picker: placeholder in the search field")
	static let skipForNowTitle = NSLocalizedString("Skip for Now", comment: "Source picker: button that leaves the onboarding step without subscribing")
	static let subscribedBadge = NSLocalizedString("Subscribed", comment: "Source picker: shown on a source the user already follows")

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
			NSLocalizedString("Full articles", comment: "Source picker: the feed carries whole articles")
		case .partial:
			NSLocalizedString("Partial text", comment: "Source picker: the feed carries part of each article")
		case .excerpt:
			NSLocalizedString("Short excerpts", comment: "Source picker: the feed carries only a short excerpt of each article")
		}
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
