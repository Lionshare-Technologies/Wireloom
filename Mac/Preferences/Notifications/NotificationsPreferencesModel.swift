//
//  NotificationsPreferencesModel.swift
//  Wireloom
//
//  What the Notifications pane in Settings shows and does. The settings are
//  StoryNotificationCenter's; the model keeps a copy for the pane and reads
//  it again when the settings or the topics change, when a feed's setting changes, and
//  when the app becomes active, because the permission may have been
//  changed in System Settings.
//

import AppKit
import UserNotifications
import RSCore
import Account
import StoryKit

/// One feed in the Feeds That Always Notify sheet.
struct NotifyingFeedRow: Identifiable, Hashable {
	let accountID: String
	let feedID: String
	let name: String
	let isOn: Bool

	var id: String {
		accountID + "\n" + feedID
	}
}

/// One account's feeds in the Feeds That Always Notify sheet.
struct NotifyingFeedSection: Identifiable, Hashable {
	let accountID: String
	let accountName: String
	let rows: [NotifyingFeedRow]

	var id: String {
		accountID
	}
}

/// One followed topic in the Stories in Followed Topics sheet.
struct NotifyingTopicRow: Identifiable, Hashable {
	let id: String
	let name: String
	let level: TopicNotificationLevel
}

@MainActor @Observable final class NotificationsPreferencesModel {

	/// The kinds with a row each, in the pane's order.
	static let kinds: [StoryNotificationKind] = [.savedStoryUpdate, .followedTopics, .bigStory, .coverageGap]

	private static let defaultDigestHour = 7

	private(set) var enabledKinds = Set<StoryNotificationKind>()
	private(set) var cooldowns = [StoryNotificationKind: StoryNotificationCooldown]()
	/// Nil while the Morning Digest is off.
	private(set) var digestTime: DateComponents?
	private(set) var alwaysNotifyingFeedCount = 0
	private(set) var authorizationStatus: UNAuthorizationStatus
	private(set) var feedSections = [NotifyingFeedSection]()
	/// Every followed topic, in name order, with its notification setting.
	private(set) var topicRows = [NotifyingTopicRow]()
	/// How many followed topics notify.
	private(set) var notifyingTopicCount = 0

	var isShowingFeeds = false
	var isShowingTopics = false
	/// The alert of the feeds sheet, when a feed is turned on while the system has notifications off.
	var isShowingNotificationsOffAlert = false

	/// The time the field shows while the digest is off, and the time it is next turned on with.
	@ObservationIgnored private var lastDigestTime: DateComponents
	@ObservationIgnored private var isRefreshScheduled = false
	@ObservationIgnored private var scheduledRefreshIncludesPermission = false

