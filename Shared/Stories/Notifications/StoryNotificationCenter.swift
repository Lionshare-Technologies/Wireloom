//
//  StoryNotificationCenter.swift
//  Wireloom
//
//  Story notifications on the main actor: gathers the stories for
//  StoryKit's StoryNotificationEngine after stories change and at the end of
//  a background refresh, sends what it decides as local notifications,
//  keeps the Notifications list (records, seen and read) and the badge,
//  clears read notifications from Notification Center, and holds the
//  notification settings, among them each followed topic's level. See
//  Technotes/Notifications.md.
//

import Foundation
import Observation
import os
import UserNotifications
import RSCore
import Account
import Articles
import StoryKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension Notification.Name {
	/// Posted on the main actor when the records, the unseen count or the notification settings change.
	static let StoryNotificationsDidChange = Notification.Name("StoryNotificationsDidChange")
}

/// Where tapping a story notification goes.
enum StoryNotificationTarget {
	/// One story: see `destination(forStoryID:kind:)`. When the story is gone, the list at the record's row.
	case story(storyID: String, kind: StoryNotificationKind, recordID: String)
	/// The Notifications list, at the record's row: a combined notification or the digest.
	case list(recordID: String)
}

/// The article that stands for a notification's story, and the list to show it in.
struct StoryNotificationDestination {
	let article: Article
	/// Coverage Gaps for a gap the story still has, else Stories.
	let inCoverageGaps: Bool
}

@MainActor @Observable final class StoryNotificationCenter {

	static let shared = StoryNotificationCenter()

	/// The category of every story notification; per-feed article notifications have their own.
	nonisolated static let categoryIdentifier = "STORY_NOTIFICATION_CATEGORY"
	/// Every story notification's request identifier starts with this; the rest is its record's ID.
	nonisolated static let identifierPrefix = "story."

	/// Delivered notifications of the last 30 days, newest first. A pending
	/// combined notification is not here until its time.
	private(set) var records = [StoryNotificationRecord]()

	/// Also the app icon and Dock badge.
	var unseenCount: Int {
		records.count(where: { !$0.isSeen })
	}

	/// Records not yet read: their story not opened, or not marked read.
	var unreadCount: Int {
		records.count(where: { !$0.isRead })
	}

	/// Followed topics whose notification level is not `.none`.
	var notifyingTopicCount: Int {
		TopicStore.shared.followedTopicIDs.count(where: { notificationLevel(forTopicID: $0) != .none })
	}

	/// Refreshed on start, on app activation and after requests.
	private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

	/// Set by the UI: opens the Notifications list at the record's row (nil: at the top).
	@ObservationIgnored var openNotificationsList: (@MainActor (_ recordID: String?) -> Void)?

	/// Hour and minute of the Morning Digest; nil when it is off.
	var digestTime: DateComponents? {
		get {
			settings.digestTime
		}
		set {
			let time = newValue.map { DateComponents(hour: $0.hour ?? 0, minute: $0.minute ?? 0) }
			settings.digestTime = time
			let defaults = UserDefaults.standard
			if let time {
				defaults.set(time.hour ?? 0, forKey: Key.digestHour)
				defaults.set(time.minute ?? 0, forKey: Key.digestMinute)
			} else {
				defaults.removeObject(forKey: Key.digestHour)
				defaults.removeObject(forKey: Key.digestMinute)
			}
			settingsDidChange()
		}
	}

	/// Feeds whose per-feed switch is on (every new article notifies), by name.
	var feedsThatAlwaysNotify: [Feed] {
		let feeds = AccountManager.shared.activeAccounts.flatMap { $0.flattenedFeeds() }.filter(\.newArticleNotificationsEnabled)
		return feeds.sorted { lhs, rhs in
			lhs.nameForDisplay.localizedStandardCompare(rhs.nameForDisplay) == .orderedAscending
		}
	}

	private var settings: StoryNotificationSettings

	@ObservationIgnored private var state = StoryNotificationState()
	@ObservationIgnored private var savedArchive = StoryNotificationArchive.empty
	@ObservationIgnored private var isStarted = false
	@ObservationIgnored private var evaluationTask: Task<Void, Never>?
	@ObservationIgnored private var wakeTask: Task<Void, Never>?
	/// Kinds to record without notifying at the next evaluation.
	@ObservationIgnored private var pendingBaselineKinds = Set<StoryNotificationKind>()
	/// Topics whose level changed: their stories are recorded without notifying at the next evaluation.
	@ObservationIgnored private var pendingBaselineTopicIDs = Set<String>()
	/// The pending system notifications this run has scheduled, by request identifier.
	@ObservationIgnored private var scheduledPending = [String: ScheduledPending]()

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StoryNotificationCenter")
	private static let fileName = "Notifications.json"
	private static let unreadableFileName = "Notifications-unreadable.json"
	nonisolated private static let recordIDKey = "storyNotificationRecordID"
	/// Story changes arrive in bursts during a refresh; evaluation waits this long for more.
	private static let evaluationDelay = Duration.seconds(1)
	/// The Morning Digest's time when it is turned on without one.
	static let defaultDigestTime = DateComponents(hour: 7, minute: 0)

