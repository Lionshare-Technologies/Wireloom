//
//  TopicStore.swift
//  Wireloom
//
//  Topics on the main actor: the built-in catalog, the reader's own topics,
//  which topics the reader follows, and which topics each story and article
//  has. Matching runs off the main actor; see Technotes/Topics.md. Follows
//  and custom topics sync through iCloud key-value storage (TopicCloudStore)
//  while the iCloud account is added.
//

import Foundation
import Observation
import os
import RSCore
import Articles
import StoryKit
import StoriesDatabase
import Account

extension Notification.Name {
	/// Posted on the main actor when topic definitions or the followed set change.
	static let TopicsDidChange = Notification.Name("TopicsDidChange")
	/// Posted on the main actor when the topics of stories and articles have been worked out again.
	static let StoryTopicsDidChange = Notification.Name("StoryTopicsDidChange")
}

/// Why a custom topic cannot be saved.
enum TopicValidationError: LocalizedError, Sendable, Hashable {
	case emptyName
	case duplicateName
	case noKeywords

	var errorDescription: String? {
		switch self {
		case .emptyName:
			return NSLocalizedString("Give the topic a name.", comment: "Topic editor error: the name is empty")
		case .duplicateName:
			return NSLocalizedString("A topic with this name already exists.", comment: "Topic editor error: another topic has the same name")
		case .noKeywords:
			return NSLocalizedString("Add at least one keyword.", comment: "Topic editor error: the topic has no keywords")
		}
	}
}

@MainActor @Observable final class TopicStore {

	static let shared = TopicStore()

	static let maximumKeywordsPerTopic = 100

	/// Wireloom's topics, in name order. The reader cannot change them.
	private(set) var builtInTopics: [StoryKit.Topic]
	/// The reader's own topics, in name order.
	private(set) var customTopics: [StoryKit.Topic]
	/// IDs of followed topics this version knows. Follows of other IDs (a
	/// newer catalog, or a custom topic not synced yet) are kept but not here.
	private(set) var followedTopicIDs: Set<String>
	/// Goes up each time story and article topics have been worked out
	/// again, so views showing counts or topics can follow.
	private(set) var assignmentRevision = 0

	/// Built-in and custom topics, in name order.
	var allTopics: [StoryKit.Topic] {
		(builtInTopics + customTopics).sorted(by: Self.isOrderedByName)
	}

	/// The followed topics, in name order.
	var followedTopics: [StoryKit.Topic] {
		allTopics.filter { followedTopicIDs.contains($0.id) }
	}

	/// Topic IDs by story ID, for every story with a topic. The Stories list
	/// filter reads this; it never matches anything itself.
	var storyTopicIDsByStoryID: [String: Set<String>] {
		assignments.topicIDsByStoryID
	}

