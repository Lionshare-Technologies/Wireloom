//
//  SourceSelectionModel.swift
//  Wireloom
//
//  The state behind the source picker (onboarding's Choose Your Sources and
//  Add Feed's Browse Sources): the catalog by category, search, which
//  sources the user already follows, the selection of feeds, how the
//  selection covers the lean scale, whether it is enough for Stories and
//  Coverage Gaps, and subscribing
//  to everything selected with progress and per-feed failures. It holds no
//  view code and never presents alerts.
//

import Foundation
import Observation
import RSCore
import Account
import StoryKit

// MARK: - Existing subscriptions

/// The feeds the user already follows, reduced to what the picker compares
/// against. Built from the active accounts by `current()`; tests build one directly.
struct SourceExistingSubscriptions: Sendable {

	/// Feed URLs, normalised with `SourceCatalog.normalizedURLString`.
	let normalizedFeedURLs: Set<String>
	/// Home page hosts, normalised (no "www.").
	let homePageHosts: Set<String>
	/// Every followed source ID (the feed URL, as `StoryCoordinator.sourceID(for:)` gives it).
	let sourceIDs: Set<String>
	/// Lean labels by source ID, as Coverage Gaps counts them.
	let leanLabelsBySourceID: [String: LeanLabel]
	/// Each followed feed's home page host, normalised, keyed by its source ID, where known.
	let homePageHostsBySourceID: [String: String]

	static let none = SourceExistingSubscriptions(feedURLs: [], homePageURLs: [], leanLabelsBySourceID: [:])

	/// - Parameters:
	///   - feedURLs: The followed feeds' URLs, as stored.
	///   - homePageURLs: The followed feeds' home pages, where known.
	///   - leanLabelsBySourceID: Labels keyed by feed URL.
	///   - homePageURLsBySourceID: The home page of each feed in `feedURLs` that has one, keyed by its URL.
	init(feedURLs: [String], homePageURLs: [String], leanLabelsBySourceID: [String: LeanLabel], homePageURLsBySourceID: [String: String] = [:]) {
		self.normalizedFeedURLs = Set(feedURLs.map { SourceCatalog.normalizedURLString($0) })
		self.homePageHosts = Set((homePageURLs + homePageURLsBySourceID.values).compactMap { SourceCatalog.normalizedHost(ofURLString: $0) })
		self.sourceIDs = Set(feedURLs)
		self.leanLabelsBySourceID = leanLabelsBySourceID
		self.homePageHostsBySourceID = homePageURLsBySourceID.compactMapValues { SourceCatalog.normalizedHost(ofURLString: $0) }
	}

	/// The feeds in every active account, with the labels Coverage Gaps uses.
	@MainActor static func current() -> SourceExistingSubscriptions {
		var feedURLs = [String]()
		var homePageURLsBySourceID = [String: String]()
		for account in AccountManager.shared.activeAccounts {
			for feed in account.flattenedFeeds() {
				let sourceID = StoryCoordinator.sourceID(for: feed)
				feedURLs.append(sourceID)
				if let homePageURL = feed.homePageURL {
					homePageURLsBySourceID[sourceID] = homePageURL
				}
			}
		}
		return SourceExistingSubscriptions(feedURLs: feedURLs, homePageURLs: [], leanLabelsBySourceID: StoryCoordinator.shared.leanLabels, homePageURLsBySourceID: homePageURLsBySourceID)
	}

	/// True when a followed feed has one of the source's feed URLs, or a home
	/// page on the source's domain (or a subdomain of it).
	func isSubscribed(to source: SourceCatalogSource) -> Bool {
		if source.feeds.contains(where: { normalizedFeedURLs.contains(SourceCatalog.normalizedURLString($0.url)) }) {
			return true
		}
		return homePageHosts.contains { SourceCatalog.host($0, isWithinDomain: source.domain) }
	}