	private enum Key {
		static let enabledPrefix = "storyNotificationsEnabled."
		static let cooldownPrefix = "storyNotificationsCooldown."
		static let digestHour = "storyNotificationsDigestHour"
		static let digestMinute = "storyNotificationsDigestMinute"
		/// Topic ID to the raw value of its `TopicNotificationLevel`; a topic not there is `.none`.
		static let topicLevels = "storyNotificationsTopicLevels"
	}

	/// What was last scheduled for a pending notification, so it is replaced only when it changes.
	private struct ScheduledPending: Equatable {
		let draft: StoryNotificationDraft
		let badge: Int
	}

	private init() {
		settings = Self.loadSettings()
	}

	/// Starts following stories. Called at launch, after StoryCoordinator (and with it TopicStore) has started.
	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		guard !Platform.isRunningUnitTests else {
			return
		}

		loadArchive()

		NotificationCenter.default.addObserver(self, selector: #selector(storiesDidChange(_:)), name: .StoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(topicsDidChange(_:)), name: .TopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(savedStoriesDidChange(_:)), name: .SavedStoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive(_:)), name: .appDidBecomeActive, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)

		updateBadge()
		Task {
			await self.removeUnknownPendingRequests()
			await self.refreshAuthorizationStatus()
			await self.evaluateNow()
		}
	}

	// MARK: - Records

	func markAllSeen() {
		guard records.contains(where: { !$0.isSeen }) else {
			return
		}
		records = records.map { record in
			var seenRecord = record
			seenRecord.isSeen = true
			return seenRecord
		}
		recordsDidChange()
		Task {
			await self.schedulePending(self.state.pendingDrafts)
		}
	}

	/// Marking a record read also marks it seen, and removes its delivered
	/// notification from Notification Center. Marking it unread leaves both.
	func setRead(_ isRead: Bool, recordID: String) {
		setRead(isRead, recordIDs: [recordID])
	}

	/// Marks every record read and seen, and clears every delivered story
	/// notification from Notification Center (per-feed article notifications stay).
	func markAllRead() {
		if records.contains(where: { !$0.isRead || !$0.isSeen }) {
			updateRecords { records in
				for index in records.indices {
					records[index].isRead = true
					records[index].isSeen = true
				}
			}
		}
		removeAllDeliveredStoryNotifications()
	}

	/// Removes the record, and its delivered notification from Notification Center.
	func delete(recordID: String) {
		guard let record = records.first(where: { $0.id == recordID }) else {
			return
		}
		updateRecords { records in
			records.removeAll { $0.id == recordID }
		}
		removeDelivered([record])
	}

	/// Removes every record, and every delivered story notification from
	/// Notification Center. Pending notifications still arrive at their time.
	func deleteAll() {
		if !records.isEmpty {
			updateRecords { records in
				records.removeAll()
			}
		}
		removeAllDeliveredStoryNotifications()
	}

	/// The record's stories that still exist, in the record's order.
	func stories(for record: StoryNotificationRecord) -> [Story] {
		record.storyIDs.compactMap { story(withID: $0) }
	}

	// MARK: - Settings

	func isEnabled(_ kind: StoryNotificationKind) -> Bool {
		settings.isEnabled(kind)
	}

	/// For the digest, turning it on sets the default time when it has none, and turning it off clears the time.
	func setEnabled(_ isEnabled: Bool, for kind: StoryNotificationKind) {
		if kind == .digest {
			digestTime = isEnabled ? (digestTime ?? Self.defaultDigestTime) : nil
			return
		}
		guard isEnabled != settings.isEnabled(kind) else {
			return
		}
		if isEnabled {
			settings.enabledKinds.insert(kind)
		} else {
			settings.enabledKinds.remove(kind)
		}
		UserDefaults.standard.set(isEnabled, forKey: Key.enabledPrefix + kind.rawValue)
		settingsDidChange()
	}

	/// Not for the digest, which has no cooldown.
	func cooldown(for kind: StoryNotificationKind) -> StoryNotificationCooldown {
		settings.cooldown(for: kind)
	}

