//
//  SavedStories.swift
//  Wireloom
//
//  The stories the reader saved (Technotes/ReadingModel.md, Saved stories).
//  The saves are kept in SavedStories.json in the data folder (StoryKit's
//  SavedStoriesState). A star is only a star: saving stars nothing, and no
//  star saves or unsaves a story.
//
//  Saves reach the reader's other devices through iCloud key-value storage,
//  only while the app has an iCloud account, as topics do (TopicStore). Each
//  save is a record naming a few of its story's articles, by feed URL and
//  article ID, since story IDs differ between devices; each device saves the
//  stories of its own that hold them. Notify Me of Updates stays per device.
//
//  A save belongs to the story: it stays when the lead article changes, and
//  follows the story when it merges into another. Saved stories are never
//  deleted for age (StoryProcessor's retained stories), and the accounts'
//  article cleanup keeps their articles (Account.setProtectedArticleIDs).
//

import Foundation
import os
import RSCore
import Articles
import Account
import StoryKit
import StoriesDatabase

@MainActor @Observable final class SavedStories {

	static let shared = SavedStories()

	/// Goes up on every change; SwiftUI views that read anything here follow it.
	private(set) var revision = 0

	@ObservationIgnored private var state: SavedStoriesState
	@ObservationIgnored private var isStarted = false
	@ObservationIgnored private var cachedSavedStories: (snapshotVersion: Int, revision: Int, stories: [Story])?
	/// The stories indexed by their articles, for finding synced saves' stories.
	@ObservationIgnored private var cachedIndex: (snapshotVersion: Int, index: SavedStoryIndex)?
	/// Set while saves sync: the app has an iCloud account and is not running unit tests.
	@ObservationIgnored private var cloudStore: SavedStoriesCloudStore?
	/// What the accounts were last told to keep.
	@ObservationIgnored private var protectedArticleIDsByAccountID = [String: Set<String>]()

	private static let file = StoryReadingFile<SavedStoriesState>(fileName: "SavedStories.json")
	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "SavedStories")

	init() {
		state = Self.file.load() ?? SavedStoriesState()
	}

	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		updateCloudSync()
	}

	// MARK: - Protected articles

	/// The app delegates call this first, before `AccountManager.shared` is
	/// used: each account then knows the articles of saved stories before its
	/// startup cleanup, and cleanup never deletes them.
	static func protectArticlesFromCleanup() {
		Account.protectedArticleIDsProvider = { accountID in
			SavedStories.shared.protectedArticleIDs(accountID: accountID)
		}
	}

	/// The account's articles in saved stories, which its cleanup keeps.
	func protectedArticleIDs(accountID: String) -> Set<String> {
		state.protectedArticleIDsByAccountID[accountID] ?? []
	}

	// MARK: - API

	/// Every saved story the stories database holds, newest activity first,
	/// whatever its age or number of sources.
	var savedStories: [Story] {
		_ = revision
		let snapshotVersion = StoryCoordinator.shared.snapshotVersion
		if let cachedSavedStories, cachedSavedStories.snapshotVersion == snapshotVersion, cachedSavedStories.revision == revision {
			return cachedSavedStories.stories
		}
		let coordinator = StoryCoordinator.shared
		let stories = state.savedStoryIDs.compactMap { coordinator.story(withID: $0) }.sorted { lhs, rhs in
			if lhs.endDate != rhs.endDate {
				return lhs.endDate > rhs.endDate
			}
			return lhs.id < rhs.id
		}
		cachedSavedStories = (snapshotVersion: snapshotVersion, revision: revision, stories: stories)
		return stories
	}

	var savedStoryIDs: Set<String> {
		_ = revision
		return state.savedStoryIDs
	}

	func isSaved(_ story: Story) -> Bool {
		isSaved(storyID: story.id)
	}

	func isSaved(storyID: String) -> Bool {
		_ = revision
		return state.isSaved(storyID: storyID)
	}

	/// Saves or unsaves the story, here and, while saves sync, on the
	/// reader's other devices. Stars nothing.
	func setSaved(_ isSaved: Bool, for story: Story) {
		let now = Date()
		if isSaved {
			let lead = StoryFeedKind.leadMember(of: story, activeAccountIDs: StoryFeedKind.activeAccountIDs)
			change { $0.save(story, lead: lead, now: now) }
		} else {
			let lookup = makeLookup()
			change { $0.unsave(storyID: story.id, lookup: lookup, now: now) }
		}
	}

	func notifiesOfUpdates(_ story: Story) -> Bool {
		_ = revision
		return state.record(forStoryID: story.id)?.notifiesOfUpdates ?? false
	}

	/// Does nothing unless the story is saved. Unsaving forgets it.
	func setNotifiesOfUpdates(_ notifies: Bool, for story: Story) {
		guard change({ $0.setNotifiesOfUpdates(notifies, storyID: story.id) }) else {
			return
		}
		if notifies {
			// The system asks only the first time; after that this changes nothing.
			Task { @MainActor in
				_ = await StoryNotificationCenter.shared.requestAuthorizationIfNeeded()
			}
		}
	}

	/// True when the story is saved and has a source the reader had not seen
	/// in it when they last opened it (or saved it).
	func hasUpdate(_ story: Story) -> Bool {
		_ = revision
		return state.record(forStoryID: story.id)?.hasUpdate(story) ?? false
	}

	/// The story was opened: its sources are seen. Reading the story's lead
	/// article anywhere does this too.
	func markUpdateSeen(_ story: Story) {
		change { $0.markSeen(story) }
	}

	/// The names of the sources that joined the saved story after `date`,
	/// earliest first: for a notification's wording. Empty when not saved.
	func newSourceNames(since date: Date, in story: Story) -> [String] {
		guard let record = state.record(forStoryID: story.id) else {
			return []
		}
		let sourceIDs = record.sourceIDs(firstSeenAfter: date).filter { story.feedIDs.contains($0) }
		guard !sourceIDs.isEmpty else {
			return []
		}
		let namesBySourceID = sourceNamesBySourceID()
		return sourceIDs.compactMap { namesBySourceID[$0] }
	}

	// MARK: - Stories

	/// Called by `StoryCoordinator` when the stories change, before it posts
	/// `StoriesDidChange`. Saves follow their stories, and synced saves that
	/// were waiting for their articles find them.
	func storiesDidChange() {
		guard isStarted else {
			return
		}
		let lookup = makeLookup()
		let now = Date()
		change { $0.update(lookup: lookup, now: now) }
	}

	// MARK: - Notifications

	@objc func statusesDidChange(_ note: Notification) {
		guard let account = note.object as? Account,
			  let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String>,
			  let statusKey = note.userInfo?[Account.UserInfoKey.statusKey] as? ArticleStatus.Key,
			  let flag = note.userInfo?[Account.UserInfoKey.statusFlag] as? Bool else {
			return
		}
		guard statusKey == .read, flag else {
			return
		}
		articlesWereRead(articleIDs.map { ArticleKey(accountID: account.accountID, articleID: $0) })
	}

	/// Sync starts when the iCloud account is added and stops when it is deleted.
	@objc func accountsDidChange(_ note: Notification) {
		updateCloudSync()
	}
}

