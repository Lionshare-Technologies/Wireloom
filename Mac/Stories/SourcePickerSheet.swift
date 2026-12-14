//
//  SourcePickerSheet.swift
//  Wireloom
//
//  The introduction's Choose Your Sources step on Mac
//  (Technotes/PrePublishDesign.md 3.2, frame 3e): the source picker as a
//  sheet on the main window, 640 × 620 points, which can be made taller.
//  It follows the AI Summaries sheet, and is shown once by itself to people
//  who saw the introduction before it had this step and who follow no
//  feeds. See StoryIntroductionSheet.swift for when it is presented.
//
//  From Add Feed the picker is shown by AddFeedModeSwitcher, and other code
//  opens that with `AppDelegate.showBrowseSources(_:)`.
//

import AppKit
import SwiftUI

@MainActor enum SourcePickerSheet {

	private static let sheetSize = NSSize(width: 640.0, height: 620.0)

	/// Shows Choose Your Sources as a sheet on `window`, and records that it
	/// was shown. Returns false, and shows nothing, when the window already
	/// has a sheet.
	@discardableResult static func present(on window: NSWindow) -> Bool {
		guard window.attachedSheet == nil else {
			return false
		}

		let pickerView = SourcePickerView(mode: .onboarding, close: { [weak window] in
			guard let window, let sheetWindow = window.attachedSheet else {
				return
			}
			window.endSheet(sheetWindow, returnCode: .OK)
		})
		let hostingController = NSHostingController(rootView: pickerView)
		// The sheet's size is set here, not by the picker's contents.
		hostingController.sizingOptions = []

		let sheetWindow = NSWindow(contentViewController: hostingController)
		sheetWindow.styleMask = [.titled, .resizable]
		sheetWindow.isReleasedWhenClosed = false
		sheetWindow.setContentSize(sheetSize)
		sheetWindow.contentMinSize = sheetSize
		sheetWindow.contentMaxSize = NSSize(width: sheetSize.width, height: CGFloat.greatestFiniteMagnitude)

		window.beginSheet(sheetWindow)
		SourcePickerIntroduction.wasShown = true
		return true
	}
}