	init() {
		var defaultDigestTime = DateComponents()
		defaultDigestTime.hour = Self.defaultDigestHour
		defaultDigestTime.minute = 0
		lastDigestTime = defaultDigestTime
		authorizationStatus = StoryNotificationCenter.shared.authorizationStatus

		readSettings()
		refreshAuthorizationStatus()

		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryNotificationsDidChange(_:)), name: .StoryNotificationsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryNotificationsDidChange(_:)), name: .TopicsDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .ChildrenDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .AccountStateDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleFeedsDidChange(_:)), name: .DisplayNameDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleApplicationDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
	}

	// MARK: API

	var notificationsAreOff: Bool {
		authorizationStatus == .denied
	}

	var digestIsOn: Bool {
		digestTime != nil
	}

	/// The digest's time today, for the time field. While the digest is off, the time it would be turned on with.
	var digestDate: Date {
		let time = digestTime ?? lastDigestTime
		let startOfToday = Calendar.current.startOfDay(for: Date())
		return Calendar.current.date(bySettingHour: time.hour ?? Self.defaultDigestHour, minute: time.minute ?? 0, second: 0, of: startOfToday) ?? startOfToday
	}

	func isEnabled(_ kind: StoryNotificationKind) -> Bool {
		enabledKinds.contains(kind)
	}

	func cooldown(for kind: StoryNotificationKind) -> StoryNotificationCooldown {
		cooldowns[kind] ?? StoryNotificationCenter.shared.cooldown(for: kind)
	}

	/// Reads the settings and the permission again.
	func refresh() {
		readSettings()
		refreshAuthorizationStatus()
	}

	// MARK: Actions

	func setEnabled(_ isEnabled: Bool, for kind: StoryNotificationKind) {
		StoryNotificationCenter.shared.setEnabled(isEnabled, for: kind)
		readSettings()
		if isEnabled {
			requestAuthorizationIfUndetermined()
		}
	}

	func setCooldown(_ cooldown: StoryNotificationCooldown, for kind: StoryNotificationKind) {
		StoryNotificationCenter.shared.setCooldown(cooldown, for: kind)
		readSettings()
	}

	func setDigestIsOn(_ isOn: Bool) {
		StoryNotificationCenter.shared.digestTime = isOn ? lastDigestTime : nil
		readSettings()
		if isOn {
			requestAuthorizationIfUndetermined()
		}
	}

	func setDigestDate(_ date: Date) {
		let components = Calendar.current.dateComponents([.hour, .minute], from: date)
		var time = DateComponents()
		time.hour = components.hour ?? Self.defaultDigestHour
		time.minute = components.minute ?? 0
		lastDigestTime = time
		guard digestIsOn else {
			return
		}
		StoryNotificationCenter.shared.digestTime = time
		readSettings()
	}

	func showTopics() {
		readSettings()
		isShowingTopics = true
	}

	/// A setting that notifies asks for the permission while the reader has not answered yet.
	func setLevel(_ level: TopicNotificationLevel, for row: NotifyingTopicRow) {
		StoryNotificationCenter.shared.setNotificationLevel(level, forTopicID: row.id)
		readSettings()
		if level != .none {
			requestAuthorizationIfUndetermined()
		}
	}

	func showFeeds() {
		readSettings()
		isShowingFeeds = true
	}

	/// Turning a feed on first checks the permission, as the feed inspector
	/// does: with notifications off for Wireloom the feed stays off and an
	/// alert says so; with no answer yet, the system asks, and the feed is
	/// turned on only if the answer is yes.
	func setNotifies(_ notifies: Bool, for row: NotifyingFeedRow) {
		guard notifies else {
			feed(for: row)?.newArticleNotificationsEnabled = false
			readSettings()
			return
		}
		Task { @MainActor in
			let status = await Self.currentAuthorizationStatus()
			self.authorizationStatus = status
			switch status {
			case .denied:
				self.isShowingNotificationsOffAlert = true
			case .notDetermined:
				let isGranted = await StoryNotificationCenter.shared.requestAuthorizationIfNeeded()
				self.authorizationStatus = await Self.currentAuthorizationStatus()
				if isGranted {
					self.feed(for: row)?.newArticleNotificationsEnabled = true
					NSApplication.shared.registerForRemoteNotifications()
				}
			default:
				self.feed(for: row)?.newArticleNotificationsEnabled = true
			}
			self.readSettings()
		}
	}

	func openSystemSettings() {
		guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else {
			return
		}
		NSWorkspace.shared.open(url)
	}

	// MARK: Notifications

	@objc func handleStoryNotificationsDidChange(_ notification: Notification) {
		scheduleRefresh(includingPermission: true)
	}

	@objc func handleFeedSettingDidChange(_ notification: Notification) {
		guard let key = notification.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey, key == .newArticleNotificationsEnabled else {
			return
		}
		scheduleRefresh(includingPermission: false)
	}

	@objc func handleFeedsDidChange(_ notification: Notification) {
		scheduleRefresh(includingPermission: false)
	}

	@objc func handleApplicationDidBecomeActive(_ notification: Notification) {
		refresh()
	}
}

private extension NotificationsPreferencesModel {

	nonisolated static func currentAuthorizationStatus() async -> UNAuthorizationStatus {
		await withCheckedContinuation { continuation in
			UNUserNotificationCenter.current().getNotificationSettings { settings in
				continuation.resume(returning: settings.authorizationStatus)
			}
		}
	}

