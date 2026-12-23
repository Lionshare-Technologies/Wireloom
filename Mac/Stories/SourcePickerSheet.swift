//
//  SourcePickerSheet.swift
//  Wireloom
//
//  The introduction's Choose Your Sources step on Mac
//  (Technotes/PrePublishDesign.md 3.2, frame 3e): the source picker as a
//  sheet on the main window, 640 × 620 points, which can be made taller.
//  Follow Topics comes after it in the introduction. See StoryIntroductionSheet.swift
//  for when it is presented.
//
//  From Add Feed the picker is shown by AddFeedModeSwitcher, and other code
//  opens that with `AppDelegate.showBrowseSources(_:)`.
//

import AppKit
import SwiftUI

@MainActor enum SourcePickerSheet {

	private static let sheetSize = NSSize(width: 640.0, height: 620.0)

	/// The sheet window for Choose Your Sources. `close` ends the sheet.
	static func makeSheetWindow(close: @escaping () -> Void) -> NSWindow {
		let pickerView = SourcePickerView(mode: .onboarding, close: close)
		let hostingController = NSHostingController(rootView: pickerView)
		// The sheet's size is set here, not by the picker's contents.
		hostingController.sizingOptions = []

		let sheetWindow = NSWindow(contentViewController: hostingController)
		sheetWindow.styleMask = [.titled, .resizable]
		sheetWindow.isReleasedWhenClosed = false
		sheetWindow.setContentSize(sheetSize)
		sheetWindow.contentMinSize = sheetSize
		sheetWindow.contentMaxSize = NSSize(width: sheetSize.width, height: CGFloat.greatestFiniteMagnitude)

		return sheetWindow
	}
}