	/// One key per followed source: the catalog source's ID for a feed of a
	/// catalog outlet (by feed URL, or by home page on its domain), and the
	/// feed's own normalised URL for any other feed. Two feeds of one outlet
	/// give one key.
	func sourceKeys(in catalog: SourceCatalog) -> Set<String> {
		var keys = Set<String>()
		for sourceID in sourceIDs {
			if let source = catalog.source(forFeedURL: sourceID) ?? homePageHostsBySourceID[sourceID].flatMap({ catalog.source(forDomain: $0) }) {
				keys.insert(SourceSelectionReadiness.catalogSourceKey(source.id))
			} else {
				keys.insert(SourceCatalog.normalizedURLString(sourceID))
			}
		}
		return keys
	}
}

// MARK: - Readiness

/// What the selection plus the feeds already followed would be enough for,
/// shown as the status symbol at the balance strip.
enum SourceSelectionReadiness: Sendable, Hashable {
	/// Fewer than `minimumSourcesForStories` sources: no story can form.
	case notEnoughForStories
	/// Enough for Stories, not yet for Coverage Gaps.
	case storiesOnly
	/// Enough for Stories and Coverage Gaps.
	case storiesAndCoverageGaps

	/// A story needs articles from at least two different sources: StoryKit's
	/// clusters count as stories only when `Story.sourceCount > 1`.
	static let minimumSourcesForStories = 2

	/// - Parameters:
	///   - sourceCount: Distinct sources, selected or followed. Two feeds of one outlet are one source.
	///   - meetsCoverageGapMinimum: Coverage Gaps' own unlock rule, for the same feeds.
	init(sourceCount: Int, meetsCoverageGapMinimum: Bool) {
		if sourceCount < Self.minimumSourcesForStories {
			self = .notEnoughForStories
		} else if meetsCoverageGapMinimum {
			self = .storiesAndCoverageGaps
		} else {
			self = .storiesOnly
		}
	}

	/// The key a catalog source is counted under, kept apart from feed URLs.
	static func catalogSourceKey(_ catalogSourceID: String) -> String {
		"catalog:" + catalogSourceID
	}
}

// MARK: - Filters

/// The picker's Side filter. Left includes Lean Left; Right includes Lean Right.
enum SourceSideFilter: CaseIterable, Sendable, Hashable {
	case all
	case left
	case center
	case right
	/// Sources with no suggested lean.
	case unlabelled

	/// "All Sides", "Left", "Center", "Right" or "Unlabelled".
	var name: String {
		SourceCatalogStrings.sideFilterName(self)
	}

	func matches(_ lean: LeanScalePosition?) -> Bool {
		switch self {
		case .all:
			true
		case .left:
			lean?.side == .left
		case .center:
			lean?.side == .center
		case .right:
			lean?.side == .right
		case .unlabelled:
			lean == nil
		}
	}
}

/// The picker's Feed Text filter, on a source's default feed.
enum SourceTextLevelFilter: CaseIterable, Sendable, Hashable {
	case any
	case full
	case partial
	case excerpt

	/// "Any Length", or the text level's name.
	var name: String {
		SourceCatalogStrings.textLevelFilterName(self)
	}

	/// The level this filter keeps; nil keeps every level.
	var textLevel: SourceTextLevel? {
		switch self {
		case .any:
			nil
		case .full:
			.full
		case .partial:
			.partial
		case .excerpt:
			.excerpt
		}
	}

	func matches(_ level: SourceTextLevel) -> Bool {
		guard let textLevel else {
			return true
		}
		return level == textLevel
	}
}

// MARK: - Model

@MainActor @Observable final class SourceSelectionModel {

	/// A catalog source as the picker shows it.
	struct SourceItem: Identifiable, Hashable, Sendable {
		let source: SourceCatalogSource
		/// From the lean table by domain; nil when the table has no entry.
		let suggestedLean: LeanScalePosition?
		/// Already followed: shown as Subscribed, and cannot be selected.
		let isAlreadySubscribed: Bool

		var id: String {
			source.id
		}
		var name: String {
			source.name
		}
		var defaultFeed: SourceCatalogFeed? {
			source.defaultFeed
		}
		var otherFeeds: [SourceCatalogFeed] {
			source.otherFeeds
		}
		var textLevel: SourceTextLevel {
			source.textLevel
		}
	}