	/// Applies from the next cooldown; the current one ends when it was due to.
	func setCooldown(_ cooldown: StoryNotificationCooldown, for kind: StoryNotificationKind) {
		guard kind.hasCooldown, cooldown != settings.cooldown(for: kind) else {
			return
		}
		settings.cooldowns[kind] = cooldown
		UserDefaults.standard.set(cooldown.rawValue, forKey: Key.cooldownPrefix + kind.rawValue)
		settingsDidChange()
	}

	/// A followed topic's notification level; `.none` for a topic not followed.
	func notificationLevel(forTopicID topicID: String) -> TopicNotificationLevel {
		guard TopicStore.shared.followedTopicIDs.contains(topicID) else {
			return .none
		}
		return settings.level(forTopicID: topicID)
	}

	/// Does nothing for a topic not followed. The stories already in the
	/// topic that now qualify do not notify: only those that qualify later.
	func setNotificationLevel(_ level: TopicNotificationLevel, forTopicID topicID: String) {
		guard TopicStore.shared.followedTopicIDs.contains(topicID), level != settings.level(forTopicID: topicID) else {
			return
		}
		settings.topicLevels[topicID] = level == .none ? nil : level
		saveTopicLevels()
		pendingBaselineTopicIDs.insert(topicID)
		settingsDidChange()
	}

	// MARK: - Permission

	/// For the UI to call when the reader turns a kind on: asks for
	/// permission when the reader has not been asked yet. True when
	/// notifications are allowed.
	func requestAuthorizationIfNeeded() async -> Bool {
		await refreshAuthorizationStatus()
		if authorizationStatus == .notDetermined {
			_ = await Self.requestAuthorization()
			await refreshAuthorizationStatus()
			updateBadge()
		}
		return Self.isAllowed(authorizationStatus)
	}

	// MARK: - App delegate

	/// True for a story notification's request identifier; per-feed article notifications are not.
	nonisolated static func isStoryNotification(identifier: String) -> Bool {
		identifier.hasPrefix(identifierPrefix)
	}

	/// A story notification arrived while the app is in front (its delegate
	/// shows it with no banner and no sound): it goes in the list now.
	func notificationDidArrive() {
		Task {
			await self.evaluateNow()
		}
	}

	/// Where tapping `response` goes, or nil when it is not a story notification.
	/// The notification's record is marked seen.
	func target(for response: UNNotificationResponse) -> StoryNotificationTarget? {
		let request = response.notification.request
		guard Self.isStoryNotification(identifier: request.identifier) else {
			return nil
		}
		let recordID = request.content.userInfo[Self.recordIDKey] as? String ?? String(request.identifier.dropFirst(Self.identifierPrefix.count))

		// A combined notification delivered while the app was not running becomes a record now.
		let evaluation = evaluate()
		Task {
			await self.deliver(evaluation)
		}

		guard let record = records.first(where: { $0.id == recordID }) else {
			return .list(recordID: recordID)
		}
		markSeen(recordID: recordID)
		guard record.storyIDs.count == 1, let storyID = record.storyIDs.first else {
			return .list(recordID: recordID)
		}
		return .story(storyID: storyID, kind: record.kind, recordID: recordID)
	}

	/// The article to open for a notification's story, and where. At a
	/// launch from the notification the stories are still being restored;
	/// this waits for them (at most 15 seconds). Nil when the story is gone.
	func destination(forStoryID storyID: String, kind: StoryNotificationKind) async -> StoryNotificationDestination? {
		let coordinator = StoryCoordinator.shared
		let deadline = Date().addingTimeInterval(15)
		while coordinator.snapshotVersion == 0 && Date() < deadline {
			try? await Task.sleep(for: .milliseconds(200))
		}
		guard let story = story(withID: storyID), let article = listedArticle(for: story) else {
			return nil
		}
		let inCoverageGaps = kind == .coverageGap && coordinator.isCoverageGap(story)
		return StoryNotificationDestination(article: article, inCoverageGaps: inCoverageGaps)
	}

	/// The article that stands for `story` in Stories and Coverage Gaps: its
	/// most recent in an active account, in a feed still subscribed.
	func listedArticle(for story: Story) -> Article? {
		let accountsByID = Dictionary(AccountManager.shared.activeAccounts.map { ($0.accountID, $0) }, uniquingKeysWith: { first, _ in first })
		for member in story.members.reversed() {
			guard let account = accountsByID[member.accountID], account.existingFeed(withURL: member.feedID) != nil else {
				continue
			}
			if let article = account.fetchArticles(.articleIDs([member.articleID])).first {
				return article
			}
		}
		return nil
	}

