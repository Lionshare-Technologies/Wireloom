//
//  FeedHealthStore.swift
//  Wireloom
//
//  Every feed’s health, for the Feeds tab’s list and the feed inspector
//  (Technotes/SubscriptionsHealth.md, PrePublishDesign.md section 5.3).
//  Health is measured by `SubscriptionsViewModel`, once for all feeds and
//  off the main actor; this keeps the result in dictionaries so a cell can
//  look its feed up when it configures, and never measures anything itself.
//
//  The view model observes changes only while something on screen shows
//  health (`addClient()` to `removeClient()`). Changes that happen in
//  between are noted, and bring one refresh the next time a client arrives.
//

import Foundation
import Observation
import Account
import StoryKit
import StoriesDatabase

extension Notification.Name {
	/// Posted on the main actor when `FeedHealthStore` has new health for the feeds.
	static let feedHealthDidChange = Notification.Name("WireloomFeedHealthDidChange")
}

@MainActor final class FeedHealthStore: NSObject {

	static let shared = FeedHealthStore()

	/// False until the first measurement finishes: until then nothing is known about any feed.
	private(set) var hasLoaded = false

	private let viewModel = SubscriptionsViewModel()
	private var rowsByFeedKey = [FeedKey: SubscriptionRow]()
	private var rowsByLevel = [FeedHealthLevel: [SubscriptionRow]]()
	private var worstHealthByFolder = [ObjectIdentifier: FeedHealthLevel]()

	private var clientCount = 0
	/// True when feeds, accounts or Reader View outcomes changed while no client was watching.
	private var isStale = false
	private var isTrackingViewModel = false

	private override init() {
		super.init()
		let center = NotificationCenter.default
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .ChildrenDidChange, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .AccountRefreshDidFinish, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .UserDidAddAccount, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .UserDidDeleteAccount, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .AccountStateDidChange, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .DisplayNameDidChange, object: nil)
		center.addObserver(self, selector: #selector(noteChange(_:)), name: .readerViewOutcomeDidChange, object: nil)
		center.addObserver(self, selector: #selector(noteFeedSettingChange(_:)), name: .feedSettingDidChange, object: nil)
	}

	// MARK: - Clients

	/// Call when a screen that shows health appears. Balance with `removeClient()`.
	func addClient() {
		clientCount += 1
		guard clientCount == 1 else {
			return
		}
		trackViewModelIfNeeded()
		viewModel.startObserving()
		if !hasLoaded || isStale {
			isStale = false
			Task {
				await viewModel.refresh()
			}
		}
	}

	/// Call when that screen disappears.
	func removeClient() {
		guard clientCount > 0 else {
			return
		}
		clientCount -= 1
		if clientCount == 0 {
			viewModel.stopObserving()
		}
	}

	// MARK: - Lookup

	/// The feed’s measurements. Nil until loaded, and for a feed added since.
	func row(for feed: Feed) -> SubscriptionRow? {
		guard let accountID = feed.account?.accountID else {
			return nil
		}
		return rowsByFeedKey[FeedKey(accountID: accountID, feedID: feed.feedID)]
	}

	/// The feed’s health. Nil until loaded, and for a feed added since.
	func health(for feed: Feed) -> FeedHealthLevel? {
		row(for: feed)?.health
	}

	/// The worst health among the folder’s feeds. Nil when every feed is Healthy or nothing is known yet.
	func worstHealth(in folder: Folder) -> FeedHealthLevel? {
		worstHealthByFolder[ObjectIdentifier(folder)]
	}

	/// The feeds at this level, across accounts, sorted by name.
	func rows(at level: FeedHealthLevel) -> [SubscriptionRow] {
		rowsByLevel[level] ?? []
	}

	func count(at level: FeedHealthLevel) -> Int {
		rowsByLevel[level]?.count ?? 0
	}

	// MARK: - Notifications

	@objc func noteChange(_ notification: Notification) {
		if clientCount == 0 {
			isStale = true
		}
	}

	@objc func noteFeedSettingChange(_ notification: Notification) {
		guard clientCount == 0, let key = notification.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey else {
			return
		}
		switch key {
		case .leanLabel, .editedName, .homePageURL:
			isStale = true
		default:
			break
		}
	}
}

// MARK: - Private

private extension FeedHealthStore {

	/// Observation fires once per registration, so each change registers again.
	func trackViewModelIfNeeded() {
		guard !isTrackingViewModel else {
			return
		}
		isTrackingViewModel = true
		withObservationTracking({
			_ = viewModel.rows
			_ = viewModel.isLoading
		}, onChange: { [weak self] in
			Task { @MainActor in
				self?.viewModelDidChange()
			}
		})
	}

	func viewModelDidChange() {
		isTrackingViewModel = false
		trackViewModelIfNeeded()
		guard !viewModel.isLoading else {
			return
		}
		rebuildLookup()
	}

	func rebuildLookup() {
		// The view model’s filter stays on All, so its rows are every feed.
		let rows = viewModel.rows

		var newRowsByFeedKey = [FeedKey: SubscriptionRow](minimumCapacity: rows.count)
		var newRowsByLevel = [FeedHealthLevel: [SubscriptionRow]]()
		for row in rows {
			newRowsByFeedKey[row.feedKey] = row
			newRowsByLevel[row.health, default: []].append(row)
		}
		for level in FeedHealthLevel.allCases {
			newRowsByLevel[level]?.sort { $0.feedName.localizedStandardCompare($1.feedName) == .orderedAscending }
		}

		rowsByFeedKey = newRowsByFeedKey
		rowsByLevel = newRowsByLevel
		worstHealthByFolder = makeWorstHealthByFolder()
		hasLoaded = true

		NotificationCenter.default.post(name: .feedHealthDidChange, object: self)
	}

	func makeWorstHealthByFolder() -> [ObjectIdentifier: FeedHealthLevel] {
		var worstByFolder = [ObjectIdentifier: FeedHealthLevel]()
		for account in AccountManager.shared.activeAccounts {
			for folder in account.folders ?? [] {
				if let worst = worstHealth(amongFeedsIn: folder, accountID: account.accountID) {
					worstByFolder[ObjectIdentifier(folder)] = worst
				}
			}
		}
		return worstByFolder
	}

	func worstHealth(amongFeedsIn folder: Folder, accountID: String) -> FeedHealthLevel? {
		var worst: FeedHealthLevel?
		for feed in folder.topLevelFeeds {
			guard let level = rowsByFeedKey[FeedKey(accountID: accountID, feedID: feed.feedID)]?.health, level != .healthy else {
				continue
			}
			worst = min(worst ?? level, level)
		}
		return worst
	}
}
