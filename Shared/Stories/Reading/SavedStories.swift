//
//  SavedStories.swift
//  Wireloom
//
//  The stories the reader saved (Technotes/ReadingModel.md, Saved stories).
//  The saves are kept in SavedStories.json in the data folder (StoryKit's
//  SavedStoriesState) and reach the reader's other devices as stars:
//
//  - Saving stars the story's lead article through the account, so it syncs.
//    Unsaving unstars it, unless it was starred before the save.
//  - A star that arrives by sync on an article of a story with two or more
//    sources saves that story here. A star whose article is in no such story
//    yet waits for it for a week.
//  - Unstarring a starred-for-save article anywhere (here, in Starred, or on
//    another device) unsaves the story.
//
//  A save belongs to the story: it stays when the lead article changes, and
//  follows the story when it merges into another. Saved stories are never
//  deleted for age (StoryProcessor's retained stories).
//

import Foundation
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
	/// Stars that arrived by sync before their article was in a story with two
	/// or more sources, with when they arrived.
	@ObservationIgnored private var pendingSyncedStars = [ArticleKey: Date]()

	private static let file = StoryReadingFile<SavedStoriesState>(fileName: "SavedStories.json")
	private static let pendingSyncedStarLifetime: TimeInterval = 7 * 24 * 60 * 60

	init() {
		state = Self.file.load() ?? SavedStoriesState()
	}

	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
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

	/// Saving stars the story's lead article; unsaving unstars the articles
	/// this app starred for the save.
	func setSaved(_ isSaved: Bool, for story: Story) {
		if isSaved {
			save(story)
		} else {
			unsave(storyID: story.id, keepingStarOf: nil)
		}
	}

	func notifiesOfUpdates(_ story: Story) -> Bool {
		_ = revision
		return state.record(forStoryID: story.id)?.notifiesOfUpdates ?? false
	}

	/// Does nothing unless the story is saved. Unsaving forgets it.
	func setNotifiesOfUpdates(_ notifies: Bool, for story: Story) {
		guard state.setNotifiesOfUpdates(notifies, storyID: story.id) else {
			return
		}
		didChange(savedStoryIDsChanged: false)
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
		guard state.markSeen(story) else {
			return
		}
		didChange(savedStoryIDsChanged: false)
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
	/// `StoriesDidChange`.
	func storiesDidChange() {
		guard isStarted else {
			return
		}
		let coordinator = StoryCoordinator.shared
		let now = Date()
		let savedStoryIDsBefore = state.savedStoryIDs
		var changed = state.update(storyWithID: { coordinator.story(withID: $0) }, storyContaining: { coordinator.storyContaining($0) }, now: now)
		changed = savePendingSyncedStars(now: now) || changed
		if changed {
			didChange(savedStoryIDsChanged: state.savedStoryIDs != savedStoryIDsBefore)
		}
	}

	// MARK: - Notifications

	@objc func statusesDidChange(_ note: Notification) {
		guard let account = note.object as? Account,
			  let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String>,
			  let statusKey = note.userInfo?[Account.UserInfoKey.statusKey] as? ArticleStatus.Key,
			  let flag = note.userInfo?[Account.UserInfoKey.statusFlag] as? Bool else {
			return
		}
		let articleKeys = articleIDs.map { ArticleKey(accountID: account.accountID, articleID: $0) }
		switch (statusKey, flag) {
		case (.starred, false):
			starsWereRemoved(articleKeys)
		case (.starred, true):
			let isFromSyncService = note.userInfo?[Account.UserInfoKey.isFromSyncService] as? Bool ?? false
			if isFromSyncService {
				starsArrived(articleKeys)
			}
		case (.read, true):
			articlesWereRead(articleKeys)
		default:
			break
		}
	}
}

private extension SavedStories {

	func save(_ story: Story) {
		var starredArticleKeys = Set<ArticleKey>()
		var articleKeysStarredForSave = Set<ArticleKey>()
		if let leadMember = StoryFeedKind.leadMember(of: story, activeAccountIDs: StoryFeedKind.activeAccountIDs) {
			let leadKey = leadMember.id
			starredArticleKeys.insert(leadKey)
			if !isStarred(leadKey) {
				articleKeysStarredForSave.insert(leadKey)
			}
		}
		let savedStoryIDsBefore = state.savedStoryIDs
		guard state.save(story, starredArticleKeys: starredArticleKeys, articleKeysStarredForSave: articleKeysStarredForSave, now: Date()) else {
			return
		}
		// The record is in place first, so the star's own notification finds the story already saved.
		setStarred(true, articleKeys: articleKeysStarredForSave)
		didChange(savedStoryIDsChanged: state.savedStoryIDs != savedStoryIDsBefore)
	}