	/// Sets the app icon badge (iOS) or the Dock badge (Mac) to the unseen
	/// count. The one place the badge is set.
	func updateBadge() {
		guard isStarted, !Platform.isRunningUnitTests else {
			return
		}
		let count = unseenCount
#if os(macOS)
		NSApplication.shared.dockTile.badgeLabel = count > 0 ? String(count) : ""
#else
		UNUserNotificationCenter.current().setBadgeCount(count)
#endif
	}

	/// Called at the end of a background refresh, and before the app is
	/// suspended: once the new articles are in stories, sends what they bring.
	func refreshDidFinish() async {
		await StoryCoordinator.shared.waitUntilIdle()
		await evaluateNow()
	}

	/// Evaluates the stories now and sends what is due.
	func evaluateNow() async {
		guard isStarted, !Platform.isRunningUnitTests else {
			return
		}
		evaluationTask?.cancel()
		evaluationTask = nil
		await deliver(evaluate())
	}

	// MARK: - Notifications

	@objc func storiesDidChange(_ note: Notification) {
		scheduleEvaluation()
	}

	@objc func topicsDidChange(_ note: Notification) {
		// Following a topic is not news about the stories already in it.
		pendingBaselineKinds.insert(.followedTopics)
		// Unfollowing a topic forgets its level.
		let followedTopicIDs = TopicStore.shared.followedTopicIDs
		let topicLevels = settings.topicLevels.filter { followedTopicIDs.contains($0.key) }
		if topicLevels != settings.topicLevels {
			settings.topicLevels = topicLevels
			saveTopicLevels()
			NotificationCenter.default.post(name: .StoryNotificationsDidChange, object: self)
		}
		scheduleEvaluation()
	}

	/// An article marked read may open a story: its unread records become read.
	@objc func statusesDidChange(_ note: Notification) {
		guard let account = note.object as? Account, let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String> else {
			return
		}
		guard let statusKey = note.userInfo?[Account.UserInfoKey.statusKey] as? ArticleStatus.Key, statusKey == .read, (note.userInfo?[Account.UserInfoKey.statusFlag] as? Bool) == true else {
			return
		}
		let accountID = account.accountID
		// StoryOpenedState applies the change in its own observer; look once it has.
		Task {
			self.markRecordsRead(openedArticleIDs: articleIDs, accountID: accountID)
		}
	}

	@objc func savedStoriesDidChange(_ note: Notification) {
		scheduleEvaluation()
	}

	@objc func appDidBecomeActive(_ note: Notification) {
		Task {
			await self.refreshAuthorizationStatus()
			await self.evaluateNow()
		}
	}
}

// MARK: - Private

private extension StoryNotificationCenter {

	/// What an evaluation decided: the system notifications to send now.
	struct Evaluation {
		var requests = [UNNotificationRequest]()
		var pending = [StoryNotificationDraft]()
	}

	// MARK: Evaluating

	func scheduleEvaluation() {
		guard isStarted, evaluationTask == nil else {
			return
		}
		evaluationTask = Task {
			try? await Task.sleep(for: Self.evaluationDelay)
			guard !Task.isCancelled else {
				return
			}
			self.evaluationTask = nil
			await self.evaluateNow()
		}
	}

	/// Runs the engine, keeps its bookkeeping, and lists what it sent.
	func evaluate() -> Evaluation {
		let now = Date()
		let context = makeContext(now: now)
		let outcome = StoryNotificationEngine.evaluate(state, context: context)
		state = outcome.state
		if context.storiesAreAvailable {
			pendingBaselineKinds.removeAll()
			pendingBaselineTopicIDs.removeAll()
		}

		// While the app is in front, what qualifies is listed without a banner or a sound.
		let sendsNow = !Self.isAppActive
		var newRecords = outcome.delivered.map { record(for: $0) }
		var draftsToSend = [StoryNotificationDraft]()
		for draft in outcome.immediate {
			newRecords.append(record(for: draft))
			if sendsNow {
				draftsToSend.append(draft)
			}
		}

		let previousRecords = records
		let updatedRecords = StoryNotificationRecords.adding(newRecords, to: records, now: now)
		if updatedRecords != previousRecords {
			records = updatedRecords
			recordsDidChange()
		} else {
			saveArchiveIfNeeded()
		}

		let badge = unseenCount
		let requests = draftsToSend.map { request(for: $0, at: nil, badge: badge) }
		return Evaluation(requests: requests, pending: outcome.pending)
	}

