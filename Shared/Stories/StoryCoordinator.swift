//
//  StoryCoordinator.swift
//  Wireloom
//
//  Feeds downloaded articles to the story pipeline and answers questions
//  about stories on the main actor. Clustering itself runs in
//  StoriesDatabase's StoryProcessor actor, off the main actor.
//

import Foundation
import os
import RSCore
import Articles
import Account
import StoryKit
import StoriesDatabase

extension Notification.Name {
	/// Posted on the main actor when stories, or the lean labels their
	/// coverage depends on, change.
	static let StoriesDidChange = Notification.Name("StoriesDidChange")
}

/// Whether Coverage Gaps has enough labelled feeds to compare
/// (Technotes/CoverageGapsDesign.md 4.1), with the feed mix either way.
enum CoverageGapsAccess: Sendable, Hashable {
	case unlocked(CoverageGapFeedMix)
	case locked(CoverageGapFeedMix)

	var isUnlocked: Bool {
		if case .unlocked = self {
			return true
		}
		return false
	}

	var feedMix: CoverageGapFeedMix {
		switch self {
		case .unlocked(let mix), .locked(let mix):
			mix
		}
	}
}

/// Counts for the Debug menu.
struct StoryCounts: Sendable, Hashable {
	let storyCount: Int
	let multiSourceStoryCount: Int
	let coverageGapCount: Int
	let articleCount: Int
	let labelledSourceCount: Int
}

@MainActor final class StoryCoordinator {

	static let shared = StoryCoordinator()

	/// The axis coverage is measured on.
	let axis = LeanAxis.political5
	/// The coverage gap rule, from `StorySettings.coverageGapConfiguration`.
	private(set) var coverageGapDetector = CoverageGapDetector()

	/// Every story the pipeline knows about, newest activity first.
	private(set) var snapshot = StoriesSnapshot.empty

	/// Goes up whenever stories, labels or the coverage gap rule change, so
	/// callers can tell whether what they cached is still current.
	private(set) var revision = 0

	private var isActive = false
	private var isStarting = false
	private var activeFlushCount = 0
	private var needsProcessorRestart = false
	private var processor: StoryProcessor?
	private let suggestions = SourceLeanSuggestions.bundled()
	private var pendingInputs = [ArticleKey: StoryArticleInput]()
	private var flushTask: Task<Void, Never>?
	private var isMaintenanceRunning = false
	private var lastMaintenanceDate: Date?
	private var cachedLabelsBySourceID: [String: LeanLabel]?
	private var cachedCoverageGapStories: (revision: Int, stories: [Story])?
	private var assessmentsByStoryID = [String: CoverageGapAssessment]()
	private var assessmentsRevision = -1
	private var cachedFeedMix: CoverageGapFeedMix?
	private var cachedActivityIndex: (snapshotVersion: Int, index: SourceActivityIndex)?
	/// Goes up whenever the snapshot is replaced; the activity index and topics follow it.
	private(set) var snapshotVersion = 0
	private var gapTransitionTask: Task<Void, Never>?
	private var scheduledGapTransition: Date?
	private var isStoriesDidChangePending = false
	/// True once the stored stories have been restored, so the snapshot is
	/// what was there before this launch (`StoryListVisits` seeds from it).
	private(set) var hasRestoredSnapshot = false

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StoryCoordinator")
	private static let databaseFileName = "Stories.sqlite3"
	private static let backfillMetadataKey = "backfillDate"
	/// Articles arrive feed by feed during a refresh; they are clustered in batches.
	private static let batchDelay = Duration.seconds(2)
	private static let maintenanceInterval: TimeInterval = 60 * 60
	private static let articleFetchChunkSize = 500
	/// The backfill clusters at most this many articles, the newest, so a
	/// first launch with a very large library stays bounded.
	private static let maximumBackfillCount = 20_000
	/// The backfill hands articles to the processor in batches this size,
	/// oldest first, so stories appear while it runs.
	private static let backfillBatchSize = 2_000
	/// While fetching many articles, the articles databases' caches are
	/// emptied after this many articles (backfill) or chunks (maintenance).
	private static let backfillCachedArticleLimit = 5_000
	private static let cacheEmptyingChunkInterval = 10

