//
//  SubscriptionsViewModel.swift
//  Wireloom
//
//  Every subscribed feed with its health, for the Subscriptions screen on
//  both platforms (Technotes/SubscriptionsHealth.md). Modelled on
//  `DinosaursViewModel`. Activity and feed text are computed on demand;
//  Reader View outcomes come from `Stories.sqlite3`.
//

import Foundation
import os
import RSCore
import RSWeb
import Account
import StoryKit
import StoriesDatabase

enum SubscriptionSortKey: String, CaseIterable, Sendable {
	case health
	case feedName
	case accountName
	case feedURL
	case newestArticleDate
	case httpErrorCode
	case feedText
	case readerView
	case lean
}

enum SubscriptionFilter: String, CaseIterable, Identifiable, Sendable {
	case all
	case needsAttention
	case limited
	case healthy

	var id: String {
		rawValue
	}

	func includes(_ health: FeedHealthLevel) -> Bool {
		switch self {
		case .all:
			true
		case .needsAttention:
			health == .needsAttention
		case .limited:
			health == .limited
		case .healthy:
			health == .healthy
		}
	}
}

struct SubscriptionRow: Identifiable {

	/// The account ID and feed ID: unique across accounts.
	let id: String
	let feed: Feed
	let account: Account
	let accountName: String
	let feedName: String
	let feedURL: String
	let homePageURL: String?
	let activity: FeedActivity
	/// The feed's last HTTP status, only when it is an error (400 and up).
	let httpErrorCode: Int?
	/// Why the last fetch failed, when it was not an HTTP status. Nil when there is an `httpErrorCode`.
	let fetchFailure: FeedFetchFailure?
	let feedText: FeedTextMeasurement
	let readerViewStatus: ReaderViewStatus
	let health: FeedHealthLevel
	let leanState: FeedLeanState

	var feedKey: FeedKey {
		FeedKey(accountID: account.accountID, feedID: feed.feedID)
	}

	var newestArticleDate: Date? {
		activity.newestArticleDate
	}

	var isStale: Bool {
		activity.isStale
	}

	/// The feed has no articles at all (whatever the reason), so its feed text and Reader View have nothing to measure.
	var hasNoArticles: Bool {
		activity.newestArticleDate == nil
	}

	/// The activity is shown as a warning: stale, no articles, or the last fetch failed.
	var isActivityWarning: Bool {
		activity.needsAttention || httpErrorCode != nil || fetchFailure != nil
	}

	/// When a feed waiting to sync may next be fetched, when known.
	var nextAttemptDate: Date? {
		activity.nextAttemptDate
	}

	var feedTextTier: FeedTextTier {
		feedText.tier
	}

	var averageWordCount: Int? {
		feedText.averageWordCount
	}

	var readerViewDate: Date? {
		readerViewStatus.date
	}
}

/// A feed removed from its folders, kept so the removal can be undone.
@MainActor struct SubscriptionDeletion {

	let feed: Feed
	let account: Account
	let containers: [Container]
}

@Observable
@MainActor final class SubscriptionsViewModel {

	/// The rows the filter allows, sorted.
	private(set) var rows = [SubscriptionRow]()
	private(set) var isLoading = false
	private(set) var showAccountColumn = false
	private(set) var sortKey = SubscriptionSortKey.health
	private(set) var sortAscending = true
	/// The number of feeds each filter shows, for the segmented control.
	private(set) var counts = [SubscriptionFilter: Int]()

	var filter = SubscriptionFilter.all {
		didSet {
			if filter != oldValue {
				applyFilterAndSort()
			}
		}
	}

	/// Every row, whatever the filter.
	@ObservationIgnored private var allRows = [SubscriptionRow]()
	@ObservationIgnored private var refreshGeneration = 0
	@ObservationIgnored private var isObserving = false
	@ObservationIgnored private var scheduledRefreshTask: Task<Void, Never>?

