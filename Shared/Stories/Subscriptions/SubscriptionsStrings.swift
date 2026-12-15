//
//  SubscriptionsStrings.swift
//  Wireloom
//
//  Every word the Subscriptions screen shows, for both platforms, so the
//  Mac table, the iOS list, the help popover and VoiceOver say the same
//  thing. The rules behind the words are in Technotes/SubscriptionsHealth.md.
//
//  Not isolated to the main actor, so value types can build their text anywhere.
//

import Foundation
import Account
import StoryKit

enum SubscriptionsStrings {

	// MARK: - Screen

	static var title: String {
		NSLocalizedString("Subscriptions", comment: "Subscriptions: the title of the screen that lists every subscribed feed with its health")
	}

	/// "86 feeds", beside the title.
	static func feedCount(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 feed", comment: "Subscriptions: the number of feeds, beside the title, when there is one")
		}
		let format = NSLocalizedString("%lld feeds", comment: "Subscriptions: the number of feeds, beside the title, such as “86 feeds”")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - Empty

	static var noFeedsTitle: String {
		NSLocalizedString("No Feeds Yet", comment: "Subscriptions: title shown when there are no feeds")
	}

	static var noFeedsMessage: String {
		NSLocalizedString("Add sources to see how each one is doing.", comment: "Subscriptions: message shown when there are no feeds")
	}

	/// Shown in place of the rows when a filter matches no feed. Nil for All.
	static func noMatchesMessage(_ filter: SubscriptionFilter) -> String? {
		switch filter {
		case .all:
			nil
		case .needsAttention:
			NSLocalizedString("No feeds need attention.", comment: "Subscriptions: shown when the Needs Attention filter matches no feed")
		case .limited:
			NSLocalizedString("No feeds are limited.", comment: "Subscriptions: shown when the Limited filter matches no feed")
		case .healthy:
			NSLocalizedString("No feeds are healthy.", comment: "Subscriptions: shown when the Healthy filter matches no feed")
		}
	}

	// MARK: - Columns

	static var feedColumnTitle: String {
		NSLocalizedString("Feed", comment: "Subscriptions: title of the column with the feed’s name")
	}

	static var healthColumnTitle: String {
		NSLocalizedString("Health", comment: "Subscriptions: title of the column with the feed’s health, and the name of the health filter")
	}

	static var lastArticleColumnTitle: String {
		NSLocalizedString("Last Article", comment: "Subscriptions: title of the column that says when the feed last published")
	}

	static var feedTextColumnTitle: String {
		NSLocalizedString("Feed Text", comment: "Subscriptions: title of the column that says how much text the feed carries")
	}

	static var leanColumnTitle: String {
		NSLocalizedString("Lean", comment: "Subscriptions: title of the column with the feed’s lean label")
	}

	static var accountColumnTitle: String {
		NSLocalizedString("Account", comment: "Subscriptions: title of the column with the feed’s account")
	}

	// MARK: - Commands

	static var getInfo: String {
		NSLocalizedString("Get Info", comment: "Subscriptions: command that opens the feed inspector")
	}

	static var openHomePage: String {
		NSLocalizedString("Open Home Page", comment: "Command")
	}

	static var copyFeedURL: String {
		NSLocalizedString("Copy Feed URL", comment: "Command")
	}

	static var showInSidebar: String {
		NSLocalizedString("Show in Sidebar", comment: "Subscriptions: command that selects the feed in the sidebar")
	}

	static var unsubscribe: String {
		NSLocalizedString("Unsubscribe…", comment: "Subscriptions: command that removes the selected feeds, after a confirmation")
	}

	/// "Unsubscribe from “The Daily Example”?"
	static func unsubscribeConfirmationTitle(feedName: String) -> String {
		let format = NSLocalizedString("Unsubscribe from “%@”?", comment: "Subscriptions: title of the confirmation before unsubscribing from one feed; the placeholder is the feed’s name")
		return String.localizedStringWithFormat(format, feedName)
	}