	/// One category and its sources, after the filters, search and the country filter.
	struct CategorySection: Identifiable, Hashable, Sendable {
		let category: SourceCatalogCategory
		let items: [SourceItem]

		var id: String {
			category.id
		}
	}

	/// A feed that could not be added, and why.
	struct Failure: Identifiable, Hashable, Sendable {
		let sourceName: String
		let feedTitle: String
		let feedURL: String
		/// A sentence for the user, such as "No feed was found at this address."
		let reason: String

		var id: String {
			feedURL
		}
	}

	/// Filters by source name and domain, in the chosen category (every
	/// category with All). Empty shows everything.
	var searchText = ""
	/// The chosen category chip; nil is All.
	var categoryFilter: SourceCatalogCategory?
	var sideFilter: SourceSideFilter = .all
	var textLevelFilter: SourceTextLevelFilter = .any
	/// An ISO 3166 code such as "GB"; nil shows every country.
	var countryFilter: String?

	/// The selected feeds' URLs, as the catalog lists them.
	private(set) var selectedFeedURLs = Set<String>()

	/// Every catalog source, with its lean and whether it is followed.
	private(set) var items = [SourceItem]()

	/// True from the start of `subscribe()` until it returns.
	private(set) var isSubscribing = false
	/// Feeds finished (added, already followed, or failed) in the current or last run.
	private(set) var completedCount = 0
	/// Feeds in the current or last run.
	private(set) var totalCount = 0
	/// Feeds added, or found already followed, in the last run.
	private(set) var subscribedCount = 0
	/// Feeds that could not be added in the last run.
	private(set) var failures = [Failure]()
	/// True when the last run was cancelled before every feed was tried.
	private(set) var wasCancelled = false

	@ObservationIgnored private let catalog: SourceCatalog
	@ObservationIgnored private let suggestions: SourceLeanSuggestions?
	@ObservationIgnored private let followsAccounts: Bool
	@ObservationIgnored private var existing: SourceExistingSubscriptions
	@ObservationIgnored private var isUpdateScheduled = false

	/// How many feeds are added at once.
	static let maximumConcurrentSubscriptions = 3

	/// The model for the app: the bundled catalog and lean table, and the
	/// active accounts' feeds, followed as they change.
	convenience init() {
		self.init(catalog: .bundled, suggestions: SourceLeanSuggestions.bundled(), existing: nil)
	}