extension SavedStories: CloudKeyValueStoreObserver {

	func cloudKeyValueStoreDidChange(reason: Int, changedKeys: [String]?) {
		// A notification sent before sync stopped.
		guard cloudStore != nil else {
			return
		}
		switch reason {
		case NSUbiquitousKeyValueStoreServerChange, NSUbiquitousKeyValueStoreInitialSyncChange:
			if !state.hasSyncedWithAccount {
				state.hasSyncedWithAccount = true
				Self.file.save(state)
			}
			// Only topics changed (the store is shared with them).
			if reason == NSUbiquitousKeyValueStoreServerChange, let changedKeys, !changedKeys.contains(where: SavedStoryKeyValueFormat.isSavedStoryKey) {
				return
			}
		case NSUbiquitousKeyValueStoreQuotaViolationChange:
			cloudStore?.suspendWriting()
		case NSUbiquitousKeyValueStoreAccountChange:
			// The store now holds another account's records, or none. What is
			// on this device stays; records from before the change are not
			// sent to the new account. As for topics.
			Self.logger.info("SavedStories: the iCloud account changed")
			state.accountDidChange(now: Date())
			Self.file.save(state)
		default:
			break
		}
		mergeFromCloud()
	}
}

private extension SavedStories {

	/// Makes a change to the saves; when it changed anything, saves the file,
	/// tells observers, and (unless `pushes` is false) sends the synced
	/// records that changed. Returns what `body` returned.
	@discardableResult
	func change(pushes: Bool = true, _ body: (inout SavedStoriesState) -> Bool) -> Bool {
		let savedStoryIDsBefore = state.savedStoryIDs
		let syncRecordsBefore = state.syncRecords
		guard body(&state) else {
			return false
		}
		didChange(savedStoryIDsChanged: state.savedStoryIDs != savedStoryIDsBefore)
		if pushes && state.syncRecords != syncRecordsBefore {
			cloudStore?.push(state.pushableSyncRecords)
		}
		return true
	}

	/// How saves find this device's stories: by ID, by article, and synced
	/// saves by the feed URLs and article IDs they name. Made before a
	/// change, never inside one: it reads the state.
	func makeLookup(hasSyncRecords: Bool? = nil) -> SavedStoryLookup {
		let coordinator = StoryCoordinator.shared
		let index = savedStoryIndex(isNeeded: hasSyncRecords ?? !state.syncRecords.isEmpty)
		return SavedStoryLookup(storyWithID: { coordinator.story(withID: $0) }, storyContaining: { coordinator.storyContaining($0) }, storyIDsMatching: { index.storyIDs(matching: $0) })
	}