	/// Changes that arrive together, such as feeds removed one by one, become one refresh.
	private static let refreshDelay = Duration.seconds(1)
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "SubscriptionsViewModel")

	func count(for filter: SubscriptionFilter) -> Int {
		counts[filter] ?? 0
	}

	// MARK: - Refreshing

	/// Measures every feed again. Safe to call while a refresh is running:
	/// the newest call's rows win.
	func refresh() async {
		refreshGeneration += 1
		let generation = refreshGeneration
		isLoading = true
		let start = Date()

		let newRows = await makeRows(now: start)
		guard generation == refreshGeneration else {
			return
		}

		allRows = newRows
		showAccountColumn = AccountManager.shared.activeAccounts.count > 1
		updateCounts()
		applyFilterAndSort()
		isLoading = false

		let elapsed = Date().timeIntervalSince(start)
		Self.logger.info("SubscriptionsViewModel refresh: \(String(format: "%.3f", elapsed)) seconds, \(newRows.count) rows")
	}

	func clear() {
		allRows = []
		rows = []
		updateCounts()
	}

	// MARK: - Observing

	/// Call when the screen appears. Feeds added or removed, accounts
	/// changed, a finished refresh and new Reader View outcomes bring a
	/// refresh, a second later. Article downloads alone do not.
	func startObserving() {
		guard !isObserving else {
			return
		}
		isObserving = true
		let center = NotificationCenter.default
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .ChildrenDidChange, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .AccountRefreshDidFinish, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .UserDidAddAccount, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .UserDidDeleteAccount, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .AccountStateDidChange, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .DisplayNameDidChange, object: nil)
		center.addObserver(self, selector: #selector(handleChange(_:)), name: .readerViewOutcomeDidChange, object: nil)
		center.addObserver(self, selector: #selector(handleFeedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
	}

	/// Call when the screen disappears.
	func stopObserving() {
		guard isObserving else {
			return
		}
		isObserving = false
		// swiftlint:disable:next notification_center_detachment
		NotificationCenter.default.removeObserver(self)
		scheduledRefreshTask?.cancel()
		scheduledRefreshTask = nil
	}

	@objc func handleChange(_ notification: Notification) {
		scheduleRefresh()
	}

	@objc func handleFeedSettingDidChange(_ notification: Notification) {
		// Settings change many times per feed during a refresh; only those
		// the screen shows bring a refresh, and the response code comes with
		// the refresh's end.
		guard let key = notification.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey else {
			return
		}
		switch key {
		case .leanLabel, .editedName, .homePageURL:
			scheduleRefresh()
		default:
			break
		}
	}

	// MARK: - Sorting

	/// Sorts by `key`. Ties are broken by feed name, then address, always A to Z.
	func sortBy(_ key: SubscriptionSortKey, ascending: Bool) {
		sortKey = key
		sortAscending = ascending
		applyFilterAndSort()
	}

	/// Back to the default order: worst health first, then by name.
	func sortByDefault() {
		sortBy(.health, ascending: true)
	}

	// MARK: - Unsubscribing

	/// Removes the feeds from every folder they are in, and from the list at
	/// once. Keep the result to undo with `performRestorations(_:)`.
	func unsubscribe(_ rowsToRemove: [SubscriptionRow]) -> [SubscriptionDeletion] {
		let deletions = rowsToRemove.map { row in
			SubscriptionDeletion(feed: row.feed, account: row.account, containers: row.account.existingContainers(withFeed: row.feed))
		}
		performDeletions(deletions)
		let removedIDs = Set(rowsToRemove.map(\.id))
		allRows.removeAll { removedIDs.contains($0.id) }
		updateCounts()
		applyFilterAndSort()
		return deletions
	}

	/// Removes the feeds again (redo).
	func performDeletions(_ deletions: [SubscriptionDeletion]) {
		for deletion in deletions {
			for container in deletion.containers {
				deletion.account.removeFeed(deletion.feed, from: container) { _ in }
			}
		}
	}

	/// Puts the feeds back where they were (undo). Call `refresh()` afterwards.
	func performRestorations(_ deletions: [SubscriptionDeletion]) {
		for deletion in deletions {
			for container in deletion.containers {
				deletion.account.restoreFeed(deletion.feed, container: container) { _ in }
			}
		}
	}
}

