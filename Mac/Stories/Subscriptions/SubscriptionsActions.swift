//
//  SubscriptionsActions.swift
//  Wireloom
//
//  What the Subscriptions table's commands do on the Mac: Get Info, Open
//  Home Page, Copy Feed URL, Show in Sidebar and Unsubscribe, with undo.
//  Each uses the app's existing mechanism, as the Dinosaurs window does.
//

import AppKit
import Account
import RSCore
import RSWeb

@MainActor final class SubscriptionsActions {

	private let model: SubscriptionsViewModel
	/// The undo manager of the window the last unsubscribe was confirmed in.
	private weak var undoManager: UndoManager?

	init(model: SubscriptionsViewModel) {
		self.model = model
	}

	// MARK: - Commands

	/// Opens the feed inspector on the row's feed.
	func getInfo(_ row: SubscriptionRow) {
		appDelegate.showInspector(for: [row.feed])
	}

	/// The open inspector follows the table's selection, as it follows the sidebar's.
	func selectionDidChange(_ rows: [SubscriptionRow]) {
		if rows.isEmpty {
			// Back to what the sidebar has selected.
			NotificationCenter.default.post(name: .InspectableObjectsDidChange, object: nil)
		} else {
			appDelegate.updateInspectorIfOpen(for: rows.map(\.feed))
		}
	}

	func openHomePages(_ rows: [SubscriptionRow]) {
		for row in rows {
			if let url = Self.homePageURL(for: row) {
				MacWebBrowser.openURL(url)
			}
		}
	}

	func copyFeedURLs(_ rows: [SubscriptionRow]) {
		let urlStrings = rows.map(\.feedURL)
		guard !urlStrings.isEmpty else {
			return
		}
		URLPasteboardWriter.write(urlStrings: urlStrings, to: .general)
	}

	/// Selects the feed in the sidebar, which puts the timeline back in place of the Subscriptions view.
	func showInSidebar(_ row: SubscriptionRow) {
		NSApp.sendAction(#selector(AppDelegate.selectFeedInSidebar(_:)), to: nil, from: row.feed)
	}

	/// Asks, then removes the feeds. The removal can be undone.
	func confirmUnsubscribe(_ rows: [SubscriptionRow]) {
		guard !rows.isEmpty, let window = NSApp.keyWindow ?? NSApp.mainWindow else {
			return
		}
		let alert = Self.unsubscribeAlert(for: rows)
		alert.beginSheetModal(for: window) { [weak self, weak window] response in
			guard response == .alertFirstButtonReturn, let self else {
				return
			}
			self.undoManager = window?.undoManager
			let deletions = self.model.unsubscribe(rows)
			self.registerUndoableDelete(deletions)
		}
	}
}

// MARK: - Private

private extension SubscriptionsActions {

	/// The confirmation, in the words of the Unsubscribe command.
	static func unsubscribeAlert(for rows: [SubscriptionRow]) -> NSAlert {
		let alert = NSAlert()
		alert.alertStyle = .warning
		if rows.count == 1, let only = rows.first {
			alert.messageText = SubscriptionsStrings.unsubscribeConfirmationTitle(feedName: only.feedName)
		} else {
			alert.messageText = SubscriptionsStrings.unsubscribeConfirmationTitle(feedCount: rows.count)
		}
		alert.informativeText = SubscriptionsStrings.unsubscribeConfirmationMessage
		alert.addButton(withTitle: SubscriptionsStrings.unsubscribeButton)
		alert.addButton(withTitle: NSLocalizedString("Cancel", comment: "Cancel button"))
		return alert
	}

	/// The feed's home page, or else the root of the site its address is on.
	static func homePageURL(for row: SubscriptionRow) -> URL? {
		if let homePageURL = row.homePageURL, !homePageURL.isEmpty, let url = URL(string: homePageURL) {
			return url
		}
		guard var components = URLComponents(string: row.feedURL), components.host != nil else {
			return nil
		}
		components.path = "/"
		components.query = nil
		components.fragment = nil
		return components.url
	}

	func registerUndoableDelete(_ deletions: [SubscriptionDeletion]) {
		guard let undoManager else {
			return
		}
		undoManager.registerUndo(withTarget: self) { actions in
			actions.model.performRestorations(deletions)
			actions.registerUndoableRestore(deletions)
			actions.refreshModel()
		}
		undoManager.setActionName(SubscriptionsStrings.unsubscribeButton)
	}

	func registerUndoableRestore(_ deletions: [SubscriptionDeletion]) {
		guard let undoManager else {
			return
		}
		undoManager.registerUndo(withTarget: self) { actions in
			actions.model.performDeletions(deletions)
			actions.registerUndoableDelete(deletions)
			actions.refreshModel()
		}
	}

	func refreshModel() {
		Task {
			await model.refresh()
		}
	}
}