	/// Built once per change of the stories, and only while there are synced records.
	func savedStoryIndex(isNeeded: Bool) -> SavedStoryIndex {
		guard isNeeded else {
			return .empty
		}
		let coordinator = StoryCoordinator.shared
		let snapshotVersion = coordinator.snapshotVersion
		if let cachedIndex, cachedIndex.snapshotVersion == snapshotVersion {
			return cachedIndex.index
		}
		let index = SavedStoryIndex(stories: coordinator.snapshot.stories)
		cachedIndex = (snapshotVersion: snapshotVersion, index: index)
		return index
	}

	/// Reading a saved story's lead article means its sources have been seen.
	func articlesWereRead(_ articleKeys: [ArticleKey]) {
		guard !state.isEmpty else {
			return
		}
		let coordinator = StoryCoordinator.shared
		let activeAccountIDs = StoryFeedKind.activeAccountIDs
		var stories = [Story]()
		for articleKey in articleKeys {
			guard let story = coordinator.storyContaining(articleKey), state.isSaved(storyID: story.id) else {
				continue
			}
			guard StoryFeedKind.leadMember(of: story, activeAccountIDs: activeAccountIDs)?.id == articleKey else {
				continue
			}
			stories.append(story)
		}
		guard !stories.isEmpty else {
			return
		}
		change { state in
			var changed = false
			for story in stories {
				if state.markSeen(story) {
					changed = true
				}
			}
			return changed
		}
	}

	/// Display names of the reader's feeds by source ID (the feed's URL).
	func sourceNamesBySourceID() -> [String: String] {
		var namesBySourceID = [String: String]()
		for account in AccountManager.shared.activeAccounts {
			for feed in account.flattenedFeeds() {
				let sourceID = StoryCoordinator.sourceID(for: feed)
				if namesBySourceID[sourceID] == nil {
					namesBySourceID[sourceID] = feed.nameForDisplay
				}
			}
		}
		return namesBySourceID
	}

	// MARK: - iCloud

	/// Saves sync only while the app has an iCloud account. Without one, the
	/// key-value store is neither read nor written, and nothing listens to it.
	var shouldSync: Bool {
		!Platform.isRunningUnitTests && AccountManager.shared.hasiCloudAccount
	}

	/// Starts or stops sync to match `shouldSync`. Starting merges what
	/// iCloud has, sends what it lacks (saves made before are sent now), and
	/// listens for changes made on other devices. Stopping keeps everything
	/// on this device.
	func updateCloudSync() {
		if shouldSync {
			guard cloudStore == nil else {
				return
			}
			let cloudStore = SavedStoriesCloudStore()
			self.cloudStore = cloudStore
			Self.logger.info("SavedStories: saved story sync started")
			CloudKeyValueStore.shared.addObserver(self)
			cloudStore.synchronize()
			mergeFromCloud()
		} else {
			guard cloudStore != nil else {
				return
			}
			CloudKeyValueStore.shared.removeObserver(self)
			cloudStore = nil
			Self.logger.info("SavedStories: saved story sync stopped")
			// While stopped, the reader may sign in to another Apple Account;
			// what this device got from the last one is not sent to the next.
			state.accountDidChange(now: Date())
			Self.file.save(state)
		}
	}

	/// Merges the store's records into this device's, applies them to the
	/// stories, saves and shows any change, then writes to the store what it lacks.
	func mergeFromCloud() {
		guard let cloudStore else {
			return
		}
		let remote = cloudStore.remoteRecords()
		let now = Date()
		let lookup = makeLookup(hasSyncRecords: !state.syncRecords.isEmpty || !remote.isEmpty)
		change(pushes: false) { state in
			let merged = state.mergeSyncRecords(remote, now: now)
			let updated = state.update(lookup: lookup, now: now)
			return merged || updated
		}
		cloudStore.push(state.pushableSyncRecords)
	}

	/// Tells the accounts which articles to keep, when that changed: saves
	/// were made or removed, or saved stories gained articles.
	func updateProtectedArticles() {
		let articleIDsByAccountID = state.protectedArticleIDsByAccountID
		guard articleIDsByAccountID != protectedArticleIDsByAccountID else {
			return
		}
		protectedArticleIDsByAccountID = articleIDsByAccountID
		for account in AccountManager.shared.accounts {
			account.setProtectedArticleIDs(articleIDsByAccountID[account.accountID] ?? [])
		}
	}

	func didChange(savedStoryIDsChanged: Bool) {
		revision += 1
		Self.file.save(state)
		updateProtectedArticles()
		if savedStoryIDsChanged {
			StoryCoordinator.shared.savedStoryIDsDidChange()
		}
		StoryListVisits.shared.inputsDidChange()
		NotificationCenter.default.post(name: .SavedStoriesDidChange, object: self)
	}
}

extension StoryCoordinator {

	/// The story that holds the article, if any.
	func storyContaining(_ articleKey: ArticleKey) -> Story? {
		snapshot.story(containing: articleKey)
	}
}
