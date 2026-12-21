//
//  StoryOpenedState.swift
//  Wireloom
//
//  Whether the reader has opened a story: its lead article, the article its
//  row shows (`StoryFeedKind.leadMember(of:activeAccountIDs:)`), is read.
//  Opened stories are dimmed in Stories and Coverage Gaps, hidden by Hide
//  Opened, and never new. Technotes/ReadingModel.md.
//
//  Answers come from each active account's unread article IDs, kept in
//  memory: read once at start, then changed article by article as statuses
//  change, and read again when articles arrive or accounts change.
//

import Foundation
import Articles
import Account
import StoryKit

extension StoryCoordinator {

	/// True when the story's lead article is read. False until the accounts'
	/// unread articles have been read once after launch. Cheap: one set lookup,
	/// kept per story until the stories or statuses change.
	func isOpened(_ story: Story) -> Bool {
		StoryOpenedState.shared.isOpened(story)
	}
}

@MainActor final class StoryOpenedState {

	static let shared = StoryOpenedState()

	/// Goes up whenever an answer may have changed.
	private(set) var revision = 0

	private var isStarted = false
	/// True once the unread articles have been read after launch; until then nothing is opened.
	private(set) var hasLoaded = false
	private var isLoading = false
	private var needsReload = false
	private var unreadArticleIDsByAccountID = [String: Set<String>]()
	private var activeAccountIDs = Set<String>()
	private var openedByStoryID = [String: Bool]()
	private var cachedSnapshotVersion = -1
	private var cachedRevision = -1

	func start() {
		guard !isStarted else {
			return
		}
		isStarted = true
		NotificationCenter.default.addObserver(self, selector: #selector(statusesDidChange(_:)), name: .StatusesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(articlesDidArrive(_:)), name: .AccountDidDownloadArticles, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .AccountStateDidChange, object: nil)
		reload()
	}

	func isOpened(_ story: Story) -> Bool {
		let snapshotVersion = StoryCoordinator.shared.snapshotVersion
		if cachedSnapshotVersion != snapshotVersion || cachedRevision != revision {
			openedByStoryID.removeAll(keepingCapacity: true)
			cachedSnapshotVersion = snapshotVersion
			cachedRevision = revision
		}
		if let cached = openedByStoryID[story.id] {
			return cached
		}
		let opened = isLeadArticleRead(story)
		openedByStoryID[story.id] = opened
		return opened
	}

	// MARK: - Notifications

	@objc func statusesDidChange(_ note: Notification) {
		guard let account = note.object as? Account, let articleIDs = note.userInfo?[Account.UserInfoKey.articleIDs] as? Set<String> else {
			return
		}
		// Statuses created without a key, or a change this cannot apply: read the account again.
		guard let statusKey = note.userInfo?[Account.UserInfoKey.statusKey] as? ArticleStatus.Key, let flag = note.userInfo?[Account.UserInfoKey.statusFlag] as? Bool else {
			reload()
			return
		}
		guard statusKey == .read, hasLoaded else {
			return
		}
		if isLoading {
			// The read under way may or may not include this change.
			needsReload = true
		}
		var unreadArticleIDs = unreadArticleIDsByAccountID[account.accountID] ?? Set<String>()
		if flag {
			unreadArticleIDs.subtract(articleIDs)
		} else {
			unreadArticleIDs.formUnion(articleIDs)
		}
		unreadArticleIDsByAccountID[account.accountID] = unreadArticleIDs
		didChange()
	}

	@objc func articlesDidArrive(_ note: Notification) {
		reload()
	}

	@objc func accountsDidChange(_ note: Notification) {
		reload()
	}
}

private extension StoryOpenedState {

	func isLeadArticleRead(_ story: Story) -> Bool {
		guard hasLoaded, let leadMember = StoryFeedKind.leadMember(of: story, activeAccountIDs: activeAccountIDs) else {
			return false
		}
		guard let unreadArticleIDs = unreadArticleIDsByAccountID[leadMember.accountID] else {
			return false
		}
		return !unreadArticleIDs.contains(leadMember.articleID)
	}

	/// Reads every active account's unread article IDs. One read at a time;
	/// a request during a read reads again afterwards.
	func reload() {
		guard isStarted else {
			return
		}
		guard !isLoading else {
			needsReload = true
			return
		}
		isLoading = true
		let accounts = AccountManager.shared.activeAccounts
		Task {
			var unreadArticleIDsByAccountID = [String: Set<String>]()
			for account in accounts {
				unreadArticleIDsByAccountID[account.accountID] = await account.fetchUnreadArticleIDsAsync()
			}
			self.unreadArticleIDsByAccountID = unreadArticleIDsByAccountID
			self.activeAccountIDs = Set(accounts.map { $0.accountID })
			self.hasLoaded = true
			self.isLoading = false
			self.didChange()
			if self.needsReload {
				self.needsReload = false
				self.reload()
			}
		}
	}

	func didChange() {
		revision += 1
		StoryListVisits.shared.inputsDidChange()
	}
}
