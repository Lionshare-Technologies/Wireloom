//
//  FollowedTopicsNotificationSettingsView.swift
//  Wireloom
//
//  Stories in Followed Topics in Settings (Technotes/Wireloom12Design.md,
//  section 7): whether the kind notifies, how often each topic notifies at
//  most, every followed topic with its notification setting, and Choose
//  Topics, which pushes the Topics screen. Pushed from
//  NotificationsSettingsView, so it is inside a NavigationStack.
//

import SwiftUI
import StoryKit

struct FollowedTopicsNotificationSettingsView: View {

	@State private var isShowingTopics = false
	/// Goes up when the notification settings change, so the switch and the waiting time show them as they are.
	@State private var revision = 0

	private static let kind = StoryNotificationKind.followedTopics

	var body: some View {
		let isOn = isEnabled
		let topics = TopicStore.shared.followedTopics
		List {
			Section {
				Toggle(isOn: isOnBinding) {
					Text(verbatim: StoryNotificationUIStrings.notifyMe)
				}
			}
			Section {
				Picker(selection: cooldownBinding) {
					ForEach(StoryNotificationCooldown.allCases, id: \.self) { choice in
						Text(verbatim: StoryNotificationUIStrings.cooldownChoice(choice))
							.tag(choice)
					}
				} label: {
					Text(verbatim: StoryNotificationUIStrings.atMost)
				}
				.pickerStyle(.menu)
				.disabled(!isOn)
			} footer: {
				Text(verbatim: StoryNotificationUIStrings.cooldownFooter(Self.kind))
			}
			if topics.isEmpty {
				Section {
					Text(verbatim: StoryNotificationUIStrings.noFollowedTopics)
						.foregroundStyle(Color.secondary)
					chooseTopicsButton
				}
			} else {
				Section {
					ForEach(topics) { topic in
						TopicNotificationLevelRow(title: topic.name, topicID: topic.id)
					}
					.disabled(!isOn)
				} header: {
					Text(verbatim: StoryNotificationUIStrings.followedTopicsHeader)
				} footer: {
					Text(verbatim: StoryNotificationUIStrings.followedTopicsFooter)
				}
				Section {
					chooseTopicsButton
				}
			}
		}
		.settingsAccentTint()
		.navigationTitle(StoryNotificationUIStrings.settingsTitle(Self.kind))
		.navigationDestination(isPresented: $isShowingTopics) {
			TopicsScreen()
		}
		.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
			revision += 1
		}
	}
}

private extension FollowedTopicsNotificationSettingsView {

	var center: StoryNotificationCenter {
		StoryNotificationCenter.shared
	}

	var isEnabled: Bool {
		_ = revision
		return center.isEnabled(Self.kind)
	}

	var chooseTopicsButton: some View {
		Button {
			isShowingTopics = true
		} label: {
			Text(verbatim: StoryNotificationUIStrings.chooseTopics)
		}
	}

	var isOnBinding: Binding<Bool> {
		Binding {
			isEnabled
		} set: { isOn in
			center.setEnabled(isOn, for: Self.kind)
			if isOn {
				NotificationsSettingsView.requestAuthorizationIfNotDetermined()
			}
		}
	}

	var cooldownBinding: Binding<StoryNotificationCooldown> {
		Binding {
			_ = revision
			return center.cooldown(for: Self.kind)
		} set: { cooldown in
			center.setCooldown(cooldown, for: Self.kind)
		}
	}
}
