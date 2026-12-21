//
//  GeneralSettingsView.swift
//  NetNewsWire-iOS
//
//  Created by Brent Simmons on 11/14/26.
//  Copyright © 2026 Ranchero Software. All rights reserved.
//

import SwiftUI

struct GeneralSettingsView: View {

	@Environment(\.openURL) private var openURL
	@State private var model = GeneralSettingsModel()

	var body: some View {
		List {
			Section {
				Picker(String(localized: "Mark as Read", comment: "Command"), selection: Binding(get: { model.markReadBehavior }, set: { AppDefaults.markReadBehavior = $0 })) {
					ForEach(MarkReadBehavior.allCases, id: \.self) { markReadBehavior in
						Text(String(describing: markReadBehavior))
					}
				}
				.pickerStyle(.menu)
				Toggle(String(localized: "Confirm Mark All as Read", comment: "Confirm Mark All as Read"), isOn: Binding(get: { model.confirmMarkAllAsRead }, set: { model.setConfirmMarkAllAsRead($0) }))
				Picker(String(localized: "Unread Counts", comment: "Unread Counts"), selection: Binding(get: { model.unreadCountDisplay }, set: { AppDefaults.unreadCountDisplay = $0 })) {
					ForEach(UnreadCountDisplay.allCases, id: \.self) { unreadCountDisplay in
						Text(String(describing: unreadCountDisplay))
					}
				}
				.pickerStyle(.menu)
			} footer: {
				Text("Mark as Read and Unread Counts apply to the Feeds tab. Stories and Coverage Gaps mark a story read when you open it.", comment: "Settings, General: explains that Mark as Read and Unread Counts are for the Feeds tab")
			}
			Section {
				Toggle(String(localized: "Open Links in Wireloom", comment: "Open Links in Wireloom"), isOn: Binding(get: { !model.useSystemBrowser }, set: { AppDefaults.useSystemBrowser = !$0 }))
			}
			Section {
				Button {
					openSystemSettings()
				} label: {
					Text("Notifications and System Settings", comment: "Settings, General: row that opens the system’s Settings for Wireloom")
						.foregroundStyle(Color.primary)
				}
			}
		}
		.settingsAccentTint()
		.navigationTitle(String(localized: "General", comment: "Preferences"))
	}
}

private extension GeneralSettingsView {

	func openSystemSettings() {
		if let url = URL(string: UIApplication.openSettingsURLString) {
			openURL(url)
		}
	}
}

/// Tracks the General settings in AppDefaults, updating when they change.
@MainActor @Observable final class GeneralSettingsModel {

	private(set) var markReadBehavior = AppDefaults.markReadBehavior
	/// Has no notification: nothing else changes it while Settings is open.
	private(set) var confirmMarkAllAsRead = AppDefaults.confirmMarkAllAsRead
	private(set) var unreadCountDisplay = AppDefaults.unreadCountDisplay
	private(set) var useSystemBrowser = AppDefaults.useSystemBrowser

	init() {
		NotificationCenter.default.addObserver(self, selector: #selector(handleMarkReadBehaviorDidChange(_:)), name: .markReadBehaviorDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleUnreadCountDisplaySettingDidChange(_:)), name: .unreadCountDisplaySettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(handleUseSystemBrowserDidChange(_:)), name: .useSystemBrowserDidChange, object: nil)
	}

	func setConfirmMarkAllAsRead(_ isOn: Bool) {
		confirmMarkAllAsRead = isOn
		AppDefaults.confirmMarkAllAsRead = isOn
	}

	@objc func handleMarkReadBehaviorDidChange(_ notification: Notification) {
		markReadBehavior = AppDefaults.markReadBehavior
	}

	@objc func handleUnreadCountDisplaySettingDidChange(_ notification: Notification) {
		unreadCountDisplay = AppDefaults.unreadCountDisplay
	}

	@objc func handleUseSystemBrowserDidChange(_ notification: Notification) {
		useSystemBrowser = AppDefaults.useSystemBrowser
	}
}