	/// - Parameter existing: The feeds already followed. Nil reads them from
	///   the active accounts and follows changes; tests pass a fixed value.
	init(catalog: SourceCatalog, suggestions: SourceLeanSuggestions?, existing: SourceExistingSubscriptions?) {
		self.catalog = catalog
		self.suggestions = suggestions
		self.followsAccounts = existing == nil
		self.existing = existing ?? .current()
		self.items = makeItems()
		if followsAccounts {
			NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .ChildrenDidChange, object: nil)
			NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidAddAccount, object: nil)
			NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
			NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .AccountStateDidChange, object: nil)
			NotificationCenter.default.addObserver(self, selector: #selector(handleFeedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		}
	}

	// MARK: - Browsing

	/// The categories in their fixed order, each with its sources sorted by
	/// name, after `categoryFilter`, `sideFilter`, `textLevelFilter`,
	/// `searchText` and `countryFilter`, which all combine. Empty categories
	/// are left out. Filters only change what is shown, never the selection.
	var categories: [CategorySection] {
		let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
		var sections = [CategorySection]()
		for category in SourceCatalogCategory.allCases where categoryFilter == nil || categoryFilter == category {
			let matching = items.filter { item in
				item.source.category == category && sideFilter.matches(item.suggestedLean) && textLevelFilter.matches(item.textLevel) && matchesCountry(item) && matches(item, query: query)
			}
			if !matching.isEmpty {
				sections.append(CategorySection(category: category, items: matching))
			}
		}
		return sections
	}

	/// True when a category other than All, a side, a text level or search text is chosen.
	var hasActiveFilters: Bool {
		categoryFilter != nil || sideFilter != .all || textLevelFilter != .any || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	/// Back to All, All Sides, Any Length and no search. The selection is kept.
	func clearFilters() {
		categoryFilter = nil
		sideFilter = .all
		textLevelFilter = .any
		searchText = ""
	}

	/// The countries in the catalog, as ISO codes, sorted. For a country filter.
	var countries: [String] {
		Array(Set(items.map { $0.source.country })).sorted()
	}

	func item(withID sourceID: String) -> SourceItem? {
		items.first { $0.id == sourceID }
	}

	// MARK: - Selection

	/// The number of feeds selected: what "Subscribe to %d Sources" counts.
	var selectedCount: Int {
		selectedFeedURLs.count
	}

	/// The number of sources with at least one feed selected.
	var selectedSourceCount: Int {
		items.filter { isSelected($0) }.count
	}

	/// True when any of the source's feeds is selected.
	func isSelected(_ item: SourceItem) -> Bool {
		item.source.feeds.contains { selectedFeedURLs.contains($0.url) }
	}

	func isSelected(_ feed: SourceCatalogFeed) -> Bool {
		selectedFeedURLs.contains(feed.url)
	}

	/// Selecting a source selects its default feed; deselecting it deselects
	/// all of its feeds. Followed sources cannot be selected.
	func setSelected(_ selected: Bool, for item: SourceItem) {
		guard !isSubscribing else {
			return
		}
		if selected {
			guard !item.isAlreadySubscribed, let defaultFeed = item.defaultFeed, !isSelected(item) else {
				return
			}
			selectedFeedURLs.insert(defaultFeed.url)
		} else {
			selectedFeedURLs.subtract(item.source.feeds.map { $0.url })
		}
	}

	func toggleSelection(of item: SourceItem) {
		setSelected(!isSelected(item), for: item)
	}

	/// Adds or removes one of a source's feeds, default or not.
	func setSelected(_ selected: Bool, feed: SourceCatalogFeed, of item: SourceItem) {
		guard !isSubscribing, item.source.feeds.contains(feed) else {
			return
		}
		if selected {
			guard !item.isAlreadySubscribed else {
				return
			}
			selectedFeedURLs.insert(feed.url)
		} else {
			selectedFeedURLs.remove(feed.url)
		}
	}

	func toggleSelection(of feed: SourceCatalogFeed, of item: SourceItem) {
		setSelected(!isSelected(feed), feed: feed, of: item)
	}

	func clearSelection() {
		guard !isSubscribing else {
			return
		}
		selectedFeedURLs.removeAll()
	}

	// MARK: - Coverage

	/// The feeds Coverage Gaps would count if the selection were subscribed:
	/// the feeds already followed with their labels, plus each selected feed
	/// with its source's suggested lean. Counts by position and by side.
	var coverageOfSelection: CoverageGapFeedMix {
		var labels = existing.leanLabelsBySourceID
		var sourceIDs = existing.sourceIDs
		for item in items {
			for feed in item.source.feeds where selectedFeedURLs.contains(feed.url) {
				sourceIDs.insert(feed.url)
				if labels[feed.url] == nil, let lean = item.suggestedLean {
					labels[feed.url] = LeanLabel(axisID: LeanScalePosition.axisID, positionID: lean.positionID)
				}
			}
		}
		return CoverageGapFeedMix(axis: .political5, labels: labels, sourceIDs: sourceIDs)
	}

	/// The number of feeds at `position` in `coverageOfSelection`.
	func coverageCount(at position: LeanScalePosition) -> Int {
		coverageOfSelection.count(forPositionID: position.positionID)
	}

	/// True when the selection plus the feeds already followed would unlock
	/// Coverage Gaps, by the same rule Coverage Gaps uses (CoverageGapUnlockRule).
	var meetsCoverageGapMinimum: Bool {
		coverageOfSelection.isUnlocked
	}

	/// The distinct sources selected or already followed. Sources, not
	/// feeds: two feeds of one outlet count once. A followed feed that is not
	/// in the catalog counts as one source.
	var readinessSourceCount: Int {
		var keys = existing.sourceKeys(in: catalog)
		for item in items where isSelected(item) {
			keys.insert(SourceSelectionReadiness.catalogSourceKey(item.id))
		}
		return keys.count
	}

	/// What the selection plus the feeds already followed is enough for: the status symbol.
	var readiness: SourceSelectionReadiness {
		SourceSelectionReadiness(sourceCount: readinessSourceCount, meetsCoverageGapMinimum: meetsCoverageGapMinimum)
	}

	/// The one line under the balance strip, and the status symbol's accessibility label.
	var statusText: String {
		let mix = coverageOfSelection
		let sourceCount = readinessSourceCount
		return SourceCatalogStrings.statusText(readiness: SourceSelectionReadiness(sourceCount: sourceCount, meetsCoverageGapMinimum: mix.isUnlocked), sourceCount: sourceCount, mix: mix)
	}

	// MARK: - Subscribing

	/// Subscribes to every selected feed in the account Add Feed would use,
	/// at its top level (or its first folder, when the account allows no
	/// feeds at the top level), a few at a time. Publishes `completedCount`
	/// and `totalCount` as it goes. A feed that is already followed counts as
	/// subscribed. Feeds that were added leave the selection; feeds that
	/// failed stay selected and are listed in `failures`. Cancelling the
	/// calling task stops new feeds from starting; feeds already started
	/// finish. Never presents an alert.
	func subscribe() async {
		guard !isSubscribing else {
			return
		}
		let requests = subscriptionRequests()
		guard !requests.isEmpty else {
			return
		}

		isSubscribing = true
		completedCount = 0
		totalCount = requests.count
		subscribedCount = 0
		failures = []
		wasCancelled = false
		defer {
			isSubscribing = false
		}

		guard let accountID = AddFeedDefaultContainer.defaultContainer?.account?.accountID else {
			failures = requests.map { Failure(sourceName: $0.sourceName, feedTitle: $0.feedTitle, feedURL: $0.feedURL, reason: SourceCatalogStrings.failureNoAccount) }
			completedCount = requests.count
			return
		}

		// A few at a time, as plain tasks on the main actor: each batch finishes before the next starts.
		var pending = requests[...]
		while !pending.isEmpty {
			if Task.isCancelled {
				wasCancelled = true
				break
			}
			let batch = Array(pending.prefix(Self.maximumConcurrentSubscriptions))
			pending = pending.dropFirst(batch.count)
			var tasks = [Task<SubscriptionResult, Never>]()
			for request in batch {
				let task = Task { @MainActor in
					await SourceSelectionModel.subscribe(to: request, accountID: accountID)
				}
				tasks.append(task)
			}
			for task in tasks {
				let result = await task.value
				record(result)
			}
		}

		refreshItems()
	}

	// MARK: - Notifications

	@objc func handleFeedsDidChange(_ notification: Notification) {
		scheduleUpdate()
	}

	@objc func handleFeedSettingDidChange(_ notification: Notification) {
		guard let key = notification.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey, key == .homePageURL || key == .leanLabel else {
			return
		}
		scheduleUpdate()
	}
}