	/// "Unsubscribe from 3 Feeds?"
	static func unsubscribeConfirmationTitle(feedCount: Int) -> String {
		let format = NSLocalizedString("Unsubscribe from %lld Feeds?", comment: "Subscriptions: title of the confirmation before unsubscribing from several feeds, such as “Unsubscribe from 3 Feeds?”")
		return String.localizedStringWithFormat(format, feedCount)
	}

	static var unsubscribeConfirmationMessage: String {
		NSLocalizedString("Its articles will be removed. You can undo this.", comment: "Subscriptions: text of the confirmation before unsubscribing")
	}

	/// The confirmation’s button, and the name of the action in Edit > Undo.
	static var unsubscribeButton: String {
		NSLocalizedString("Unsubscribe", comment: "Subscriptions: the confirmation’s button that unsubscribes, and the name of the action in Edit > Undo")
	}

	// MARK: - Health

	/// "Needs Attention", "Limited" or "Healthy".
	static func healthName(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			NSLocalizedString("Needs Attention", comment: "Subscriptions: health of a feed that has no articles, has stopped publishing or cannot be fetched")
		case .limited:
			NSLocalizedString("Limited", comment: "Subscriptions: health of a feed that carries only short excerpts, with no working Reader View")
		case .healthy:
			NSLocalizedString("Healthy", comment: "Subscriptions: health of a feed with nothing to fix")
		}
	}

	/// One sentence explaining a health level, for the help popover.
	static func healthExplanation(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			NSLocalizedString("The feed has no articles, has published nothing for 30 days, or cannot be fetched.", comment: "Subscriptions help: what Needs Attention means")
		case .limited:
			NSLocalizedString("The feed carries only short excerpts, and Reader View is blocked on its site or has not been tried yet.", comment: "Subscriptions help: what Limited means")
		case .healthy:
			NSLocalizedString("The feed is working: it carries enough text, or Reader View works on its site.", comment: "Subscriptions help: what Healthy means")
		}
	}

	// MARK: - Filter

	/// The filter's segment titles: "All", or a health name.
	static func filterName(_ filter: SubscriptionFilter) -> String {
		switch filter {
		case .all:
			NSLocalizedString("All", comment: "Subscriptions: filter that shows every feed")
		case .needsAttention:
			healthName(.needsAttention)
		case .limited:
			healthName(.limited)
		case .healthy:
			healthName(.healthy)
		}
	}

	/// A segment's title with the number of feeds it shows, such as "Limited 3".
	static func filterName(_ filter: SubscriptionFilter, count: Int) -> String {
		let format = NSLocalizedString("%1$@ %2$lld", comment: "Subscriptions: a filter’s name and the number of feeds it shows, such as “Limited 3”")
		return String.localizedStringWithFormat(format, filterName(filter), count)
	}

	// MARK: - Activity

	static var stale: String {
		NSLocalizedString("Stale", comment: "Subscriptions: a feed whose newest article is more than 30 days old")
	}

	static var couldNotBeFetched: String {
		NSLocalizedString("Could not be fetched", comment: "Subscriptions: a feed whose last download failed, other than with an HTTP error")
	}

	static var waitingToSync: String {
		NSLocalizedString("Waiting to sync", comment: "Subscriptions: a feed with no articles that Wireloom holds back to space out requests to its host")
	}

	static var noArticles: String {
		NSLocalizedString("No articles", comment: "Subscriptions: a feed that was fetched successfully but has no articles")
	}

	static var notFetchedYet: String {
		NSLocalizedString("Not fetched yet", comment: "Subscriptions: a feed with no articles that has not been fetched yet, such as one just added")
	}

	/// "Last article 3 days ago".
	static func lastArticle(_ date: Date, now: Date = Date()) -> String {
		let format = NSLocalizedString("Last article %@", comment: "Subscriptions: when a feed last published, such as “Last article 3 days ago”")
		return String.localizedStringWithFormat(format, relativeDate(date, now: now))
	}

	/// "Stale, last article 40 days ago".
	static func staleLastArticle(_ date: Date, now: Date = Date()) -> String {
		let format = NSLocalizedString("Stale, last article %@", comment: "Subscriptions: a feed that has stopped publishing, and when it last did, such as “Stale, last article 40 days ago”")
		return String.localizedStringWithFormat(format, relativeDate(date, now: now))
	}

	/// "Stale: 4 months ago", for a column whose title already says Last Article.
	static func staleSince(_ date: Date, now: Date = Date()) -> String {
		let format = NSLocalizedString("Stale: %@", comment: "Subscriptions, Last Article column: a feed that has stopped publishing, and when it last did, such as “Stale: 4 months ago”")
		return String.localizedStringWithFormat(format, relativeDate(date, now: now))
	}

	/// "Last article 3 days ago", "Stale, last article 40 days ago", or for a feed
	/// with no articles "Could not be fetched", "Waiting to sync", "No articles" or "Not fetched yet".
	static func activityText(_ activity: FeedActivity, now: Date = Date()) -> String {
		switch activity {
		case .active(let date):
			lastArticle(date, now: now)
		case .stale(let date):
			staleLastArticle(date, now: now)
		case .couldNotBeFetched:
			couldNotBeFetched
		case .waitingToSync:
			waitingToSync
		case .noArticles:
			noArticles
		case .notFetchedYet:
			notFetchedYet
		}
	}

	/// "3 days ago", "yesterday", "2 hours ago". A date in the future reads as now.
	static func relativeDate(_ date: Date, now: Date = Date()) -> String {
		let formatter = RelativeDateTimeFormatter()
		formatter.dateTimeStyle = .named
		formatter.unitsStyle = .full
		return formatter.localizedString(for: min(date, now), relativeTo: now)
	}

	/// "Feed error (404)".
	static func feedError(_ statusCode: Int) -> String {
		let format = NSLocalizedString("Feed error (%lld)", comment: "Subscriptions: the feed’s address returned an HTTP error, such as “Feed error (404)”")
		return String.localizedStringWithFormat(format, statusCode)
	}

	/// "Feed error (404)" or "Could not be fetched" when the last fetch failed; nil when it did not.
	static func fetchErrorText(for row: SubscriptionRow) -> String? {
		if let httpErrorCode = row.httpErrorCode {
			return feedError(httpErrorCode)
		}
		return row.fetchFailure == nil ? nil : couldNotBeFetched
	}

	/// Why a download failed, to end a sentence: "the connection timed out".
	static func fetchFailureDescription(_ failure: FeedFetchFailure) -> String {
		switch failure {
		case .hostNotFound:
			NSLocalizedString("the server could not be found", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		case .timedOut:
			NSLocalizedString("the connection timed out", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		case .cannotConnect:
			NSLocalizedString("the server could not be reached", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		case .secureConnectionFailed:
			NSLocalizedString("a secure connection could not be made", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		case .unreadable:
			NSLocalizedString("the feed could not be read", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		case .other:
			NSLocalizedString("the download failed", comment: "Subscriptions: why a feed could not be fetched; ends the sentence “Wireloom could not fetch this feed: …”")
		}
	}

	// MARK: - Feed text

	/// "Full text", "Partial text", "Short excerpts" or "No recent articles".
	static func feedTextName(_ tier: FeedTextTier) -> String {
		switch tier {
		case .fullText:
			NSLocalizedString("Full text", comment: "Subscriptions: the feed carries whole articles")
		case .partial:
			NSLocalizedString("Partial text", comment: "Subscriptions: the feed carries part of each article")
		case .shortExcerpts:
			NSLocalizedString("Short excerpts", comment: "Subscriptions: the feed carries only a few sentences per article")
		case .noRecentArticles:
			NSLocalizedString("No recent articles", comment: "Subscriptions: the feed has no articles to measure")
		}
	}

	/// "About 250 words per article".
	static func averageWords(_ wordCount: Int) -> String {
		let format = NSLocalizedString("About %lld words per article", comment: "Subscriptions: the average length of a feed’s articles, such as “About 250 words per article”")
		return String.localizedStringWithFormat(format, wordCount)
	}

	// MARK: - Reader View

	static var readerView: String {
		NSLocalizedString("Reader View", comment: "Subscriptions: column and label for whether Reader View works on a feed’s site")
	}

	/// "Works", "Blocked" or "Not tried yet".
	static func readerViewName(_ status: ReaderViewStatus) -> String {
		switch status {
		case .works:
			NSLocalizedString("Works", comment: "Subscriptions: Reader View got the article’s text the last time it ran for this feed")
		case .blocked:
			NSLocalizedString("Blocked", comment: "Subscriptions: the site refused Reader View, or gave only a teaser, the last time it ran for this feed")
		case .notTried:
			NSLocalizedString("Not tried yet", comment: "Subscriptions: Reader View has not run for any article of this feed")
		}
	}

	/// "Reader View Blocked", where the status stands without its column title.
	static func readerViewWithStatus(_ status: ReaderViewStatus) -> String {
		"\(readerView) \(readerViewName(status))"
	}

	/// What "Not tried yet" means, for the help popover.
	static var readerViewNotTriedExplanation: String {
		NSLocalizedString("Reader View “Not tried yet” means Reader View has not run on an article from this feed. Wireloom never loads pages just to test a feed.", comment: "Subscriptions help: what Reader View “Not tried yet” means")
	}

	// MARK: - Feeds list (iOS)

	/// The Feeds tab’s filter button, for VoiceOver.
	static var filterFeeds: String {
		NSLocalizedString("Filter Feeds", comment: "Feeds tab: accessibility label of the button that filters the list by feed health")
	}

	/// The filter menu’s first choice.
	static var allFeeds: String {
		NSLocalizedString("All Feeds", comment: "Feeds tab filter menu: shows every feed, in accounts and folders")
	}

	/// "Needs Attention (2)".
	static func filterMenuTitle(_ level: FeedHealthLevel, count: Int) -> String {
		let format = NSLocalizedString("%1$@ (%2$lld)", comment: "Feeds tab filter menu: a health level and the number of feeds at it, such as “Needs Attention (2)”")
		return String.localizedStringWithFormat(format, healthName(level), count)
	}

	/// The line above the filtered list that says what it shows.
	static func filteredListExplanation(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			NSLocalizedString("Showing feeds that need attention.", comment: "Feeds tab: line above the list while it shows only feeds that need attention")
		case .limited:
			NSLocalizedString("Showing feeds with limited text.", comment: "Feeds tab: line above the list while it shows only feeds whose health is Limited")
		case .healthy:
			NSLocalizedString("Showing healthy feeds.", comment: "Feeds tab: line above the list while it shows only healthy feeds")
		}
	}

	static var showAll: String {
		NSLocalizedString("Show All", comment: "Feeds tab: button that removes the health filter and shows every feed again")
	}

	/// Shown in place of the filtered list when no feed matches.
	static func filteredListEmpty(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			NSLocalizedString("No feeds need attention.", comment: "Feeds tab: the Needs Attention filter has no feeds to show")
		case .limited:
			NSLocalizedString("No feeds are limited.", comment: "Feeds tab: the Limited filter has no feeds to show")
		case .healthy:
			NSLocalizedString("No feeds are healthy.", comment: "Feeds tab: the Healthy filter has no feeds to show")
		}
	}

	static var feedsListEmptyTitle: String {
		NSLocalizedString("No Feeds Yet", comment: "Feeds tab: title shown when there are no feeds")
	}

	static var feedsListEmptyMessage: String {
		NSLocalizedString("Add sources to see their articles here.", comment: "Feeds tab: message shown when there are no feeds")
	}

	static var browseSources: String {
		NSLocalizedString("Browse Sources", comment: "Feeds tab Add menu: opens the list of known sources to subscribe to")
	}

	// MARK: - Health section (feed inspector)

	static var healthSectionTitle: String {
		NSLocalizedString("Health", comment: "Feed inspector: title of the section that shows the feed’s health")
	}

	static var healthLoading: String {
		NSLocalizedString("Checking this feed", comment: "Feed inspector: shown in the Health section while the feed’s health is being measured")
	}

	static var activityTitle: String {
		NSLocalizedString("Activity", comment: "Feed inspector, Health section: label of the row that says when the feed last published")
	}

	static var feedTextTitle: String {
		NSLocalizedString("Feed Text", comment: "Feed inspector, Health section: label of the row that says how much text the feed carries")
	}

	/// The activity, or the feed error when there is one: what the row’s second line says.
	static func activityOrErrorText(for row: SubscriptionRow, now: Date = Date()) -> String {
		fetchErrorText(for: row) ?? activityText(row.activity, now: now)
	}

	/// One plain sentence saying why a feed is not Healthy. Nil for a Healthy feed.
	static func healthReason(for row: SubscriptionRow) -> String? {
		switch row.health {
		case .healthy:
			return nil
		case .needsAttention:
			if let httpErrorCode = row.httpErrorCode {
				let format = NSLocalizedString("This feed’s address returned an error (%lld) the last time Wireloom checked it.", comment: "Feed inspector, Health section: why a feed needs attention; the number is an HTTP status such as 404")
				return String.localizedStringWithFormat(format, httpErrorCode)
			}
			if let fetchFailure = row.fetchFailure {
				let format = NSLocalizedString("Wireloom could not fetch this feed: %@.", comment: "Feed inspector, Health section: why a feed needs attention; the placeholder says why, such as “the connection timed out”")
				return String.localizedStringWithFormat(format, fetchFailureDescription(fetchFailure))
			}
			return activityReason(row.activity)
		case .limited:
			if case .blocked = row.readerViewStatus {
				return NSLocalizedString("This feed carries only short excerpts and its site blocks Reader View, so AI Summaries and Coverage Gap analysis have little text to work from.", comment: "Feed inspector, Health section: why a feed is Limited")
			}
			return NSLocalizedString("This feed carries only short excerpts and Reader View has not been tried on its site, so AI Summaries and Coverage Gap analysis have little text to work from.", comment: "Feed inspector, Health section: why a feed is Limited")
		}
	}

	/// Why a feed that needs attention for its activity does: stale, or no articles and why.
	private static func activityReason(_ activity: FeedActivity) -> String {
		switch activity {
		case .active, .stale:
			return NSLocalizedString("This feed has published nothing for more than 30 days.", comment: "Feed inspector, Health section: why a feed needs attention")
		case .couldNotBeFetched:
			return NSLocalizedString("Wireloom could not fetch this feed.", comment: "Feed inspector, Health section: why a feed with no articles needs attention, when the reason for the failure is not known")
		case .waitingToSync(let nextAttemptDate):
			let reason = NSLocalizedString("Wireloom is spacing out requests to this feed’s host, so it has not been fetched yet.", comment: "Feed inspector, Health section: why a feed with no articles needs attention: Wireloom holds it back so as not to overload its host")
			guard let nextAttemptDate else {
				return reason
			}
			let format = NSLocalizedString("Next attempt after %@.", comment: "Feed inspector, Health section: when a feed held back for its host may next be fetched; the placeholder is a time, or a date and time")
			return reason + " " + String.localizedStringWithFormat(format, nextAttemptText(nextAttemptDate))
		case .noArticles:
			return NSLocalizedString("This feed was fetched successfully but contains no articles.", comment: "Feed inspector, Health section: why a feed with no articles needs attention")
		case .notFetchedYet:
			return NSLocalizedString("This feed has not been fetched yet.", comment: "Feed inspector, Health section: why a feed with no articles needs attention, when it has not been fetched yet for no known reason")
		}
	}

	/// A time today, else a date and time, in the user’s format.
	private static func nextAttemptText(_ date: Date) -> String {
		if Calendar.current.isDateInToday(date) {
			return date.formatted(date: .omitted, time: .shortened)
		}
		return date.formatted(date: .abbreviated, time: .shortened)
	}

	/// One line under the Activity row.
	static func activityNote(for row: SubscriptionRow) -> String {
		if row.httpErrorCode != nil {
			return NSLocalizedString("The feed’s address returned an error the last time it was checked.", comment: "Feed inspector, Health section: note under Activity for a feed whose address returns an error")
		}
		if row.fetchFailure != nil {
			return couldNotBeFetchedNote
		}
		switch row.activity {
		case .active:
			return NSLocalizedString("The feed is publishing.", comment: "Feed inspector, Health section: note under Activity for a feed with recent articles")
		case .stale:
			return NSLocalizedString("The feed has published nothing for more than 30 days.", comment: "Feed inspector, Health section: note under Activity for a stale feed")
		case .couldNotBeFetched:
			return couldNotBeFetchedNote
		case .waitingToSync:
			return NSLocalizedString("The feed is waiting its turn to be fetched.", comment: "Feed inspector, Health section: note under Activity for a feed Wireloom holds back to space out requests to its host")
		case .noArticles:
			return NSLocalizedString("The feed was fetched but has no articles.", comment: "Feed inspector, Health section: note under Activity for a feed fetched successfully with no articles")
		case .notFetchedYet:
			return NSLocalizedString("The feed has not been fetched yet.", comment: "Feed inspector, Health section: note under Activity for a feed not fetched yet")
		}
	}

	private static var couldNotBeFetchedNote: String {
		NSLocalizedString("The feed could not be fetched the last time Wireloom tried.", comment: "Feed inspector, Health section: note under Activity for a feed whose last download failed")
	}

	/// One line under the Feed Text row.
	static func feedTextNote(for row: SubscriptionRow) -> String {
		guard let averageWordCount = row.averageWordCount else {
			return NSLocalizedString("There are no articles to measure.", comment: "Feed inspector, Health section: note under Feed Text for a feed with no articles")
		}
		let format = NSLocalizedString("About %lld words per article, averaged over its recent articles.", comment: "Feed inspector, Health section: note under Feed Text, such as “About 42 words per article, averaged over its recent articles.”")
		return String.localizedStringWithFormat(format, averageWordCount)
	}

	/// One line under the Reader View row.
	static func readerViewNote(for row: SubscriptionRow) -> String {
		switch row.readerViewStatus {
		case .works(let date):
			let format = NSLocalizedString("Reader View got the article’s text when it last ran, on %@.", comment: "Feed inspector, Health section: note under Reader View when it works; the placeholder is a date")
			return String.localizedStringWithFormat(format, noteDate(date))
		case .blocked(let date):
			let format = NSLocalizedString("The site refused, or gave only a teaser, when Reader View last ran, on %@.", comment: "Feed inspector, Health section: note under Reader View when it is blocked; the placeholder is a date")
			return String.localizedStringWithFormat(format, noteDate(date))
		case .notTried:
			return NSLocalizedString("Reader View has not run on an article from this feed. Wireloom never loads pages just to test a feed.", comment: "Feed inspector, Health section: note under Reader View when it has not been tried")
		}
	}

	/// "12 December 2026", in the user’s format.
	private static func noteDate(_ date: Date) -> String {
		date.formatted(date: .long, time: .omitted)
	}

	// MARK: - VoiceOver

	/// The whole row as one sentence, such as "The Daily Example, Needs Attention: Stale, last article 40 days ago,
	/// Short excerpts, About 35 words per article, Reader View Blocked, Lean Left."
	/// `includesMeasures` is false where the row doesn’t show feed text and Reader View (iOS, a feed with no articles).
	static func accessibilitySummary(for row: SubscriptionRow, includesAccount: Bool, includesMeasures: Bool = true, now: Date = Date()) -> String {
		var name = row.feedName
		if includesAccount {
			name += " (\(row.accountName))"
		}
		var details = [String]()
		// A feed with no articles that could not be fetched is described by its error alone.
		if row.activity != .couldNotBeFetched {
			details.append(activityText(row.activity, now: now))
		}
		if let fetchErrorText = fetchErrorText(for: row) {
			details.append(fetchErrorText)
		}
		if includesMeasures {
			details.append(feedTextName(row.feedTextTier))
			if let averageWordCount = row.averageWordCount {
				details.append(averageWords(averageWordCount))
			}
			details.append(readerViewWithStatus(row.readerViewStatus))
		}
		details.append(row.leanState.summaryText)

		let format = NSLocalizedString("%1$@, %2$@: %3$@.", comment: "Subscriptions, VoiceOver: a feed’s row as one sentence: the feed’s name, its health, then the details separated by commas")
		let detailsText = details.joined(separator: ", ")
		return String.localizedStringWithFormat(format, name, healthName(row.health), detailsText)
	}
}
