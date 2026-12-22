//
//  NotificationsSettingsView.swift
//  Wireloom
//
//  The Notifications screen in Settings (Technotes/Wireloom12Design.md,
//  section 4): the kinds of story notification with how often each notifies
//  at most, the Morning Digest, and the feeds whose every article notifies.
//  It is pushed from Settings and from the gear in the Notifications list, so
//  it expects to be inside a NavigationStack and makes none.
//
//  A kind's own screen is NotificationKindSettingsView.swift; Stories in
//  Followed Topics has FollowedTopicsNotificationSettingsView.swift.
//

import SwiftUI
import UserNotifications
import Account
import Images
import StoryKit

struct NotificationsSettingsView: View {

	/// The kinds with a row, in the order shown.
	static let kinds: [StoryNotificationKind] = [.savedStoryUpdate, .followedTopics, .bigStory, .coverageGap]

	@Environment(\.openURL) private var openURL
	/// Goes up when the screen comes back, so the rows show the settings as they are now.
	@State private var revision = 0

	var body: some View {
		List {
			if center.authorizationStatus == .denied {
				deniedSection
			}
			kindsSection
			digestSection
			feedsSection
		}
		.settingsAccentTint()
		.navigationTitle(StoryNotificationUIStrings.title)
		.onAppear {
			revision += 1
		}
		.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
			revision += 1
		}
	}

	/// Opens the system's notification settings for the app.
	static func openSystemNotificationSettings(with openURL: OpenURLAction) {
		if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
			openURL(url)
		}
	}

	/// Asks for permission to notify when the reader has not been asked yet. For when something is turned on.
	static func requestAuthorizationIfNotDetermined() {
		let center = StoryNotificationCenter.shared
		guard center.authorizationStatus == .notDetermined else {
			return
		}
		Task {
			_ = await center.requestAuthorizationIfNeeded()
		}
	}
}

private extension NotificationsSettingsView {

	var center: StoryNotificationCenter {
		StoryNotificationCenter.shared
	}

	var deniedSection: some View {
		Section {
			Text(verbatim: StoryNotificationUIStrings.notificationsAreOff)
			Button(StoryNotificationUIStrings.openSettings) {
				Self.openSystemNotificationSettings(with: openURL)
			}
		}
	}

	var kindsSection: some View {
		Section {
			ForEach(Self.kinds, id: \.self) { kind in
				NavigationLink {
					if kind == .followedTopics {
						FollowedTopicsNotificationSettingsView()
					} else {
						NotificationKindSettingsView(kind: kind)
					}
				} label: {
					LabeledContent {
						Text(verbatim: valueText(for: kind))
					} label: {
						Text(verbatim: StoryNotificationUIStrings.settingsTitle(kind))
					}
				}
			}
		} header: {
			Text(verbatim: StoryNotificationUIStrings.notifyMeAboutHeader)
		} footer: {
			Text(verbatim: StoryNotificationUIStrings.kindsFooter)
		}
	}

	/// "Every 2 hours", or "Off". For Stories in Followed Topics, how many topics notify: "3 topics", or "None".
	func valueText(for kind: StoryNotificationKind) -> String {
		_ = revision
		guard center.isEnabled(kind) else {
			return StoryNotificationUIStrings.off
		}
		if kind == .followedTopics {
			let count = center.notifyingTopicCount
			return count > 0 ? StoryNotificationUIStrings.notifyingTopicCount(count) : StoryNotificationUIStrings.noTopicsNotify
		}
		return StoryNotificationUIStrings.cooldownValue(center.cooldown(for: kind))
	}

	var digestSection: some View {
		Section {
			Toggle(isOn: isDigestOnBinding) {
				Text(verbatim: StoryNotificationUIStrings.morningDigest)
			}
			if center.digestTime != nil {
				DatePicker(selection: digestDateBinding, displayedComponents: .hourAndMinute) {
					Text(verbatim: StoryNotificationUIStrings.digestTime)
				}
			}
		} footer: {
			Text(verbatim: StoryNotificationUIStrings.digestFooter)
		}
	}