// MARK: - Private

private extension SourceSelectionModel {

	/// One feed to subscribe to.
	struct SubscriptionRequest: Sendable {
		let sourceName: String
		let feedTitle: String
		let feedURL: String
		/// The name given to the new feed.
		let feedName: String
	}

	enum SubscriptionOutcome: Sendable {
		case added
		case alreadySubscribed
		case failed(reason: String)
	}

	struct SubscriptionResult: Sendable {
		let request: SubscriptionRequest
		let outcome: SubscriptionOutcome
	}

	func makeItems() -> [SourceItem] {
		catalog.sources.map { source in
			SourceItem(source: source, suggestedLean: suggestedLean(for: source), isAlreadySubscribed: existing.isSubscribed(to: source))
		}
	}

	func suggestedLean(for source: SourceCatalogSource) -> LeanScalePosition? {
		guard let suggestions, suggestions.axisID == LeanScalePosition.axisID else {
			return nil
		}
		guard let entry = suggestions.entry(forHost: source.domain) ?? suggestions.entry(forURLString: source.homePageURL) else {
			return nil
		}
		return LeanScalePosition(positionID: entry.position)
	}

	/// Reads the followed feeds again, and drops followed sources from the selection.
	func refreshItems() {
		if followsAccounts {
			existing = .current()
		}
		items = makeItems()
		for item in items where item.isAlreadySubscribed && !isSubscribing {
			selectedFeedURLs.subtract(item.source.feeds.map { $0.url })
		}
	}