	// MARK: - Starting

	func start() {
		guard !isActive else {
			assertionFailure("start called when already active")
			return
		}
		isActive = true
		coverageGapDetector = CoverageGapDetector(configuration: StorySettings.coverageGapConfiguration)

		// Unit tests host the app; keep the pipeline and its database out of them.
		guard !Platform.isRunningUnitTests else {
			return
		}

		let databasePath = AppConfig.dataFolder.appendingPathComponent(Self.databaseFileName).path
		let processor = makeProcessor(database: StoriesDatabase(databasePath: databasePath))
		self.processor = processor
		Self.logger.info("StoryCoordinator: starting with embedder \(StoryEmbedderChoice.current.rawValue, privacy: .public)")

		NotificationCenter.default.addObserver(self, selector: #selector(accountDidDownloadArticles(_:)), name: .AccountDidDownloadArticles, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountRefreshDidFinish(_:)), name: .AccountRefreshDidFinish, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(feedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(childrenDidChange(_:)), name: .ChildrenDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountStateDidChange(_:)), name: .AccountStateDidChange, object: nil)

		suggestions?.applySuggestedLabels(to: allFeeds())
		TopicStore.shared.start()
		StoryOpenedState.shared.start()
		SavedStories.shared.start()
		StoryListVisits.shared.start()

		isStarting = true
		Task {
			let restored = await processor.start()
			self.update(restored)
			self.hasRestoredSnapshot = true
			await self.backfillIfNeeded(processor)
			self.isStarting = false
			await self.performMaintenance()
		}
	}

	// MARK: - Waiting

	/// True while downloaded articles are waiting to be grouped into stories,
	/// or are being grouped: until then, counts of Stories and Coverage Gaps
	/// do not include them.
	var isBusy: Bool {
		!pendingInputs.isEmpty || flushTask != nil || activeFlushCount > 0
	}

	/// True while stories are restored from the database or articles already
	/// downloaded are backfilled into them: what changes then is not news.
	var isRestoring: Bool {
		isStarting
	}

	/// Groups the waiting articles now, without the usual batching delay, and
	/// returns once nothing is waiting or being grouped. Returns early when
	/// the calling task is cancelled.
	func waitUntilIdle() async {
		// The batching task sleeps first; cancelling it makes it group at once.
		flushTask?.cancel()
		while isBusy && !Task.isCancelled {
			try? await Task.sleep(for: .milliseconds(100))
		}
	}

	// MARK: - Settings

	/// Call when `StorySettings.clusteringWindow` changes. Recent articles are
	/// regrouped with the new window as soon as the pipeline is idle.
	func clusteringWindowDidChange() {
		needsProcessorRestart = true
		restartProcessorIfIdle()
		// The window is also the coverage gap rule's observation window.
		coverageGapSettingsDidChange()
	}

	/// Call when Coverage Gap Sensitivity or Include Closed Gaps changes.
	func coverageGapSettingsDidChange() {
		coverageGapDetector = CoverageGapDetector(configuration: StorySettings.coverageGapConfiguration)
		postStoriesDidChange()
	}

	// MARK: - Stories

	func story(for article: Article) -> Story? {
		snapshot.story(containing: ArticleKey(accountID: article.accountID, articleID: article.articleID))
	}

	func story(withID storyID: String) -> Story? {
		snapshot.story(withID: storyID)
	}

	/// The stories database, once the pipeline has started. Story summaries
	/// are cached in it.
	var storiesDatabase: StoriesDatabase? {
		processor?.database
	}

	/// Stories that ended before this are kept only while saved.
	var retentionCutoff: Date {
		Date().addingTimeInterval(-StoryProcessor.defaultRetention)
	}

	/// Call when the saved stories change: they are kept whatever their age.
	func savedStoryIDsDidChange() {
		guard let processor else {
			return
		}
		let savedStoryIDs = SavedStories.shared.savedStoryIDs
		Task {
			await processor.setRetainedStoryIDs(savedStoryIDs)
		}
	}

	/// Stories with articles from at least two sources, newest activity first.
	var multiSourceStories: [Story] {
		snapshot.multiSourceStories
	}

	/// The stories Coverage Gaps lists: multi-source stories with an open
	/// gap at a listed strength, or one that closed within a day when
	/// Include Closed Gaps is on. Empty while Coverage Gaps is locked, so its
	/// unread count, and a badge set to it, are 0. Kept until `revision`
	/// changes, since the smart feeds ask several times per refresh.
	var coverageGapStories: [Story] {
		if let cachedCoverageGapStories, cachedCoverageGapStories.revision == revision {
			return cachedCoverageGapStories.stories
		}
		var stories = [Story]()
		var nextTransition: Date?
		if coverageGapsAccess.isUnlocked {
			for story in snapshot.multiSourceStories {
				let storyAssessment = assessment(for: story)
				if storyAssessment.gap != nil {
					stories.append(story)
				}
				if let transition = gapTransitionDate(of: storyAssessment), transition < (nextTransition ?? .distantFuture) {
					nextTransition = transition
				}
			}
		}
		scheduleGapTransition(at: nextTransition)
		cachedCoverageGapStories = (revision: revision, stories: stories)
		return stories
	}

	// MARK: - Coverage

	/// How the story's sources are spread across the axis, under the feeds' current labels.
	func coverage(for story: Story) -> CoverageDistribution {
		story.coverage(on: axis, labels: leanLabelsBySourceID())
	}

	/// Whether Coverage Gaps is unlocked, with the user's feed mix
	/// (design 4.1). Follows feeds, labels and accounts through `revision`.
	var coverageGapsAccess: CoverageGapsAccess {
		let mix = feedMix
		return mix.isUnlocked ? .unlocked(mix) : .locked(mix)
	}

	/// The feeds the user follows by side, counted by source; suggested labels count.
	var feedMix: CoverageGapFeedMix {
		if let cachedFeedMix {
			return cachedFeedMix
		}
		let sourceIDs = Set(allFeeds().map { Self.sourceID(for: $0) })
		let mix = CoverageGapFeedMix(axis: axis, labels: leanLabelsBySourceID(), sourceIDs: sourceIDs)
		cachedFeedMix = mix
		return mix
	}

	/// The coverage gap rule's full assessment of `story`, whether or not
	/// Coverage Gaps is locked. Kept until `revision` changes.
	func assessment(for story: Story) -> CoverageGapAssessment {
		if assessmentsRevision != revision {
			assessmentsByStoryID.removeAll(keepingCapacity: true)
			assessmentsRevision = revision
		}
		if let cached = assessmentsByStoryID[story.id] {
			return cached
		}
		let storyAssessment = coverageGapDetector.assess(story: story, axis: axis, labels: leanLabelsBySourceID(), activity: activityIndex, now: Date())
		assessmentsByStoryID[story.id] = storyAssessment
		return storyAssessment
	}

	/// The story's listed coverage gap, open or closed; nil when it has none,
	/// or while Coverage Gaps is locked.
	func coverageGap(for story: Story) -> CoverageGap? {
		guard story.sourceCount > 1, coverageGapsAccess.isUnlocked else {
			return nil
		}
		return assessment(for: story).gap
	}

	/// True when the story has a listed gap; false everywhere while locked.
	func isCoverageGap(_ story: Story) -> Bool {
		coverageGap(for: story) != nil
	}

	/// True when the story has an open listed gap: what a badge, the row
	/// context menu item and the Mac menu item need. Closed gaps get no badge.
	func hasOpenCoverageGap(_ story: Story) -> Bool {
		guard let gap = coverageGap(for: story) else {
			return false
		}
		return !gap.isClosed
	}

	/// When each source published, from every story the pipeline keeps.
	var activityIndex: SourceActivityIndex {
		if let cachedActivityIndex, cachedActivityIndex.snapshotVersion == snapshotVersion {
			return cachedActivityIndex.index
		}
		let index = SourceActivityIndex(stories: snapshot.stories)
		cachedActivityIndex = (snapshotVersion: snapshotVersion, index: index)
		return index
	}

	/// A source's most recent article the pipeline knows of (30 days), or nil.
	func latestArticleDate(forSourceID sourceID: String) -> Date? {
		activityIndex.latestDate(of: sourceID, onOrBefore: Date())
	}

	/// Every source's lean label, by source ID, for the sources the user follows.
	var leanLabels: [String: LeanLabel] {
		leanLabelsBySourceID()
	}

	/// The lean label for a story member's `feedID` (its source ID).
	func leanLabel(forSourceID sourceID: String) -> LeanLabel? {
		leanLabelsBySourceID()[sourceID]
	}

	/// The source ID StoryKit sees for a feed: its URL. A feed subscribed in
	/// two accounts is one source, so it is never compared with itself.
	static func sourceID(for feed: Feed) -> String {
		feed.url
	}

	// MARK: - Debug

	func counts() -> StoryCounts {
		let labels = leanLabelsBySourceID()
		let multiSourceStories = snapshot.multiSourceStories
		let coverageGapCount = coverageGapStories.count
		let labelledSourceCount = labels.values.count(where: { axis.contains($0) })
		return StoryCounts(storyCount: snapshot.stories.count, multiSourceStoryCount: multiSourceStories.count, coverageGapCount: coverageGapCount, articleCount: snapshot.articleCount, labelledSourceCount: labelledSourceCount)
	}

	// MARK: - Notifications

	@objc func accountDidDownloadArticles(_ note: Notification) {
		guard let account = note.object as? Account else {
			return
		}
		var articles = Set<Article>()
		if let newArticles = note.userInfo?[Account.UserInfoKey.newArticles] as? Set<Article> {
			articles.formUnion(newArticles)
		}
		// Updated articles are usually already in a story, and are then
		// ignored, but an update can bring an article into the window.
		if let updatedArticles = note.userInfo?[Account.UserInfoKey.updatedArticles] as? Set<Article> {
			articles.formUnion(updatedArticles)
		}
		enqueue(articles, account: account)
	}

	@objc func accountRefreshDidFinish(_ note: Notification) {
		if let lastMaintenanceDate, Date().timeIntervalSince(lastMaintenanceDate) < Self.maintenanceInterval {
			return
		}
		Task {
			await self.performMaintenance()
		}
	}

	@objc func feedSettingDidChange(_ note: Notification) {
		guard let feed = note.object as? Feed, let key = note.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey else {
			return
		}
		switch key {
		case .leanLabel:
			labelsDidChange()
		case .homePageURL:
			// The home page usually arrives with the first refresh, and names
			// the outlet better than the feed URL does.
			suggestions?.applySuggestedLabels(to: [feed])
		default:
			break
		}
	}

	@objc func childrenDidChange(_ note: Notification) {
		// Feeds were added or removed.
		suggestions?.applySuggestedLabels(to: allFeeds())
		labelsDidChange()
	}

	@objc func accountStateDidChange(_ note: Notification) {
		// An account turned on or off changes the feeds Coverage Gaps counts.
		labelsDidChange()
	}

	@objc func accountsDidChange(_ note: Notification) {
		labelsDidChange()
		// A deleted account's articles leave their stories.
		Task {
			await self.performMaintenance()
		}
	}
}

// MARK: - Private

private extension StoryCoordinator {

