//
//  TopicNotificationLevelMenu.swift
//  Wireloom
//
//  The notification setting of a followed topic (Technotes/Wireloom12Design.md,
//  section 7): None, Big Stories or All Stories. Two controls for it, for both
//  platforms: the bell that opens a menu of the three, and a row with the
//  setting as its value. The words and the bells' symbols are in TopicStrings.
//

import SwiftUI
import UserNotifications
import StoryKit

// MARK: - Reading and changing the setting

@MainActor enum TopicNotificationLevelChoice {

	/// Changes the topic's setting. A setting that notifies asks for permission to notify when the reader has not been asked yet.
	static func set(_ level: TopicNotificationLevel, forTopicID topicID: String) {
		let center = StoryNotificationCenter.shared
		center.setNotificationLevel(level, forTopicID: topicID)
		requestAuthorizationIfNeeded(for: level)
	}

	static func requestAuthorizationIfNeeded(for level: TopicNotificationLevel) {
		let center = StoryNotificationCenter.shared
		guard level != .none, center.authorizationStatus == .notDetermined else {
			return
		}
		Task {
			_ = await center.requestAuthorizationIfNeeded()
		}
	}

	/// The topic's setting, as a control's selection.
	static func binding(forTopicID topicID: String) -> Binding<TopicNotificationLevel> {
		Binding {
			StoryNotificationCenter.shared.notificationLevel(forTopicID: topicID)
		} set: { level in
			set(level, forTopicID: topicID)
		}
	}
}

// MARK: - The bell

/// The bell in a followed topic's row: it shows the setting and opens a menu of the three, with a checkmark on the current one.
struct TopicNotificationLevelMenu: View {

	let topic: StoryKit.Topic

	/// Goes up when the notification settings change anywhere, so the bell follows.
	@State private var revision = 0

	var body: some View {
		let level = currentLevel
		Menu {
			Picker(TopicStrings.notifications, selection: TopicNotificationLevelChoice.binding(forTopicID: topic.id)) {
				ForEach(TopicNotificationLevel.allCases, id: \.self) { choice in
					Label(TopicStrings.notificationLevelName(choice), systemImage: TopicStrings.notificationLevelSymbolName(choice))
						.tag(choice)
				}
			}
			.pickerStyle(.inline)
			.labelsHidden()
		} label: {
			Image(systemName: TopicStrings.notificationLevelSymbolName(level))
				.font(.system(size: 23.0))
				.foregroundStyle(level == .none ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
				#if os(iOS)
				.frame(width: 44.0, height: 44.0)
				.contentShape(Rectangle())
				#endif
		}
		.buttonStyle(.borderless)
		.accessibilityLabel(TopicStrings.notificationsAccessibilityLabel(topic.name))
		.accessibilityValue(TopicStrings.notificationLevelName(level))
		.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
			revision += 1
		}
	}

	private var currentLevel: TopicNotificationLevel {
		_ = revision
		return StoryNotificationCenter.shared.notificationLevel(forTopicID: topic.id)
	}
}

// MARK: - The row

/// A row with a title and the topic's setting as its value, which opens a menu of the three.
struct TopicNotificationLevelPicker: View {

	let title: String
	@Binding var selection: TopicNotificationLevel

	var body: some View {
		Picker(selection: $selection) {
			ForEach(TopicNotificationLevel.allCases, id: \.self) { choice in
				Text(verbatim: TopicStrings.notificationLevelName(choice))
					.tag(choice)
			}
		} label: {
			Text(verbatim: title)
		}
		.pickerStyle(.menu)
	}
}

/// `TopicNotificationLevelPicker` for a followed topic's stored setting: choosing changes it at once.
struct TopicNotificationLevelRow: View {

	let title: String
	let topicID: String

	/// Goes up when the notification settings change anywhere, so the value follows.
	@State private var revision = 0

	var body: some View {
		TopicNotificationLevelPicker(title: title, selection: selection)
			.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
				revision += 1
			}
	}

	private var selection: Binding<TopicNotificationLevel> {
		let level = currentLevel
		return Binding {
			level
		} set: { newLevel in
			TopicNotificationLevelChoice.set(newLevel, forTopicID: topicID)
			revision += 1
		}
	}

	private var currentLevel: TopicNotificationLevel {
		_ = revision
		return StoryNotificationCenter.shared.notificationLevel(forTopicID: topicID)
	}
}
