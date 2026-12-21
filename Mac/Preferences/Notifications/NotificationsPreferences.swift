//
//  NotificationsPreferences.swift
//  Wireloom
//
//  Opens Settings on the Notifications pane, from anywhere in the Mac app:
//  the Notification Settings… button of the notifications popover, and
//  whatever else leads to these settings.
//

import AppKit

enum NotificationsPreferences {

	/// Shows the Settings window on the Notifications pane.
	@MainActor static func show() {
		appDelegate.showPreferences(nil)
		let preferencesWindowController = NSApplication.shared.windows.lazy.compactMap { $0.windowController as? PreferencesWindowController }.first
		preferencesWindowController?.showNotificationsPane()
	}
}