	func allFeeds() -> Set<Feed> {
		var feeds = Set<Feed>()
		for account in AccountManager.shared.activeAccounts {
			feeds.formUnion(account.flattenedFeeds())
		}
		return feeds
	}

	func input(for article: Article, account: Account) -> StoryArticleInput? {
		guard let feed = account.existingFeed(withFeedID: article.feedID) else {
			return nil
		}
		return StoryArticleInput(article: article, sourceID: Self.sourceID(for: feed))
	}

	/// A processor with the current embedder and the clustering window from settings.
	func makeProcessor(database: StoriesDatabase) -> StoryProcessor {
		let embedderChoice = StoryEmbedderChoice.current
		var configuration = embedderChoice.configuration
		configuration.window = StorySettings.clusteringWindow.timeInterval
		return StoryProcessor(database: database, configuration: configuration, embedder: embedderChoice.makeEmbedder(), retainedStoryIDs: SavedStories.shared.savedStoryIDs)
	}

	/// Replaces the processor with one that uses the current settings, once
	/// nothing is using the old one. The stories database is kept: the new
	/// processor restores from it, and sorts stories into active and archived
	/// by the new window.
	func restartProcessorIfIdle() {
		guard needsProcessorRestart, let currentProcessor = processor, !isStarting, activeFlushCount == 0, !isMaintenanceRunning else {
			return
		}
		needsProcessorRestart = false

		let newProcessor = makeProcessor(database: currentProcessor.database)
		let isWindowLonger = newProcessor.configuration.window > currentProcessor.configuration.window
		processor = newProcessor
		Self.logger.info("StoryCoordinator: restarting with a window of \(newProcessor.configuration.window, privacy: .public) seconds")

		isStarting = true
		Task {
			let restored = await newProcessor.start()
			self.update(restored)
			if isWindowLonger {
				// Articles that were too old for the previous window can join stories now.
				await self.backfill(newProcessor)
			}
			self.isStarting = false
			await self.performMaintenance()
		}
	}

