//
//  NotificationsPreferencesViewController.swift
//  Wireloom
//
//  The Notifications pane in Settings (Technotes/Wireloom12Design.md,
//  section 6). The pane is SwiftUI (NotificationsPreferencesView) in a
//  hosting controller, inside a plain view of a fixed size, which is what the
//  Settings window sizes itself to.
//

import AppKit
import SwiftUI

final class NotificationsPreferencesViewController: NSViewController {

	static let paneSize = NSSize(width: 560.0, height: 460.0)

	private let model = NotificationsPreferencesModel()

	override func loadView() {
		let containerView = NSView(frame: NSRect(origin: NSPoint.zero, size: Self.paneSize))

		let hostingController = NSHostingController(rootView: NotificationsPreferencesView(model: model))
		// The pane's size is set here, not by its contents.
		hostingController.sizingOptions = []
		addChild(hostingController)

		let hostingView = hostingController.view
		hostingView.frame = containerView.bounds
		hostingView.autoresizingMask = [.width, .height]
		containerView.addSubview(hostingView)

		view = containerView
	}

	override func viewWillAppear() {
		super.viewWillAppear()
		// The settings and the permission may have changed while the pane was not showing.
		model.refresh()
	}
}