	/// Adding many feeds changes the accounts many times; they become one update.
	func scheduleUpdate() {
		guard !isUpdateScheduled else {
			return
		}
		isUpdateScheduled = true
		Task { @MainActor in
			self.isUpdateScheduled = false
			self.refreshItems()
		}
	}

	func matchesCountry(_ item: SourceItem) -> Bool {
		guard let countryFilter else {
			return true
		}
		return item.source.country.caseInsensitiveCompare(countryFilter) == .orderedSame
	}

	func matches(_ item: SourceItem, query: String) -> Bool {
		guard !query.isEmpty else {
			return true
		}
		return item.source.name.localizedStandardContains(query) || item.source.domain.localizedStandardContains(query)
	}

	/// The selected feeds, in catalog order.
	func subscriptionRequests() -> [SubscriptionRequest] {
		var requests = [SubscriptionRequest]()
		for item in items where !item.isAlreadySubscribed {
			for feed in item.source.feeds where selectedFeedURLs.contains(feed.url) {
				let feedName = feed.isDefault ? item.source.name : SourceCatalogStrings.feedName(sourceName: item.source.name, feedTitle: feed.title)
				requests.append(SubscriptionRequest(sourceName: item.source.name, feedTitle: feed.title, feedURL: feed.url, feedName: feedName))
			}
		}
		return requests
	}

	func record(_ result: SubscriptionResult) {
		completedCount += 1
		switch result.outcome {
		case .added, .alreadySubscribed:
			subscribedCount += 1
			selectedFeedURLs.remove(result.request.feedURL)
		case .failed(let reason):
			failures.append(Failure(sourceName: result.request.sourceName, feedTitle: result.request.feedTitle, feedURL: result.request.feedURL, reason: reason))
		}
	}

	/// Adds one feed with the same call Add Feed uses. The lean suggestion is
	/// then applied by StoryCoordinator, which watches for added feeds, exactly
	/// as for a feed added by hand.
	static func subscribe(to request: SubscriptionRequest, accountID: String) async -> SubscriptionResult {
		guard let account = AccountManager.shared.existingAccount(accountID: accountID), let container = AddFeedDefaultContainer.substituteContainerIfNeeded(account: account) else {
			return SubscriptionResult(request: request, outcome: .failed(reason: SourceCatalogStrings.failureNoAccount))
		}
		if account.hasFeed(withURL: request.feedURL) {
			return SubscriptionResult(request: request, outcome: .alreadySubscribed)
		}
		let createOutcome = await withCheckedContinuation { (continuation: CheckedContinuation<SubscriptionOutcome, Never>) in
			account.createFeed(url: request.feedURL, name: request.feedName, container: container, validateFeed: true) { result in
				switch result {
				case .success:
					continuation.resume(returning: .added)
				case .failure(let error):
					continuation.resume(returning: Self.outcome(for: error))
				}
			}
		}
		return SubscriptionResult(request: request, outcome: createOutcome)
	}

	static func outcome(for error: Error) -> SubscriptionOutcome {
		switch error {
		case AccountError.createErrorAlreadySubscribed:
			.alreadySubscribed
		case AccountError.createErrorNotFound:
			.failed(reason: SourceCatalogStrings.failureNoFeedFound)
		default:
			.failed(reason: error.localizedDescription)
		}
	}
}