	@ObservationIgnored private var matcher: TopicMatcher
	@ObservationIgnored private var assignments = StoryTopicAssignments.empty
	@ObservationIgnored private var storyCountsByTopicID = [String: Int]()
	@ObservationIgnored private var assignedSnapshotVersion = -1
	@ObservationIgnored private var refreshTask: Task<Void, Never>?
	@ObservationIgnored private var needsAnotherRefresh = false
	/// Topics of articles in no story, by matcher fingerprint.
	@ObservationIgnored private var articleTopicIDsCache = [ArticleKey: Set<String>]()
	@ObservationIgnored private var articleTopicIDsCacheFingerprint = ""
	@ObservationIgnored private var isStarted = false
	/// The records behind `customTopics` and `followedTopicIDs`, as saved and synced.
	@ObservationIgnored private var userData: TopicUserData
	/// Set while topics sync: the app has an iCloud account and is not running unit tests.
	@ObservationIgnored private var cloudStore: TopicCloudStore?

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "TopicStore")
	private static let catalogResourceName = "TopicCatalog"
	/// Story changes arrive in bursts during a refresh; matching waits this long for more.
	private static let refreshDelay = Duration.milliseconds(500)
	private static let maximumCachedArticleCount = 2_000

	private init() {
		let catalog = Self.loadCatalog()
		let (userData, needsSave) = TopicUserDataFile.load()
		let builtInTopics = catalog.topics
		let customTopics = Self.sortedCustomTopics(in: userData.state)

		self.builtInTopics = builtInTopics
		self.customTopics = customTopics
		self.followedTopicIDs = Self.shownFollowedTopicIDs(in: userData.state, builtInTopics: builtInTopics, customTopics: customTopics)
		self.userData = userData
		self.matcher = TopicMatcher(topics: builtInTopics + customTopics)

		if needsSave {
			save()
		}
	}

	/// Starts following stories. Called once the story pipeline has started.
	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		NotificationCenter.default.addObserver(self, selector: #selector(storiesDidChange(_:)), name: .StoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(calendarDayDidChange(_:)), name: .NSCalendarDayChanged, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		updateCloudSync()
		scheduleRefresh()
	}

	// MARK: - Topics

	func topic(withID id: String) -> StoryKit.Topic? {
		builtInTopics.first { $0.id == id } ?? customTopics.first { $0.id == id }
	}

	func isFollowed(_ topic: StoryKit.Topic) -> Bool {
		followedTopicIDs.contains(topic.id)
	}

	func setFollowed(_ isFollowed: Bool, for topic: StoryKit.Topic) {
		guard isFollowed != followedTopicIDs.contains(topic.id) else {
			return
		}
		if isFollowed {
			guard self.topic(withID: topic.id) != nil else {
				return
			}
		}
		userData.state.setFollowed(isFollowed, topicID: topic.id, now: Date())
		localDataDidChange()
	}

	// MARK: - Custom Topics

	/// Checks a draft topic. `existing` is the topic being edited, whose own
	/// name does not count as a duplicate.
	func validate(name: String, keywords: [String], editing existing: StoryKit.Topic?) -> TopicValidationError? {
		let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedName.isEmpty else {
			return .emptyName
		}
		let isDuplicate = (builtInTopics + customTopics).contains { topic in
			topic.id != existing?.id && topic.name.compare(trimmedName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
		}
		guard !isDuplicate else {
			return .duplicateName
		}
		guard !StoryKit.Topic.cleanedKeywords(keywords).isEmpty else {
			return .noKeywords
		}
		return nil
	}

	/// Adds and follows a new topic. Keywords past `maximumKeywordsPerTopic`
	/// are dropped; `minimumMatches` is kept between 1 and the keyword count.
	@discardableResult func addCustomTopic(name: String, keywords: [String], minimumMatches: Int) throws -> StoryKit.Topic {
		if let error = validate(name: name, keywords: keywords, editing: nil) {
			throw error
		}
		let cleanedKeywords = Self.limitedKeywords(keywords)
		let topic = StoryKit.Topic.makeCustom(name: name, keywords: cleanedKeywords, minimumMatches: Self.clampedMinimum(minimumMatches, keywordCount: cleanedKeywords.count))
		let now = Date()
		userData.state.saveCustomTopic(topic, now: now)
		userData.state.setFollowed(true, topicID: topic.id, now: now)
		localDataDidChange()
		return topic
	}

	/// Saves changes to a custom topic, found by its ID. Does nothing for a
	/// built-in topic or one that no longer exists.
	func updateCustomTopic(_ topic: StoryKit.Topic) throws {
		guard !topic.isBuiltIn, let index = customTopics.firstIndex(where: { $0.id == topic.id }) else {
			return
		}
		if let error = validate(name: topic.name, keywords: topic.keywords, editing: topic) {
			throw error
		}
		let cleanedKeywords = Self.limitedKeywords(topic.keywords)
		let updated = StoryKit.Topic(id: topic.id, name: topic.name, keywords: cleanedKeywords, minimumMatches: Self.clampedMinimum(topic.minimumMatches, keywordCount: cleanedKeywords.count), isBuiltIn: false)
		guard updated != customTopics[index] else {
			return
		}
		userData.state.saveCustomTopic(updated, now: Date())
		localDataDidChange()
	}

	/// Deletes a custom topic and stops following it. Built-in topics cannot be deleted.
	func deleteCustomTopic(_ topic: StoryKit.Topic) {
		guard !topic.isBuiltIn, customTopics.contains(where: { $0.id == topic.id }) else {
			return
		}
		userData.state.deleteCustomTopic(id: topic.id, now: Date())
		localDataDidChange()
	}

	// MARK: - Assignments

	/// The story's topics: followed ones first, each group in name order.
	func topics(for story: Story) -> [StoryKit.Topic] {
		sortedTopics(withIDs: storyTopicIDs(for: story))
	}

	func topicIDs(forStoryID storyID: String) -> Set<String> {
		if let story = StoryCoordinator.shared.story(withID: storyID) {
			return storyTopicIDs(for: story)
		}
		return assignments.topicIDsByStoryID[storyID] ?? []
	}

	/// The article's topics, followed ones first, each group in name order.
	/// Worked out from the article's title and the start of its text, exactly
	/// as for a story member, so an article and its story always agree.
	func topics(for article: Article) -> [StoryKit.Topic] {
		sortedTopics(withIDs: articleTopicIDs(for: article))
	}

	/// How many current multi-source stories have the topic.
	func matchCount(for topic: StoryKit.Topic) -> Int {
		storyCountsByTopicID[topic.id] ?? 0
	}

	/// How many current multi-source stories a draft topic would match.
	/// Runs off the main actor; returns 0 when the calling task is cancelled.
	func previewMatchCount(name: String, keywords: [String], minimumMatches: Int) async -> Int {
		let cleanedKeywords = Self.limitedKeywords(keywords)
		guard !cleanedKeywords.isEmpty else {
			return 0
		}
		let draft = StoryKit.Topic(id: "draft", name: name, keywords: cleanedKeywords, minimumMatches: Self.clampedMinimum(minimumMatches, keywordCount: cleanedKeywords.count), isBuiltIn: false)
		let stories = StoryCoordinator.shared.multiSourceStories
		return await TopicMatchingWork.matchingStoryCount(among: stories, topic: draft) ?? 0
	}

	// MARK: - Notifications

	@objc func storiesDidChange(_ note: Notification) {
		// Also posted when lean labels change; only new stories need matching.
		guard StoryCoordinator.shared.snapshotVersion != assignedSnapshotVersion else {
			return
		}
		scheduleRefresh()
	}

	/// Sync starts when the iCloud account is added and stops when it is deleted.
	@objc func accountsDidChange(_ note: Notification) {
		updateCloudSync()
	}

	// Posted on a background thread.
	@objc nonisolated func cloudStoreDidChangeExternally(_ note: Notification) {
		let reason = (note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? NSNumber)?.intValue
		Task { @MainActor in
			self.cloudStoreDidChange(reason: reason ?? NSUbiquitousKeyValueStoreServerChange)
		}
	}

	// NSCalendarDayChanged isn't guaranteed to arrive on the main thread.
	@objc nonisolated func calendarDayDidChange(_ note: Notification) {
		Task { @MainActor in
			let filters = StorySettings.storiesListFilter.union(StorySettings.coverageGapsListFilter)
			if filters.contains(.today) {
				NotificationCenter.default.post(name: .StoriesListFilterDidChange, object: nil)
			}
		}
	}
}