	var isDigestOnBinding: Binding<Bool> {
		Binding {
			center.digestTime != nil
		} set: { isOn in
			withAnimation {
				// On, the digest has its usual time until the reader chooses one.
				center.setEnabled(isOn, for: .digest)
			}
			if isOn {
				Self.requestAuthorizationIfNotDetermined()
			}
		}
	}

	/// The digest's hour and minute as a time today, which is what the picker edits.
	var digestDateBinding: Binding<Date> {
		Binding {
			let time = center.digestTime ?? DateComponents(hour: 7, minute: 0)
			let now = Date()
			return Calendar.current.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: now) ?? now
		} set: { date in
			center.digestTime = Calendar.current.dateComponents([.hour, .minute], from: date)
		}
	}

	var feedsSection: some View {
		Section {
			NavigationLink {
				FeedsThatAlwaysNotifyView()
			} label: {
				LabeledContent {
					Text(verbatim: feedCountText)
				} label: {
					Text(verbatim: StoryNotificationUIStrings.feedsThatAlwaysNotify)
				}
			}
		} footer: {
			Text(verbatim: StoryNotificationUIStrings.feedsThatAlwaysNotifyFooter)
		}
	}

	var feedCountText: String {
		// The feeds' switches are not observable; the screen reads them again when it comes back.
		_ = revision
		return center.feedsThatAlwaysNotify.count.formatted()
	}
}

// MARK: - A choice with a checkmark

/// A row of a list of choices: the chosen one has a checkmark.
struct SettingsChoiceRow: View {

	let title: String
	let isSelected: Bool
	let action: () -> Void

	@Environment(\.isEnabled) private var isEnabled

	var body: some View {
		Button(action: action) {
			HStack {
				Text(verbatim: title)
					.foregroundStyle(isEnabled ? Color.primary : Color.secondary)
					.frame(maxWidth: .infinity, alignment: .leading)
				if isSelected {
					Image(systemName: "checkmark")
						.fontWeight(.semibold)
						.foregroundStyle(TintShapeStyle())
						.opacity(isEnabled ? 1.0 : 0.4)
						.accessibilityHidden(true)
				}
			}
			.contentShape(Rectangle())
		}
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}
}

// MARK: - Feeds That Always Notify

/// Every feed, by account, with its switch: on, each new article of the feed notifies.
struct FeedsThatAlwaysNotifyView: View {

	@State private var accounts = AccountManager.shared.sortedActiveAccounts.filter { !$0.flattenedFeeds().isEmpty }
	/// Goes up when a switch or a feed's icon changes, neither of which is observable.
	@State private var revision = 0

	var body: some View {
		List {
			ForEach(accounts, id: \.accountID) { account in
				Section {
					ForEach(feeds(of: account), id: \.feedID) { feed in
						Toggle(isOn: binding(for: feed, isOn: isOn(feed))) {
							HStack {
								if let icon = IconImageCache.shared.imageForFeed(feed) ?? feed.smallIcon {
									IconImageView(icon: icon)
								}
								Text(verbatim: feed.nameForDisplay)
							}
						}
					}
				} header: {
					Text(verbatim: account.nameForDisplay)
				}
			}
		}
		.settingsAccentTint()
		.navigationTitle(StoryNotificationUIStrings.feedsThatAlwaysNotify)
		.navigationBarTitleDisplayMode(.inline)
		.onReceive(NotificationCenter.default.publisher(for: .feedIconImageDidChange)) { _ in
			revision += 1
		}
	}

	private func feeds(of account: Account) -> [Feed] {
		account.flattenedFeeds().sorted { lhs, rhs in
			lhs.nameForDisplay.localizedStandardCompare(rhs.nameForDisplay) == .orderedAscending
		}
	}

	/// Read in the body, so the row is made again when `revision` goes up.
	private func isOn(_ feed: Feed) -> Bool {
		_ = revision
		return feed.newArticleNotificationsEnabled
	}

	private func binding(for feed: Feed, isOn: Bool) -> Binding<Bool> {
		Binding {
			isOn
		} set: { isOn in
			feed.newArticleNotificationsEnabled = isOn
			revision += 1
			if isOn {
				NotificationsSettingsView.requestAuthorizationIfNotDetermined()
			}
		}
	}
}
