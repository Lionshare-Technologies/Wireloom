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

	// MARK: - Health

	/// "Needs Attention", "Limited" or "Healthy".
	static func healthName(_ level: FeedHealthLevel) -> String {
		switch level {
		case .needsAttention:
			NSLocalizedString("Needs Attention", comment: "Subscriptions: health of a feed that has stopped publishing or returns an error")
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
			NSLocalizedString("The feed has published nothing for 30 days, or its address returns an error.", comment: "Subscriptions help: what Needs Attention means")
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

	static var noArticlesYet: String {
		NSLocalizedString("No articles yet", comment: "Subscriptions: a feed with no articles")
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

	/// "Last article 3 days ago", "Stale, last article 40 days ago" or "No articles yet".
	static func activityText(_ activity: FeedActivity, now: Date = Date()) -> String {
		switch activity {
		case .active(let date):
			lastArticle(date, now: now)
		case .stale(let date):
			staleLastArticle(date, now: now)
		case .noArticlesYet:
			noArticlesYet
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

	// MARK: - VoiceOver

	/// The whole row as one sentence, such as "The Daily Example, Needs Attention: Stale, last article 40 days ago,
	/// Short excerpts, About 35 words per article, Reader View Blocked, Lean Left."
	static func accessibilitySummary(for row: SubscriptionRow, includesAccount: Bool, now: Date = Date()) -> String {
		var name = row.feedName
		if includesAccount {
			name += " (\(row.accountName))"
		}
		var details = [String]()
		details.append(activityText(row.activity, now: now))
		if let httpErrorCode = row.httpErrorCode {
			details.append(feedError(httpErrorCode))
		}
		details.append(feedTextName(row.feedTextTier))
		if let averageWordCount = row.averageWordCount {
			details.append(averageWords(averageWordCount))
		}
		details.append(readerViewWithStatus(row.readerViewStatus))
		details.append(row.leanState.summaryText)

		let format = NSLocalizedString("%1$@, %2$@: %3$@.", comment: "Subscriptions, VoiceOver: a feed’s row as one sentence: the feed’s name, its health, then the details separated by commas")
		let detailsText = details.joined(separator: ", ")
		return String.localizedStringWithFormat(format, name, healthName(row.health), detailsText)
	}
}