// MARK: - Private

private extension TopicStore {

	static func isOrderedByName(_ lhs: StoryKit.Topic, _ rhs: StoryKit.Topic) -> Bool {
		let order = lhs.name.localizedStandardCompare(rhs.name)
		if order != .orderedSame {
			return order == .orderedAscending
		}
		return lhs.id < rhs.id
	}

	static func limitedKeywords(_ keywords: [String]) -> [String] {
		Array(StoryKit.Topic.cleanedKeywords(keywords).prefix(maximumKeywordsPerTopic))
	}

	static func clampedMinimum(_ minimumMatches: Int, keywordCount: Int) -> Int {
		max(1, min(minimumMatches, max(1, keywordCount)))
	}

	static func loadCatalog() -> TopicCatalog {
		guard let url = Bundle.main.url(forResource: catalogResourceName, withExtension: "json") else {
			logger.error("TopicStore: \(catalogResourceName, privacy: .public).json is missing from the bundle")
			return .empty
		}
		do {
			return try TopicCatalog(data: Data(contentsOf: url))
		} catch {
			logger.error("TopicStore: could not read \(catalogResourceName, privacy: .public).json: \(error.localizedDescription, privacy: .public)")
			return .empty
		}
	}

	func sortedTopics(withIDs topicIDs: Set<String>) -> [StoryKit.Topic] {
		let topics = topicIDs.compactMap { topic(withID: $0) }
		return topics.sorted { lhs, rhs in
			let lhsFollowed = followedTopicIDs.contains(lhs.id)
			let rhsFollowed = followedTopicIDs.contains(rhs.id)
			if lhsFollowed != rhsFollowed {
				return lhsFollowed
			}
			return Self.isOrderedByName(lhs, rhs)
		}
	}

