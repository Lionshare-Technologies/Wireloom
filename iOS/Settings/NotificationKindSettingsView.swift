//
//  NotificationKindSettingsView.swift
//  Wireloom
//
//  One kind of story notification in Settings: whether it notifies, and how
//  often at most (Technotes/Wireloom12Design.md, section 4). Pushed from
//  NotificationsSettingsView.
//

import SwiftUI
import StoryKit

struct NotificationKindSettingsView: View {

	let kind: StoryNotificationKind

	var body: some View {
		let center = StoryNotificationCenter.shared
		let isOn = center.isEnabled(kind)
		let cooldown = center.cooldown(for: kind)
		List {
			Section {
				Toggle(isOn: isOnBinding) {
					Text(verbatim: StoryNotificationUIStrings.notifyMe)
				}
			}
			Section {
				ForEach(StoryNotificationCooldown.allCases, id: \.self) { choice in
					SettingsChoiceRow(title: StoryNotificationUIStrings.cooldownChoice(choice), isSelected: choice == cooldown) {
						center.setCooldown(choice, for: kind)
					}
				}
				.disabled(!isOn)
			} header: {
				Text(verbatim: StoryNotificationUIStrings.atMostHeader)
			} footer: {
				Text(verbatim: StoryNotificationUIStrings.cooldownFooter(kind))
			}
		}
		.settingsAccentTint()
		.navigationTitle(StoryNotificationUIStrings.settingsTitle(kind))
	}
}

private extension NotificationKindSettingsView {

	var isOnBinding: Binding<Bool> {
		Binding {
			StoryNotificationCenter.shared.isEnabled(kind)
		} set: { isOn in
			StoryNotificationCenter.shared.setEnabled(isOn, for: kind)
			if isOn {
				NotificationsSettingsView.requestAuthorizationIfNotDetermined()
			}
		}
	}
}