	func windowStart(now: Date = Date()) -> Date? {
		guard let processor else {
			return nil
		}
		return now.addingTimeInterval(-processor.configuration.window)
	}

	// MARK: Clustering

	func enqueue(_ articles: Set<Article>, account: Account) {
		guard let earliestDate = windowStart(), !articles.isEmpty else {
			return
		}
		for article in articles where article.logicalDatePublished >= earliestDate {
			if let articleInput = input(for: article, account: account) {
				pendingInputs[ArticleKey(accountID: article.accountID, articleID: article.articleID)] = articleInput
			}
		}
		scheduleFlush()
	}

	func scheduleFlush() {
		guard flushTask == nil, !pendingInputs.isEmpty else {
			return
		}
		flushTask = Task {
			try? await Task.sleep(for: Self.batchDelay)
			await self.flush()
		}
	}

	func flush() async {
		flushTask = nil
		guard let processor, !pendingInputs.isEmpty else {
			return
		}
		let inputs = Array(pendingInputs.values)
		pendingInputs.removeAll()

		activeFlushCount += 1
		let now = Date()
		let members = await StoryMemberFactory.members(for: inputs, now: now)
		let updated = await processor.add(members, now: now)
		update(updated)
		activeFlushCount -= 1
		restartProcessorIfIdle()
	}