	/// Sends what an evaluation decided, schedules what waits, and wakes up for the next one due.
	func deliver(_ evaluation: Evaluation) async {
		for request in evaluation.requests {
			await Self.add(request)
		}
		await schedulePending(evaluation.pending)
		scheduleWake(at: evaluation.pending.first?.date)
	}

	func makeContext(now: Date) -> StoryNotificationContext {
		let coordinator = StoryCoordinator.shared
		// Until the read statuses are loaded after launch every story looks unopened, so nothing may qualify yet.
		let isOpenedStateLoaded = StoryOpenedState.shared.hasLoaded
		let storiesAreAvailable = coordinator.snapshotVersion > 0 && isOpenedStateLoaded
		guard storiesAreAvailable else {
			if coordinator.snapshotVersion > 0 && !isOpenedStateLoaded {
				// It posts nothing when it has loaded: look again shortly.
				scheduleEvaluation()
			}
			return StoryNotificationContext(now: now, candidates: [], settings: engineSettings, recentlyActiveSourceCount: 0, isCoverageGapsUnlocked: state.wasCoverageGapsUnlocked, storiesAreAvailable: false)
		}

		let savedStories = SavedStories.shared
		var stories = coordinator.multiSourceStories
		var storyIDs = Set(stories.map(\.id))
		for story in savedStories.savedStories where !storyIDs.contains(story.id) {
			stories.append(story)
			storyIDs.insert(story.id)
		}

		let isUnlocked = coordinator.coverageGapsAccess.isUnlocked
		let topicStore = TopicStore.shared
		let followedTopicIDs = topicStore.followedTopicIDs
		let feeds = AccountManager.shared.activeAccounts.flatMap { $0.flattenedFeeds() }
		var feedNamesBySourceID: [String: String]?

		var candidates = [StoryNotificationCandidate]()
		candidates.reserveCapacity(stories.count)
		for story in stories {
			let notifiesOfUpdates = savedStories.isSaved(story) && savedStories.notifiesOfUpdates(story)
			var topicNames = [String]()
			var followedTopicNames = [String]()
			var followedTopics = [StoryNotificationTopic]()
			var gap: StoryNotificationGap?
			// Only stories this big can qualify for a topic, a gap or a big story.
			if story.sourceCount >= StoryNotificationEngine.followedTopicMinimumSourceCount {
				let topics = topicStore.topics(for: story)
				topicNames = topics.map(\.name)
				// The store lists followed topics first, by name.
				followedTopics = topics.filter { followedTopicIDs.contains($0.id) }.map { StoryNotificationTopic(id: $0.id, name: $0.name) }
				followedTopicNames = followedTopics.map(\.name)
				if isUnlocked, let coverageGap = coordinator.coverageGap(for: story) {
					gap = StoryNotificationGap(coverageGap)
				}
			}
			var sourceNamesByID = [String: String]()
			if notifiesOfUpdates {
				if feedNamesBySourceID == nil {
					feedNamesBySourceID = Self.feedNamesBySourceID(feeds)
				}
				sourceNamesByID = feedNamesBySourceID ?? [:]
			}
			candidates.append(StoryNotificationCandidate(storyID: story.id, headline: Self.headline(for: story), sourceIDs: story.feedIDs, startDate: story.startDate, isOpened: coordinator.isOpened(story), topicNames: topicNames, followedTopicNames: followedTopicNames, followedTopics: followedTopics, gap: gap, notifiesOfUpdates: notifiesOfUpdates, sourceNamesByID: sourceNamesByID))
		}

		let activity = coordinator.activityIndex
		let activityStart = now.addingTimeInterval(-StoryNotificationEngine.recentActivityInterval)
		let sourceIDs = Set(feeds.map { StoryCoordinator.sourceID(for: $0) })
		let recentlyActiveSourceCount = sourceIDs.count(where: { activity.didPublish($0, from: activityStart, through: now) })

		return StoryNotificationContext(now: now, candidates: candidates, settings: engineSettings, recentlyActiveSourceCount: recentlyActiveSourceCount, isCoverageGapsUnlocked: isUnlocked, storiesAreAvailable: true, isQuiet: coordinator.isRestoring, baselineKinds: pendingBaselineKinds, baselineTopicIDs: pendingBaselineTopicIDs)
	}

	/// The settings, with the levels of followed topics only: a level kept for a topic not followed has no effect.
	var engineSettings: StoryNotificationSettings {
		var followedOnly = settings
		let followedTopicIDs = TopicStore.shared.followedTopicIDs
		followedOnly.topicLevels = settings.topicLevels.filter { followedTopicIDs.contains($0.key) }
		return followedOnly
	}

