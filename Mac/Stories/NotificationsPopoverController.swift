//
//  NotificationsPopoverController.swift
//  Wireloom
//
//  The Notifications list on the Mac (Technotes/Wireloom12Design.md 2 and
//  6): a popover from the Notifications toolbar item, 360 by 480 points,
//  with the shared list (StoryNotificationsListView.swift) and, under it, a
//  bar with a menu (Mark All as Read, Delete All…; section 7) and
//  Notification Settings…. Clicking elsewhere closes it, and so
//  does Escape. The popover is the system's own.
//
//  Also here: the toolbar item's button, a bell with a red dot while any
//  notification is unseen.
//

import AppKit
import SwiftUI
import UserNotifications
import StoryKit

@MainActor final class NotificationsPopoverController: NSObject, NSPopoverDelegate {

	weak var mainWindowController: MainWindowController?

	static let contentSize = NSSize(width: 360.0, height: 480.0)

	private var popover: NSPopover?

	var isShowing: Bool {
		popover?.isShown ?? false
	}

	/// Shows the list from `positioningRect` of `anchorView`, at the notification with `recordID`
	/// when there is one. Showing it again while it is open starts it over at that notification.
	func show(highlighting recordID: String?, relativeTo positioningRect: NSRect, of anchorView: NSView) {
		if isShowing {
			guard recordID != nil else {
				return
			}
			popover?.close()
		}

		let rootView = NotificationsPopoverView(highlightedRecordID: recordID, onOpenStory: { [weak self] story, record in
			self?.close()
			self?.mainWindowController?.open(.story(storyID: story.id, kind: record.kind, recordID: record.id))
		}, onOpenSettings: { [weak self] in
			self?.close()
			Self.openSettings(systemSettingsWhenDenied: true)
		}, onChooseTopics: { [weak self] in
			self?.close()
			TopicsPreferences.show(topicID: nil)
		}, showNotificationSettings: { [weak self] in
			self?.close()
			Self.openSettings(systemSettingsWhenDenied: false)
		}, deleteAll: { [weak self] in
			self?.confirmDeleteAll()
		})
		let hostingController = NSHostingController(rootView: rootView)
		hostingController.sizingOptions = []

		let newPopover = NSPopover()
		newPopover.behavior = .transient
		newPopover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
		newPopover.contentViewController = hostingController
		newPopover.contentSize = Self.contentSize
		newPopover.delegate = self
		popover = newPopover

		// Below the anchor: its bottom edge, whichever way its coordinates run.
		let edge: NSRectEdge = anchorView.isFlipped ? .maxY : .minY
		newPopover.show(relativeTo: positioningRect, of: anchorView, preferredEdge: edge)
		// The keyboard goes to the list: Tab and the arrow keys move in it, Escape closes it.
		hostingController.view.window?.makeFirstResponder(hostingController.view)
	}

	func close() {
		popover?.performClose(nil)
	}

	// MARK: - NSPopoverDelegate

	func popoverDidClose(_ notification: Notification) {
		guard let closedPopover = notification.object as? NSPopover, closedPopover === popover else {
			return
		}
		popover = nil
	}
}

private extension NotificationsPopoverController {

	/// Asks in a sheet on the main window, which closes the popover, then deletes every notification.
	func confirmDeleteAll() {
		let alert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = MacStoryListStrings.deleteAllNotificationsConfirmationTitle
		let deleteButton = alert.addButton(withTitle: MacStoryListStrings.deleteAllNotificationsTitle)
		deleteButton.hasDestructiveAction = true
		alert.addButton(withTitle: MacStoryListStrings.cancelTitle)

		close()
		guard let window = mainWindowController?.window else {
			if alert.runModal() == .alertFirstButtonReturn {
				StoryNotificationCenter.shared.deleteAll()
			}
			return
		}
		alert.beginSheetModal(for: window) { response in
			if response == .alertFirstButtonReturn {
				StoryNotificationCenter.shared.deleteAll()
			}
		}
	}

	static let systemNotificationSettingsURLString = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"

	/// Settings on Notifications. From the empty list's button while the system has notifications
	/// off for Wireloom, the system's notification settings instead, as the button then says.
	static func openSettings(systemSettingsWhenDenied: Bool) {
		if systemSettingsWhenDenied, StoryNotificationCenter.shared.authorizationStatus == .denied, let url = URL(string: systemNotificationSettingsURLString) {
			NSWorkspace.shared.open(url)
			return
		}
		NotificationsPreferences.show()
	}
}