	/// On the first launch with stories, clusters the articles already
	/// downloaded that are inside the window, so stories appear without
	/// waiting for new articles.
	func backfillIfNeeded(_ processor: StoryProcessor) async {
		guard await processor.database.metadataString(forKey: Self.backfillMetadataKey) == nil else {
			return
		}
		await backfill(processor)
	}

	/// Clusters the downloaded articles that are inside the window. Articles
	/// already in a story are ignored by the processor.
	func backfill(_ processor: StoryProcessor) async {
		let now = Date()
		let windowStart = now.addingTimeInterval(-processor.configuration.window)

		// Each feed's articles are converted as soon as they are fetched, so
		// only the short members are kept, not every article's full text. The
		// articles databases cache every article fetched, so that cache is
		// emptied as the backfill goes.
		var members = [StoryMember]()
		var articlesFetchedSinceCachesEmptied = 0
		for account in AccountManager.shared.activeAccounts {
			for feed in account.flattenedFeeds() {
				let sourceID = Self.sourceID(for: feed)
				let articles = await account.fetchArticlesAsync(.feed(feed))
				articlesFetchedSinceCachesEmptied += articles.count
				if articlesFetchedSinceCachesEmptied >= Self.backfillCachedArticleLimit {
					AccountManager.shared.emptyCaches()
					articlesFetchedSinceCachesEmptied = 0
				}
				let inputs = articles.filter { $0.logicalDatePublished >= windowStart }.map { StoryArticleInput(article: $0, sourceID: sourceID) }
				guard !inputs.isEmpty else {
					continue
				}
				let feedMembers = await StoryMemberFactory.members(for: inputs, now: now)
				members.append(contentsOf: feedMembers)
			}
		}
		AccountManager.shared.emptyCaches()

		members.sort { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date < rhs.date
			}
			return lhs.id < rhs.id
		}
		if members.count > Self.maximumBackfillCount {
			members = Array(members.suffix(Self.maximumBackfillCount))
		}
		Self.logger.info("StoryCoordinator: backfilling \(members.count, privacy: .public) articles")