// MARK: - Private

private extension SubscriptionsViewModel {

	func scheduleRefresh() {
		scheduledRefreshTask?.cancel()
		scheduledRefreshTask = Task { [weak self] in
			do {
				try await Task.sleep(for: Self.refreshDelay)
			} catch {
				// Cancelled: a later change scheduled another refresh, or observing stopped.
				return
			}
			await self?.refresh()
		}
	}

	func makeRows(now: Date) async -> [SubscriptionRow] {
		let outcomes = await StoryCoordinator.shared.storiesDatabase?.fetchReaderViewOutcomes() ?? [:]
		var newRows = [SubscriptionRow]()
		for account in AccountManager.shared.activeAccounts {
			let accountName = account.nameForDisplay
			let feeds = Array(account.flattenedFeeds())
			let latestDates = await account.fetchLastUpdateDates()
			let measurements = await FeedTextMeasurer.measurements(for: account, feeds: feeds, now: now)
			for feed in feeds {
				let feedKey = FeedKey(accountID: account.accountID, feedID: feed.feedID)
				newRows.append(makeRow(feed: feed, account: account, accountName: accountName, newestArticleDate: latestDates[feed.feedID], measurement: measurements[feed.feedID], outcome: outcomes[feedKey], now: now))
			}
		}
		await deleteOutcomesOfFeedsThatAreGone(outcomes)
		return newRows
	}

	func makeRow(feed: Feed, account: Account, accountName: String, newestArticleDate: Date?, measurement: FeedTextMeasurement?, outcome: ReaderViewOutcomeRecord?, now: Date) -> SubscriptionRow {
		let httpErrorCode = FeedHealthRules.isHTTPError(feed.lastResponseCode) ? feed.lastResponseCode : nil
		let fetchFailure = httpErrorCode == nil ? feed.lastFetchFailure : nil
		// Sync services fetch their feeds themselves: what they send is all there is.
		let fetchesFeedsItself = account.type == .onMyMac || account.type == .cloudKit
		let isThrottled = fetchesFeedsItself && Self.isHeldBackForItsHost(feed)
		let activity = FeedHealthRules.activity(
			newestArticleDate: newestArticleDate,
			lastFetchFailed: httpErrorCode != nil || fetchFailure != nil,
			isThrottled: isThrottled,
			nextAttemptDate: isThrottled ? Self.openRSSOrgNextAttemptDate(now: now) : nil,
			hasBeenFetched: !fetchesFeedsItself || feed.lastCheckDate != nil,
			now: now
		)
		let feedText = measurement ?? .noRecentArticles
		let readerViewStatus = ReaderViewStatus(outcome: outcome?.outcome, date: outcome?.date)
		let health = FeedHealthRules.health(activity: activity, responseCode: httpErrorCode, hasFetchFailure: fetchFailure != nil, textTier: feedText.tier, readerViewStatus: readerViewStatus)
		return SubscriptionRow(
			id: account.accountID + "\n" + feed.feedID,
			feed: feed,
			account: account,
			accountName: accountName,
			feedName: feed.nameForDisplay,
			feedURL: feed.url,
			homePageURL: feed.homePageURL,
			activity: activity,
			httpErrorCode: httpErrorCode,
			fetchFailure: fetchFailure,
			feedText: feedText,
			readerViewStatus: readerViewStatus,
			health: health,
			leanState: feed.leanState
		)
	}

	/// An openrss.org feed never fetched: the refresher lets one such feed through
	/// per refresh, and the rest wait for the hourly openrss.org limit
	/// (`LocalAccountRefresher`, `DownloadSession.filteredURLs`).
	static func isHeldBackForItsHost(_ feed: Feed) -> Bool {
		feed.lastCheckDate == nil && SpecialCase.urlStringContainSpecialCase(feed.url, [SpecialCase.openRSSOrgHostName])
	}

