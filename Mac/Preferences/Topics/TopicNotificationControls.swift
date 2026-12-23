//
//  TopicNotificationControls.swift
//  Wireloom
//
//  A topic's notification setting in the Topics pane in Settings
//  (Technotes/Wireloom12Design.md, section 7): the bell menu of a followed
//  topic's row, and the Notifications pop-up with its footer under Follow in
//  the topic's detail. The setting is StoryNotificationCenter's and changes
//  at once.
//

import SwiftUI
import StoryKit

// MARK: - TopicNotificationLevels

/// Reads and sets topics' notification settings for the views here, which
/// read them again when the settings change.
@MainActor @Observable final class TopicNotificationLevels {

	static let shared = TopicNotificationLevels()

	/// Goes up when the notification settings change.
	private(set) var revision = 0

	private init() {
		NotificationCenter.default.addObserver(self, selector: #selector(handleStoryNotificationsDidChange(_:)), name: .StoryNotificationsDidChange, object: nil)
	}

	func level(forTopicID topicID: String) -> TopicNotificationLevel {
		_ = revision
		return StoryNotificationCenter.shared.notificationLevel(forTopicID: topicID)
	}

	/// Choosing a setting that notifies asks for the permission while the reader has not answered yet.
	func setLevel(_ level: TopicNotificationLevel, forTopicID topicID: String) {
		let center = StoryNotificationCenter.shared
		guard center.notificationLevel(forTopicID: topicID) != level else {
			return
		}
		center.setNotificationLevel(level, forTopicID: topicID)
		revision += 1
		if level != .none {
			Task { @MainActor in
				_ = await StoryNotificationCenter.shared.requestAuthorizationIfNeeded()
			}
		}
	}

	@objc func handleStoryNotificationsDidChange(_ notification: Notification) {
		revision += 1
	}
}

// MARK: - Bell menu

/// The bell in a followed topic's row: the symbol of its setting, and a menu
/// of the three settings with a checkmark on the current one.
struct TopicNotificationBellMenu: View {

	let topic: StoryKit.Topic

	@Environment(\.backgroundProminence) private var backgroundProminence

	var body: some View {
		let level = TopicNotificationLevels.shared.level(forTopicID: topic.id)
		let label = TopicNotificationMacStrings.notificationsAccessibilityLabel(topic.name)
		Menu {
			ForEach(TopicNotificationLevel.allCases, id: \.self) { choice in
				Toggle(isOn: isChosen(choice, current: level)) {
					Text(verbatim: TopicNotificationMacStrings.name(for: choice))
				}
			}
		} label: {
			Image(systemName: TopicNotificationMacStrings.symbolName(for: level))
				.foregroundStyle(symbolStyle(for: level))
				.frame(width: 22.0, height: 16.0)
				.contentShape(Rectangle())
		}
		.menuStyle(.button)
		.buttonStyle(.plain)
		.menuIndicator(.hidden)
		.fixedSize()
		.help(label)
		.accessibilityLabel(Text(verbatim: label))
		.accessibilityValue(Text(verbatim: TopicNotificationMacStrings.name(for: level)))
	}
}

private extension TopicNotificationBellMenu {

	/// On the selection's colour the bell is the text's colour, dimmer for None.
	func symbolStyle(for level: TopicNotificationLevel) -> AnyShapeStyle {
		if backgroundProminence == .increased {
			return level == .none ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)
		}
		return level == .none ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.accentColor)
	}

	/// A menu item with a checkmark while it is the setting. Choosing the current one changes nothing.
	func isChosen(_ choice: TopicNotificationLevel, current: TopicNotificationLevel) -> Binding<Bool> {
		Binding {
			choice == current
		} set: { _ in
			TopicNotificationLevels.shared.setLevel(choice, forTopicID: topic.id)
		}
	}
}

// MARK: - Pop-up in the detail

/// Under Follow in a topic's detail: "Notifications:" with a pop-up of the
/// three settings, enabled while the topic is followed, and under it the
/// sentence for the current setting.
struct TopicNotificationDetailControl: View {

	let topic: StoryKit.Topic

	var body: some View {
		let isFollowed = TopicStore.shared.isFollowed(topic)
		let level = TopicNotificationLevels.shared.level(forTopicID: topic.id)
		VStack(alignment: .leading, spacing: 4.0) {
			HStack(spacing: 8.0) {
				Text(verbatim: TopicNotificationMacStrings.notificationsLabel)
					.foregroundStyle(isFollowed ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
				Picker(TopicNotificationMacStrings.notifications, selection: selection) {
					ForEach(TopicNotificationLevel.allCases, id: \.self) { choice in
						Text(verbatim: TopicNotificationMacStrings.name(for: choice))
							.tag(choice)
					}
				}
				.pickerStyle(.menu)
				.labelsHidden()
				.fixedSize()
				.disabled(!isFollowed)
				.accessibilityLabel(Text(verbatim: TopicNotificationMacStrings.notificationsAccessibilityLabel(topic.name)))
			}
			if isFollowed {
				Text(verbatim: TopicNotificationMacStrings.footer(for: level))
					.font(.callout)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
	}
}

private extension TopicNotificationDetailControl {

	var selection: Binding<TopicNotificationLevel> {
		Binding {
			TopicNotificationLevels.shared.level(forTopicID: topic.id)
		} set: { newValue in
			TopicNotificationLevels.shared.setLevel(newValue, forTopicID: topic.id)
		}
	}
}