	/// The union of the members' topics, from the stored assignments where
	/// they are current, else matched now (a story newer than the last refresh).
	func storyTopicIDs(for story: Story) -> Set<String> {
		var topicIDs = Set<String>()
		for member in story.members {
			topicIDs.formUnion(memberTopicIDs(member))
		}
		return topicIDs
	}

	func memberTopicIDs(_ member: StoryMember) -> Set<String> {
		if assignments.fingerprint == matcher.fingerprint, let topicIDs = assignments.topicIDsByArticle[member.id] {
			return topicIDs
		}
		return StoryTopicAssignments.topicIDs(of: member, matcher: matcher)
	}

	func articleTopicIDs(for article: Article) -> Set<String> {
		let key = ArticleKey(accountID: article.accountID, articleID: article.articleID)
		if let story = StoryCoordinator.shared.story(for: article), let member = story.members.first(where: { $0.id == key }) {
			return memberTopicIDs(member)
		}

		if articleTopicIDsCacheFingerprint != matcher.fingerprint {
			articleTopicIDsCache.removeAll()
			articleTopicIDsCacheFingerprint = matcher.fingerprint
		}
		if let cached = articleTopicIDsCache[key] {
			return cached
		}
		// The same text a story member gets (StoryMemberFactory).
		let title = StoryMemberFactory.plainText(article.title, maximumLength: StoryMemberFactory.maximumTitleLength)
		let leadText = StoryMemberFactory.plainText(article.contentHTML ?? article.contentText ?? article.summary, maximumLength: StoryMemberFactory.maximumLeadTextLength)
		let topicIDs = matcher.topicIDs(title: title, text: leadText)
		if articleTopicIDsCache.count >= Self.maximumCachedArticleCount {
			articleTopicIDsCache.removeAll()
		}
		articleTopicIDsCache[key] = topicIDs
		return topicIDs
	}

	/// Custom topics that exist, in name order.
	static func sortedCustomTopics(in state: TopicSyncState) -> [StoryKit.Topic] {
		state.liveCustomTopics.sorted(by: isOrderedByName)
	}

	/// Followed IDs of topics this version has.
	static func shownFollowedTopicIDs(in state: TopicSyncState, builtInTopics: [StoryKit.Topic], customTopics: [StoryKit.Topic]) -> Set<String> {
		let knownIDs = Set(builtInTopics.map(\.id)).union(customTopics.map(\.id))
		return state.followedTopicIDs.intersection(knownIDs)
	}

	/// After a change made on this device: saves, updates, tells observers and sends it to iCloud.
	func localDataDidChange() {
		save()
		applyUserData()
		cloudStore?.push(userData.pushableState)
	}

	/// Brings `customTopics` and `followedTopicIDs` in line with `userData`.
	/// When topic definitions changed, rebuilds the matcher and rematches
	/// every story in the background. Posts `TopicsDidChange` when anything changed.
	func applyUserData() {
		let updatedCustomTopics = Self.sortedCustomTopics(in: userData.state)
		let definitionsChanged = updatedCustomTopics != customTopics
		if definitionsChanged {
			customTopics = updatedCustomTopics
			matcher = TopicMatcher(topics: builtInTopics + customTopics)
			if isStarted {
				scheduleRefresh()
			}
		}
		let updatedFollowedTopicIDs = Self.shownFollowedTopicIDs(in: userData.state, builtInTopics: builtInTopics, customTopics: customTopics)
		let followsChanged = updatedFollowedTopicIDs != followedTopicIDs
		if followsChanged {
			followedTopicIDs = updatedFollowedTopicIDs
		}
		if definitionsChanged || followsChanged {
			NotificationCenter.default.post(name: .TopicsDidChange, object: self)
		}
	}

	func save() {
		guard !Platform.isRunningUnitTests else {
			return
		}
		TopicUserDataFile.save(userData)
	}

	// MARK: - iCloud

	/// Topics sync only while the app has an iCloud account. Without one,
	/// the key-value store is neither read nor written, and nothing listens to it.
	var shouldSync: Bool {
		!Platform.isRunningUnitTests && AccountManager.shared.hasiCloudAccount
	}