	func scheduleWake(at date: Date?) {
		wakeTask?.cancel()
		wakeTask = nil
		guard let date else {
			return
		}
		// A moment after the system delivers it, so the cooldown has ended.
		let delay = max(1, date.timeIntervalSinceNow + 1)
		wakeTask = Task {
			try? await Task.sleep(for: .seconds(delay))
			guard !Task.isCancelled else {
				return
			}
			await self.evaluateNow()
		}
	}

	// MARK: Stories

	func story(withID storyID: String) -> Story? {
		if let story = StoryCoordinator.shared.story(withID: storyID) {
			return story
		}
		return SavedStories.shared.savedStories.first { $0.id == storyID }
	}

	/// The title of the article the lists show for the story, or the start of its text.
	static func headline(for story: Story) -> String {
		let activeAccountIDs = Set(AccountManager.shared.activeAccounts.map(\.accountID))
		let member = story.members.last(where: { activeAccountIDs.contains($0.accountID) }) ?? story.members[story.members.count - 1]
		let title = member.title.trimmingCharacters(in: .whitespacesAndNewlines)
		if !title.isEmpty {
			return title
		}
		let text = member.leadText.trimmingCharacters(in: .whitespacesAndNewlines)
		let maximumLength = 120
		if text.count <= maximumLength {
			return text
		}
		return String(text.prefix(maximumLength)) + "…"
	}

	static func feedNamesBySourceID(_ feeds: [Feed]) -> [String: String] {
		var names = [String: String]()
		for feed in feeds {
			let sourceID = StoryCoordinator.sourceID(for: feed)
			if names[sourceID] == nil {
				names[sourceID] = feed.nameForDisplay
			}
		}
		return names
	}

	// MARK: Records

	func record(for draft: StoryNotificationDraft) -> StoryNotificationRecord {
		let text = StoryNotificationStrings.text(for: draft.wording)
		return StoryNotificationRecord(id: draft.id, kind: draft.kind, date: draft.date, title: text.title, headline: text.headline, detail: text.detail, storyIDs: draft.storyIDs, topicID: draft.topic?.id, requestIdentifier: Self.requestIdentifier(forDraftID: draft.id))
	}

	/// Every story notification's request identifier is its record's ID after the prefix; records kept from 1.2 too.
	static func requestIdentifier(forDraftID draftID: String) -> String {
		identifierPrefix + draftID
	}

	static func requestIdentifier(for record: StoryNotificationRecord) -> String {
		record.requestIdentifier ?? requestIdentifier(forDraftID: record.id)
	}

	/// Changes the records; when that changes the unseen count, the pending notifications' badges follow.
	func updateRecords(_ change: (inout [StoryNotificationRecord]) -> Void) {
		let previousUnseenCount = unseenCount
		var updatedRecords = records
		change(&updatedRecords)
		guard updatedRecords != records else {
			return
		}
		records = updatedRecords
		recordsDidChange()
		if unseenCount != previousUnseenCount {
			Task {
				await self.schedulePending(self.state.pendingDrafts)
			}
		}
	}

	func setRead(_ isRead: Bool, recordIDs: [String]) {
		let ids = Set(recordIDs)
		let changed = records.filter { ids.contains($0.id) && ($0.isRead != isRead || (isRead && !$0.isSeen)) }
		guard !changed.isEmpty else {
			return
		}
		updateRecords { records in
			for index in records.indices where ids.contains(records[index].id) {
				records[index].isRead = isRead
				if isRead {
					records[index].isSeen = true
				}
			}
		}
		if isRead {
			removeDelivered(changed)
		}
	}

	/// The unread records whose stories the reader has just opened (their
	/// lead articles are among `openedArticleIDs`) become read: a record of
	/// one story at once, one of several once each is opened or gone.
	func markRecordsRead(openedArticleIDs: Set<String>, accountID: String) {
		let unreadStoryIDs = Set(records.filter { !$0.isRead }.flatMap(\.storyIDs))
		guard !unreadStoryIDs.isEmpty else {
			return
		}
		let coordinator = StoryCoordinator.shared
		let activeAccountIDs = StoryFeedKind.activeAccountIDs
		var openedStoryIDs = Set<String>()
		for storyID in unreadStoryIDs {
			guard let story = story(withID: storyID), let leadMember = StoryFeedKind.leadMember(of: story, activeAccountIDs: activeAccountIDs) else {
				continue
			}
			if leadMember.accountID == accountID && openedArticleIDs.contains(leadMember.articleID) && coordinator.isOpened(story) {
				openedStoryIDs.insert(storyID)
			}
		}
		let recordIDs = StoryNotificationRecords.recordIDsRead(byOpening: openedStoryIDs, in: records) { storyID in
			self.story(withID: storyID).map { coordinator.isOpened($0) }
		}
		setRead(true, recordIDs: recordIDs)
	}