		for batch in members.chunked(into: Self.backfillBatchSize) {
			let updated = await processor.add(batch, now: now)
			update(updated)
		}
		await processor.database.setMetadataString(now.ISO8601Format(), forKey: Self.backfillMetadataKey)
	}

	// MARK: Maintenance

	/// Removes deleted articles from their stories, then archives stories
	/// that can no longer grow and deletes expired ones.
	func performMaintenance() async {
		guard let processor, !isMaintenanceRunning else {
			return
		}
		isMaintenanceRunning = true
		lastMaintenanceDate = Date()

		let missingArticleKeys = await articleKeysNoLongerAvailable(processor)
		if !missingArticleKeys.isEmpty {
			Self.logger.info("StoryCoordinator: removing \(missingArticleKeys.count, privacy: .public) articles that are gone")
			let updated = await processor.removeArticles(missingArticleKeys)
			update(updated)
		}
		let pruned = await processor.prune()
		update(pruned)

		// Article summaries go with their articles, which may be in no story.
		let summarizedArticleKeys = await processor.database.fetchArticleSummaryKeys()
		let missingSummaryKeys = await articleKeysNoLongerAvailable(among: summarizedArticleKeys)
		await processor.database.deleteArticleSummaries(missingSummaryKeys)

		isMaintenanceRunning = false
		restartProcessorIfIdle()
	}

	/// Tracked articles that were deleted, whose feed is no longer
	/// subscribed, or whose account is gone.
	func articleKeysNoLongerAvailable(_ processor: StoryProcessor) async -> Set<ArticleKey> {
		let trackedArticleKeys = await processor.trackedArticleKeys()
		return await articleKeysNoLongerAvailable(among: trackedArticleKeys)
	}