	/// Starts or stops sync to match `shouldSync`. Starting merges what
	/// iCloud has, sends what it lacks, and listens for changes made on
	/// other devices. Stopping keeps everything on this device.
	func updateCloudSync() {
		if shouldSync {
			guard cloudStore == nil else {
				return
			}
			let cloudStore = TopicCloudStore()
			self.cloudStore = cloudStore
			Self.logger.info("TopicStore: topic sync started")
			NotificationCenter.default.addObserver(self, selector: #selector(cloudStoreDidChangeExternally(_:)), name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: NSUbiquitousKeyValueStore.default)
			cloudStore.synchronize()
			mergeFromCloud()
		} else {
			guard cloudStore != nil else {
				return
			}
			NotificationCenter.default.removeObserver(self, name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: NSUbiquitousKeyValueStore.default)
			cloudStore = nil
			Self.logger.info("TopicStore: topic sync stopped")
			// While stopped, the reader may sign in to another Apple Account;
			// what this device got from the last one is not sent to the next.
			userData.accountDidChange(now: Date())
			save()
		}
	}

	func cloudStoreDidChange(reason: Int) {
		// A notification sent before sync stopped.
		guard cloudStore != nil else {
			return
		}
		switch reason {
		case NSUbiquitousKeyValueStoreServerChange, NSUbiquitousKeyValueStoreInitialSyncChange:
			if !userData.hasSyncedWithAccount {
				userData.hasSyncedWithAccount = true
				save()
			}
		case NSUbiquitousKeyValueStoreQuotaViolationChange:
			cloudStore?.suspendWriting()
		case NSUbiquitousKeyValueStoreAccountChange:
			// The store now holds another account's records, or none. What
			// is on this device stays; records from before the change are
			// not sent to the new account. See Technotes/Topics.md, Sync.
			Self.logger.info("TopicStore: the iCloud account changed")
			userData.accountDidChange(now: Date())
			save()
		default:
			break
		}
		mergeFromCloud()
	}

	/// Merges the store's records into this device's, saves and shows any
	/// change, then writes to the store what it lacks.
	func mergeFromCloud() {
		guard let cloudStore else {
			return
		}
		let merged = userData.state.merged(with: cloudStore.remoteState()).pruned(now: Date())
		if merged != userData.state {
			userData.state = merged
			save()
			applyUserData()
		}
		cloudStore.push(userData.pushableState)
	}

	/// Works out every story's topics again off the main actor, reusing the
	/// articles already matched with the current topics. Calls made while
	/// one runs are coalesced into one more run.
	func scheduleRefresh() {
		guard refreshTask == nil else {
			needsAnotherRefresh = true
			return
		}
		refreshTask = Task {
			try? await Task.sleep(for: Self.refreshDelay)
			await self.refresh()
			self.refreshTask = nil
			if self.needsAnotherRefresh {
				self.needsAnotherRefresh = false
				self.scheduleRefresh()
			}
		}
	}

	func refresh() async {
		needsAnotherRefresh = false
		let coordinator = StoryCoordinator.shared
		let snapshotVersion = coordinator.snapshotVersion
		let stories = coordinator.snapshot.stories
		let currentMatcher = matcher
		let previous = assignments

		guard let updated = await TopicMatchingWork.assignments(stories: stories, matcher: currentMatcher, reusing: previous) else {
			return
		}
		// Topics changed while matching: the next run uses the new ones.
		guard updated.fingerprint == matcher.fingerprint else {
			needsAnotherRefresh = true
			return
		}
		let storyTopicsChanged = updated.topicIDsByStoryID != assignments.topicIDsByStoryID
		assignments = updated
		assignedSnapshotVersion = snapshotVersion
		let storyCounts = updated.storyCountsByTopicID(among: coordinator.multiSourceStories)
		guard storyTopicsChanged || storyCounts != storyCountsByTopicID else {
			return
		}
		storyCountsByTopicID = storyCounts
		assignmentRevision += 1
		NotificationCenter.default.post(name: .StoryTopicsDidChange, object: self)
	}
}

/// Matching that runs off the main actor.
struct TopicMatchingWork {

	@concurrent static func assignments(stories: [Story], matcher: TopicMatcher, reusing previous: StoryTopicAssignments) async -> StoryTopicAssignments? {
		StoryTopicAssignments.compute(stories: stories, matcher: matcher, reusing: previous)
	}

	@concurrent static func matchingStoryCount(among stories: [Story], topic: StoryKit.Topic) async -> Int? {
		StoryTopicAssignments.matchingStoryCount(among: stories, matcher: TopicMatcher(topics: [topic]))
	}
}