	func markSeen(recordID: String) {
		updateRecords { records in
			if let index = records.firstIndex(where: { $0.id == recordID }) {
				records[index].isSeen = true
			}
		}
	}

	func recordsDidChange() {
		saveArchiveIfNeeded()
		updateBadge()
		NotificationCenter.default.post(name: .StoryNotificationsDidChange, object: self)
	}

	func settingsDidChange() {
		NotificationCenter.default.post(name: .StoryNotificationsDidChange, object: self)
		Task {
			await self.evaluateNow()
		}
	}

	// MARK: System notifications

	static var isAppActive: Bool {
#if os(macOS)
		NSApplication.shared.isActive
#else
		UIApplication.shared.applicationState == .active
#endif
	}

	/// `date` nil sends it now; otherwise the system delivers it then, whether or not the app is running.
	func request(for draft: StoryNotificationDraft, at date: Date?, badge: Int) -> UNNotificationRequest {
		let text = StoryNotificationStrings.text(for: draft.wording)
		let content = UNMutableNotificationContent()
		content.title = text.title
		if !text.headline.isEmpty {
			content.subtitle = text.headline
		}
		if let detail = text.detail {
			content.body = detail
		}
		content.sound = UNNotificationSound.default
		content.categoryIdentifier = Self.categoryIdentifier
		content.threadIdentifier = Self.identifierPrefix + draft.kind.rawValue
		content.userInfo = [Self.recordIDKey: draft.id]
		content.badge = NSNumber(value: badge)

		var trigger: UNNotificationTrigger?
		if let date {
			trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
		}
		return UNNotificationRequest(identifier: Self.identifierPrefix + draft.id, content: content, trigger: trigger)
	}