	func feed(for row: NotifyingFeedRow) -> Feed? {
		AccountManager.shared.existingAccount(accountID: row.accountID)?.existingFeed(withFeedID: row.feedID)
	}

	/// Many feeds can change at once; they become one refresh.
	func scheduleRefresh(includingPermission: Bool) {
		if includingPermission {
			scheduledRefreshIncludesPermission = true
		}
		guard !isRefreshScheduled else {
			return
		}
		isRefreshScheduled = true
		Task { @MainActor in
			let includesPermission = self.scheduledRefreshIncludesPermission
			self.isRefreshScheduled = false
			self.scheduledRefreshIncludesPermission = false
			self.readSettings()
			if includesPermission {
				self.refreshAuthorizationStatus()
			}
		}
	}

	func refreshAuthorizationStatus() {
		Task { @MainActor in
			let status = await Self.currentAuthorizationStatus()
			if self.authorizationStatus != status {
				self.authorizationStatus = status
			}
		}
	}

	/// The system asks once; after that this does nothing.
	func requestAuthorizationIfUndetermined() {
		Task { @MainActor in
			guard await Self.currentAuthorizationStatus() == .notDetermined else {
				return
			}
			_ = await StoryNotificationCenter.shared.requestAuthorizationIfNeeded()
			self.authorizationStatus = await Self.currentAuthorizationStatus()
		}
	}

	func readSettings() {
		let center = StoryNotificationCenter.shared

		var updatedEnabledKinds = Set<StoryNotificationKind>()
		var updatedCooldowns = [StoryNotificationKind: StoryNotificationCooldown]()
		for kind in Self.kinds {
			if center.isEnabled(kind) {
				updatedEnabledKinds.insert(kind)
			}
			updatedCooldowns[kind] = center.cooldown(for: kind)
		}
		if enabledKinds != updatedEnabledKinds {
			enabledKinds = updatedEnabledKinds
		}
		if cooldowns != updatedCooldowns {
			cooldowns = updatedCooldowns
		}

		let updatedDigestTime = center.digestTime
		if let updatedDigestTime {
			lastDigestTime = updatedDigestTime
		}
		if digestTime != updatedDigestTime {
			digestTime = updatedDigestTime
		}

		let updatedTopicRows = TopicStore.shared.followedTopics.map { topic in
			NotifyingTopicRow(id: topic.id, name: topic.name, level: center.notificationLevel(forTopicID: topic.id))
		}
		if topicRows != updatedTopicRows {
			topicRows = updatedTopicRows
		}
		let updatedNotifyingTopicCount = center.notifyingTopicCount
		if notifyingTopicCount != updatedNotifyingTopicCount {
			notifyingTopicCount = updatedNotifyingTopicCount
		}

		var updatedSections = [NotifyingFeedSection]()
		var updatedCount = 0
		for account in AccountManager.shared.sortedActiveAccounts {
			var rows = [NotifyingFeedRow]()
			for feed in account.flattenedFeeds() {
				let isOn = feed.newArticleNotificationsEnabled
				if isOn {
					updatedCount += 1
				}
				rows.append(NotifyingFeedRow(accountID: feed.accountID, feedID: feed.feedID, name: feed.nameForDisplay, isOn: isOn))
			}
			guard !rows.isEmpty else {
				continue
			}
			rows.sort { lhs, rhs in
				let comparison = lhs.name.localizedStandardCompare(rhs.name)
				if comparison != .orderedSame {
					return comparison == .orderedAscending
				}
				return lhs.id < rhs.id
			}
			updatedSections.append(NotifyingFeedSection(accountID: account.accountID, accountName: account.nameForDisplay, rows: rows))
		}
		if feedSections != updatedSections {
			feedSections = updatedSections
		}
		if alwaysNotifyingFeedCount != updatedCount {
			alwaysNotifyingFeedCount = updatedCount
		}
	}
}
