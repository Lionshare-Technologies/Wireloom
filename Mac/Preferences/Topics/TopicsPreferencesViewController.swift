//
//  TopicsPreferencesViewController.swift
//  Wireloom
//
//  The Topics pane in Settings (Technotes/Wireloom12Design.md, section 6).
//  The pane is SwiftUI (TopicsPreferencesView) in a hosting controller, inside
//  a plain view of a fixed size, which is what the Settings window sizes
//  itself to.
//

import AppKit
import SwiftUI

final class TopicsPreferencesViewController: NSViewController {

	static let paneSize = NSSize(width: 720.0, height: 520.0)

	private let model = TopicsPreferencesModel()

	override func loadView() {
		let containerView = NSView(frame: NSRect(origin: NSPoint.zero, size: Self.paneSize))

		let hostingController = NSHostingController(rootView: TopicsPreferencesView(model: model))
		// The pane's size is set here, not by its contents.
		hostingController.sizingOptions = []
		addChild(hostingController)

		let hostingView = hostingController.view
		hostingView.frame = containerView.bounds
		hostingView.autoresizingMask = [.width, .height]
		containerView.addSubview(hostingView)

		view = containerView
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		model.closeWindow = { [weak self] in
			self?.view.window?.close()
		}
	}

	// MARK: - API

	/// True while the topic in the editor has changes that are not saved.
	var hasUnsavedChanges: Bool {
		model.hasUnsavedChanges
	}

	/// Selects a topic, after asking about unsaved changes when there are any.
	func show(topicID: String) {
		model.show(topicID: topicID)
	}

	/// Asks Save / Discard / Cancel, and closes the window unless the answer is Cancel.
	func confirmClosingWindow() {
		model.request(.closeWindow)
	}
}