	/// Makes the pending system notifications match `drafts`: each one
	/// replaced (same identifier) when its content or badge changed, and
	/// those no longer wanted removed. Each carries the badge it will
	/// bring: the unseen count plus the pending ones due before it.
	func schedulePending(_ drafts: [StoryNotificationDraft]) async {
		let unseen = unseenCount
		var wanted = [String: ScheduledPending]()
		for (index, draft) in drafts.enumerated() {
			wanted[Self.identifierPrefix + draft.id] = ScheduledPending(draft: draft, badge: unseen + index + 1)
		}

		let unwantedIdentifiers = scheduledPending.keys.filter { wanted[$0] == nil }
		if !unwantedIdentifiers.isEmpty {
			UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Array(unwantedIdentifiers))
		}
		let changed = wanted.filter { scheduledPending[$0.key] != $0.value }
		scheduledPending = wanted
		for (_, scheduled) in changed.sorted(by: { $0.key < $1.key }) {
			await Self.add(request(for: scheduled.draft, at: scheduled.draft.date, badge: scheduled.badge))
		}
	}

	/// Removes the records' notifications from Notification Center.
	func removeDelivered(_ records: [StoryNotificationRecord]) {
		guard isStarted, !Platform.isRunningUnitTests, !records.isEmpty else {
			return
		}
		UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: records.map { Self.requestIdentifier(for: $0) })
	}

	/// Removes every delivered story notification from Notification Center; per-feed article notifications stay.
	func removeAllDeliveredStoryNotifications() {
		guard isStarted, !Platform.isRunningUnitTests else {
			return
		}
		Task {
			let identifiers = await Self.deliveredRequestIdentifiers().filter { Self.isStoryNotification(identifier: $0) }
			if !identifiers.isEmpty {
				UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
			}
		}
	}

	/// At launch: removes pending story notifications the bookkeeping no
	/// longer has (a file that could not be read, for one). The rest are
	/// scheduled again by the first evaluation.
	func removeUnknownPendingRequests() async {
		let knownIdentifiers = Set(state.pendingDrafts.map { Self.identifierPrefix + $0.id })
		let identifiers = await Self.pendingRequestIdentifiers()
		let unknownIdentifiers = identifiers.filter { Self.isStoryNotification(identifier: $0) && !knownIdentifiers.contains($0) }
		if !unknownIdentifiers.isEmpty {
			UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: unknownIdentifiers)
		}
	}

	func refreshAuthorizationStatus() async {
		let status = await Self.currentAuthorizationStatus()
		if status != authorizationStatus {
			authorizationStatus = status
			NotificationCenter.default.post(name: .StoryNotificationsDidChange, object: self)
		}
	}

	static func isAllowed(_ status: UNAuthorizationStatus) -> Bool {
		switch status {
		case .authorized, .provisional:
			return true
		case .notDetermined, .denied:
			return false
#if os(iOS)
		case .ephemeral:
			return true
#endif
		@unknown default:
			return false
		}
	}

	static func add(_ request: UNNotificationRequest) async {
		let logger = Self.logger
		await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
			UNUserNotificationCenter.current().add(request) { error in
				if let error {
					logger.error("StoryNotificationCenter: could not add a notification: \(error.localizedDescription, privacy: .public)")
				}
				continuation.resume()
			}
		}
	}

	nonisolated static func pendingRequestIdentifiers() async -> [String] {
		await withCheckedContinuation { continuation in
			UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
				continuation.resume(returning: requests.map(\.identifier))
			}
		}
	}

	nonisolated static func deliveredRequestIdentifiers() async -> [String] {
		await withCheckedContinuation { continuation in
			UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
				continuation.resume(returning: notifications.map(\.request.identifier))
			}
		}
	}

	nonisolated static func currentAuthorizationStatus() async -> UNAuthorizationStatus {
		await withCheckedContinuation { continuation in
			UNUserNotificationCenter.current().getNotificationSettings { notificationSettings in
				continuation.resume(returning: notificationSettings.authorizationStatus)
			}
		}
	}

	nonisolated static func requestAuthorization() async -> Bool {
		await withCheckedContinuation { continuation in
			UNUserNotificationCenter.current().requestAuthorization(options: [.badge, .sound, .alert]) { granted, _ in
				continuation.resume(returning: granted)
			}
		}
	}

	// MARK: Settings

	static func loadSettings() -> StoryNotificationSettings {
		let defaults = UserDefaults.standard
		var settings = StoryNotificationSettings()
		for kind in StoryNotificationKind.allCases where kind != .digest {
			if defaults.object(forKey: Key.enabledPrefix + kind.rawValue) != nil {
				if defaults.bool(forKey: Key.enabledPrefix + kind.rawValue) {
					settings.enabledKinds.insert(kind)
				} else {
					settings.enabledKinds.remove(kind)
				}
			}
			if defaults.object(forKey: Key.cooldownPrefix + kind.rawValue) != nil, let cooldown = StoryNotificationCooldown(rawValue: defaults.integer(forKey: Key.cooldownPrefix + kind.rawValue)) {
				settings.cooldowns[kind] = cooldown
			}
		}
		if defaults.object(forKey: Key.digestHour) != nil {
			settings.digestTime = DateComponents(hour: defaults.integer(forKey: Key.digestHour), minute: defaults.integer(forKey: Key.digestMinute))
		}
		if let rawLevels = defaults.dictionary(forKey: Key.topicLevels) as? [String: String] {
			for (topicID, rawLevel) in rawLevels {
				if let level = TopicNotificationLevel(rawValue: rawLevel), level != .none {
					settings.topicLevels[topicID] = level
				}
			}
		}
		return settings
	}

	func saveTopicLevels() {
		let rawLevels = settings.topicLevels.mapValues(\.rawValue)
		if rawLevels.isEmpty {
			UserDefaults.standard.removeObject(forKey: Key.topicLevels)
		} else {
			UserDefaults.standard.set(rawLevels, forKey: Key.topicLevels)
		}
	}

	// MARK: File

	static var fileURL: URL {
		AppConfig.dataFolder.appendingPathComponent(fileName)
	}

	/// A file that cannot be read is kept aside, and the bookkeeping starts
	/// again: the next evaluation records what qualifies without notifying.
	func loadArchive() {
		let url = Self.fileURL
		guard FileManager.default.fileExists(atPath: url.path) else {
			return
		}
		do {
			let archive = try StoryNotificationArchive.decoded(from: Data(contentsOf: url), now: Date())
			records = archive.records
			state = archive.state
			savedArchive = archive
		} catch {
			Self.logger.error("StoryNotificationCenter: could not read \(Self.fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
			let unreadableURL = AppConfig.dataFolder.appendingPathComponent(Self.unreadableFileName)
			try? FileManager.default.removeItem(at: unreadableURL)
			try? FileManager.default.moveItem(at: url, to: unreadableURL)
		}
	}

	func saveArchiveIfNeeded() {
		let archive = StoryNotificationArchive(records: records, state: state)
		guard archive != savedArchive else {
			return
		}
		do {
			try archive.encoded().write(to: Self.fileURL, options: .atomic)
			savedArchive = archive
		} catch {
			Self.logger.error("StoryNotificationCenter: could not write \(Self.fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
		}
	}
}