	/// When the hourly openrss.org limit next lets a feed through; nil when it is not holding feeds back now.
	static func openRSSOrgNextAttemptDate(now: Date) -> Date? {
		let date = DownloadSession.openRSSOrgNextAllowedFetchDate
		return date > now ? date : nil
	}

	/// Outcomes of feeds no longer in any account, active or not, are deleted.
	func deleteOutcomesOfFeedsThatAreGone(_ outcomes: [FeedKey: ReaderViewOutcomeRecord]) async {
		guard !outcomes.isEmpty, let database = StoryCoordinator.shared.storiesDatabase else {
			return
		}
		var existingFeedKeys = Set<FeedKey>()
		for account in AccountManager.shared.accounts {
			for feed in account.flattenedFeeds() {
				existingFeedKeys.insert(FeedKey(accountID: account.accountID, feedID: feed.feedID))
			}
		}
		let goneFeedKeys = Set(outcomes.keys).subtracting(existingFeedKeys)
		await database.deleteReaderViewOutcomes(goneFeedKeys)
	}

	func updateCounts() {
		var newCounts = [SubscriptionFilter: Int]()
		for eachFilter in SubscriptionFilter.allCases {
			newCounts[eachFilter] = allRows.count(where: { eachFilter.includes($0.health) })
		}
		counts = newCounts
	}

	func applyFilterAndSort() {
		let ascending = sortAscending
		let key = sortKey
		let currentFilter = filter
		rows = allRows
			.filter { currentFilter.includes($0.health) }
			.sorted { lhs, rhs in
				let primary = Self.compare(lhs, rhs, by: key)
				if primary != .orderedSame {
					return ascending ? primary == .orderedAscending : primary == .orderedDescending
				}
				return Self.tiebreak(lhs, rhs) == .orderedAscending
			}
	}

	static func compare(_ lhs: SubscriptionRow, _ rhs: SubscriptionRow, by key: SubscriptionSortKey) -> ComparisonResult {
		switch key {
		case .health:
			compareValues(lhs.health, rhs.health)
		case .feedName:
			lhs.feedName.localizedCaseInsensitiveCompare(rhs.feedName)
		case .accountName:
			lhs.accountName.localizedCaseInsensitiveCompare(rhs.accountName)
		case .feedURL:
			lhs.feedURL.localizedCaseInsensitiveCompare(rhs.feedURL)
		case .newestArticleDate:
			compareOptionals(lhs.newestArticleDate, rhs.newestArticleDate)
		case .httpErrorCode:
			compareOptionals(lhs.httpErrorCode, rhs.httpErrorCode)
		case .feedText:
			compareOptionals(lhs.feedText.averageCharacterCount, rhs.feedText.averageCharacterCount)
		case .readerView:
			compareValues(readerViewRank(lhs.readerViewStatus), readerViewRank(rhs.readerViewStatus))
		case .lean:
			compareOptionals(lhs.leanState.position?.index, rhs.leanState.position?.index)
		}
	}

	/// Blocked first, then not tried, then works.
	static func readerViewRank(_ status: ReaderViewStatus) -> Int {
		switch status {
		case .blocked:
			0
		case .notTried:
			1
		case .works:
			2
		}
	}

	static func tiebreak(_ lhs: SubscriptionRow, _ rhs: SubscriptionRow) -> ComparisonResult {
		let nameResult = lhs.feedName.localizedCaseInsensitiveCompare(rhs.feedName)
		if nameResult != .orderedSame {
			return nameResult
		}
		let urlResult = lhs.feedURL.localizedCaseInsensitiveCompare(rhs.feedURL)
		if urlResult != .orderedSame {
			return urlResult
		}
		return lhs.accountName.localizedCaseInsensitiveCompare(rhs.accountName)
	}
}