	/// Those of `trackedArticleKeys` whose article was deleted, whose feed is
	/// no longer subscribed, or whose account is gone.
	func articleKeysNoLongerAvailable(among trackedArticleKeys: Set<ArticleKey>) async -> Set<ArticleKey> {
		var articleIDsByAccountID = [String: Set<String>]()
		for articleKey in trackedArticleKeys {
			articleIDsByAccountID[articleKey.accountID, default: []].insert(articleKey.articleID)
		}

		var missingArticleKeys = Set<ArticleKey>()
		for (accountID, articleIDs) in articleIDsByAccountID {
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				for articleID in articleIDs {
					missingArticleKeys.insert(ArticleKey(accountID: accountID, articleID: articleID))
				}
				continue
			}

			var availableArticleIDs = Set<String>()
			for (chunkIndex, chunk) in Array(articleIDs).chunked(into: Self.articleFetchChunkSize).enumerated() {
				let articles = await account.fetchArticlesAsync(.articleIDs(Set(chunk)))
				for article in articles where account.existingFeed(withFeedID: article.feedID) != nil {
					availableArticleIDs.insert(article.articleID)
				}
				// The articles databases cache every article fetched, with its
				// full text, and this fetches every tracked article.
				if (chunkIndex + 1).isMultiple(of: Self.cacheEmptyingChunkInterval) {
					AccountManager.shared.emptyCaches()
				}
			}

			// Finding none of an account's articles while it still has feeds
			// is more likely a failed fetch than a mass deletion; try next time.
			if availableArticleIDs.isEmpty && !account.flattenedFeeds().isEmpty {
				continue
			}
			for articleID in articleIDs where !availableArticleIDs.contains(articleID) {
				missingArticleKeys.insert(ArticleKey(accountID: accountID, articleID: articleID))
			}
		}
		if !trackedArticleKeys.isEmpty {
			AccountManager.shared.emptyCaches()
		}
		return missingArticleKeys
	}

	// MARK: Snapshot and labels

	func update(_ newSnapshot: StoriesSnapshot) {
		snapshot = newSnapshot
		snapshotVersion += 1
		postStoriesDidChange()
	}

	func labelsDidChange() {
		cachedLabelsBySourceID = nil
		cachedFeedMix = nil
		postStoriesDidChange()
	}

	/// When an assessment will change with time alone: the hold ending, or a
	/// closed gap's day running out.
	func gapTransitionDate(of storyAssessment: CoverageGapAssessment) -> Date? {
		switch storyAssessment.outcome {
		case .tooEarly(let until):
			return until
		case .gap(let gap):
			guard gap.isClosed, let closedAt = gap.closedAt else {
				return nil
			}
			return closedAt.addingTimeInterval(coverageGapDetector.configuration.closedGapRetention)
		case .tooFewLabelledSources, .noTestableSide, .noGap:
			return nil
		}
	}

	/// Posts a change when an assessment next changes with time alone, so
	/// Coverage Gaps and its count follow the hold and the closed-gap day.
	func scheduleGapTransition(at date: Date?) {
		guard date != scheduledGapTransition else {
			return
		}
		gapTransitionTask?.cancel()
		gapTransitionTask = nil
		scheduledGapTransition = date
		guard let date else {
			return
		}
		let delay = max(1.0, date.timeIntervalSinceNow + 1.0)
		gapTransitionTask = Task {
			try? await Task.sleep(for: .seconds(delay))
			guard !Task.isCancelled else {
				return
			}
			self.scheduledGapTransition = nil
			self.gapTransitionTask = nil
			self.postStoriesDidChange()
		}
	}

	/// Coalesces bursts, such as suggestions applied to every feed at launch, into one notification.
	func postStoriesDidChange() {
		revision += 1
		guard !isStoriesDidChangePending else {
			return
		}
		isStoriesDidChangePending = true
		Task {
			self.isStoriesDidChangePending = false
			// Saves follow merged stories, and new stories are dated, before anything reads the lists again.
			SavedStories.shared.storiesDidChange()
			StoryListVisits.shared.storiesDidChange()
			NotificationCenter.default.post(name: .StoriesDidChange, object: self)
		}
	}

	/// Each source's label. When a source is in several accounts with
	/// different labels, a label the user chose wins over a suggestion.
	func leanLabelsBySourceID() -> [String: LeanLabel] {
		if let cachedLabelsBySourceID {
			return cachedLabelsBySourceID
		}
		var labels = [String: LeanLabel]()
		var userChosenSourceIDs = Set<String>()
		for feed in allFeeds() {
			guard let feedLabel = feed.leanLabel else {
				continue
			}
			let sourceID = Self.sourceID(for: feed)
			if userChosenSourceIDs.contains(sourceID) {
				continue
			}
			labels[sourceID] = LeanLabel(axisID: feedLabel.axisID, positionID: feedLabel.positionID)
			if feedLabel.source == .user {
				userChosenSourceIDs.insert(sourceID)
			}
		}
		cachedLabelsBySourceID = labels
		return labels
	}
}