// MARK: - NotificationsPopoverView

/// The list, a hairline, and the bar with the menu and Notification Settings….
private struct NotificationsPopoverView: View {

	let highlightedRecordID: String?
	let onOpenStory: (Story, StoryNotificationRecord) -> Void
	let onOpenSettings: () -> Void
	let onChooseTopics: () -> Void
	let showNotificationSettings: () -> Void
	let deleteAll: () -> Void

	/// Goes up when the notifications change, so the menu's items are enabled as they are now.
	@State private var revision = 0

	var body: some View {
		VStack(spacing: 0.0) {
			StoryNotificationsListView(highlightedRecordID: highlightedRecordID, onOpenStory: onOpenStory, onOpenSettings: onOpenSettings, onChooseTopics: onChooseTopics)
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			Divider()
			HStack {
				Spacer()
				moreMenu
				Button(action: showNotificationSettings) {
					Text(verbatim: MacStoryListStrings.notificationSettingsTitle)
				}
			}
			.padding(.horizontal, 12.0)
			.padding(.vertical, 10.0)
		}
		.frame(width: NotificationsPopoverController.contentSize.width, height: NotificationsPopoverController.contentSize.height)
		.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
			revision += 1
		}
	}

	private var moreMenu: some View {
		_ = revision
		let center = StoryNotificationCenter.shared
		return Menu {
			Button(MacStoryListStrings.markAllNotificationsAsReadTitle) {
				center.markAllRead()
			}
			.disabled(center.unreadCount == 0)
			Button(MacStoryListStrings.deleteAllNotificationsEllipsisTitle, action: deleteAll)
				.disabled(center.records.isEmpty)
		} label: {
			Image(systemName: "ellipsis")
		}
		.menuIndicator(.hidden)
		.fixedSize()
		.help(MacStoryListStrings.notificationsMoreTitle)
		.accessibilityLabel(Text(verbatim: MacStoryListStrings.notificationsMoreTitle))
	}
}

// MARK: - NotificationsToolbarButton

/// The Notifications toolbar item's button: a bell, with a red dot 7 points across at its top
/// right while any notification is unseen. The symbol is drawn by an image view inside the
/// button, as the Summarize button's is, so the dot can sit on it.
final class NotificationsToolbarButton: NSButton {

	var showsUnseenDot = false {
		didSet {
			if showsUnseenDot != oldValue {
				dotView.isHidden = !showsUnseenDot
			}
		}
	}

	private static let dotDimension: CGFloat = 7.0

	private let symbolView: NSImageView = {
		let imageView = NSImageView()
		imageView.imageScaling = .scaleProportionallyDown
		imageView.translatesAutoresizingMaskIntoConstraints = false
		return imageView
	}()

	private let dotView = NotificationsDotView()

	override var isEnabled: Bool {
		didSet {
			symbolView.isEnabled = isEnabled
		}
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	/// Clicks on the symbol and the dot are the button's.
	override func hitTest(_ point: NSPoint) -> NSView? {
		super.hitTest(point) == nil ? nil : self
	}

	override func accessibilityLabel() -> String? {
		MacStoryListStrings.notificationsTitle
	}

	override func accessibilityValue() -> Any? {
		showsUnseenDot ? MacStoryListStrings.unseenNotificationsAccessibilityValue : nil
	}

	private func commonInit() {
		wantsLayer = true
		bezelStyle = .texturedRounded
		title = ""
		image = nil
		widthAnchor.constraint(equalTo: heightAnchor).isActive = true

		symbolView.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)
		addSubview(symbolView)
		dotView.translatesAutoresizingMaskIntoConstraints = false
		dotView.isHidden = true
		addSubview(dotView)
		NSLayoutConstraint.activate([
			symbolView.centerXAnchor.constraint(equalTo: centerXAnchor),
			symbolView.centerYAnchor.constraint(equalTo: centerYAnchor),
			dotView.widthAnchor.constraint(equalToConstant: Self.dotDimension),
			dotView.heightAnchor.constraint(equalToConstant: Self.dotDimension),
			dotView.centerXAnchor.constraint(equalTo: symbolView.trailingAnchor, constant: -2.0),
			dotView.centerYAnchor.constraint(equalTo: symbolView.topAnchor, constant: 2.5)
		])
	}
}

/// The red dot.
private final class NotificationsDotView: NSView {

	override func draw(_ dirtyRect: NSRect) {
		NSColor.systemRed.setFill()
		NSBezierPath(ovalIn: bounds).fill()
	}
}