	/// Unsaves, and unstars what was starred for the save, except `keptArticleKey`,
	/// whose star the reader has just removed.
	func unsave(storyID: String, keepingStarOf keptArticleKey: ArticleKey?) {
		guard let record = state.unsave(storyID: storyID) else {
			return
		}
		var articleKeysToUnstar = record.articleKeysStarredForSave
		if let keptArticleKey {
			articleKeysToUnstar.remove(keptArticleKey)
		}
		setStarred(false, articleKeys: articleKeysToUnstar)
		didChange(savedStoryIDsChanged: true)
	}

	func starsWereRemoved(_ articleKeys: [ArticleKey]) {
		for articleKey in articleKeys {
			pendingSyncedStars[articleKey] = nil
			if let storyID = state.storyID(starredFor: articleKey) {
				unsave(storyID: storyID, keepingStarOf: articleKey)
			}
		}
	}

	/// Stars from another device save the stories their articles are in. The
	/// star counts as made for the save, so unsaving here unstars it.
	func starsArrived(_ articleKeys: [ArticleKey]) {
		let now = Date()
		for articleKey in articleKeys {
			pendingSyncedStars[articleKey] = now
		}
		guard savePendingSyncedStars(now: now) else {
			return
		}
		didChange(savedStoryIDsChanged: true)
	}

	/// Saves the stories of the waiting synced stars whose articles are now in
	/// a story with two or more sources, and forgets stars that waited too long.
	/// Returns true when anything was saved.
	func savePendingSyncedStars(now: Date) -> Bool {
		guard !pendingSyncedStars.isEmpty else {
			return false
		}
		let coordinator = StoryCoordinator.shared
		var changed = false
		for (articleKey, arrivalDate) in pendingSyncedStars {
			if let story = coordinator.storyContaining(articleKey), story.sourceCount > 1 {
				pendingSyncedStars[articleKey] = nil
				if state.save(story, starredArticleKeys: [articleKey], articleKeysStarredForSave: [articleKey], now: now) {
					changed = true
				}
			} else if now.timeIntervalSince(arrivalDate) > Self.pendingSyncedStarLifetime {
				pendingSyncedStars[articleKey] = nil
			}
		}
		return changed
	}

	/// Reading a saved story's lead article means its sources have been seen.
	func articlesWereRead(_ articleKeys: [ArticleKey]) {
		guard !state.isEmpty else {
			return
		}
		let coordinator = StoryCoordinator.shared
		let activeAccountIDs = StoryFeedKind.activeAccountIDs
		var changed = false
		for articleKey in articleKeys {
			guard let story = coordinator.storyContaining(articleKey), state.isSaved(storyID: story.id) else {
				continue
			}
			guard StoryFeedKind.leadMember(of: story, activeAccountIDs: activeAccountIDs)?.id == articleKey else {
				continue
			}
			if state.markSeen(story) {
				changed = true
			}
		}
		if changed {
			didChange(savedStoryIDsChanged: false)
		}
	}

	func isStarred(_ articleKey: ArticleKey) -> Bool {
		guard let account = AccountManager.shared.existingAccount(accountID: articleKey.accountID) else {
			return false
		}
		return account.fetchArticles(.articleIDs([articleKey.articleID])).first?.status.starred ?? false
	}

	/// Stars or unstars through the accounts, so the change syncs.
	func setStarred(_ starred: Bool, articleKeys: Set<ArticleKey>) {
		guard !articleKeys.isEmpty else {
			return
		}
		var articleIDsByAccountID = [String: Set<String>]()
		for articleKey in articleKeys {
			articleIDsByAccountID[articleKey.accountID, default: []].insert(articleKey.articleID)
		}
		markArticleIDs(articleIDsByAccountID, statusKey: .starred, flag: starred)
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

	func didChange(savedStoryIDsChanged: Bool) {
		revision += 1
		Self.file.save(state)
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
