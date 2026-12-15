//
//  StoryIntroductionSheet.swift
//  Wireloom
//
//  The introduction on Mac: the pages it is given (see
//  `StoryIntroduction.Page`), one sheet after another on the main window,
//  in order: Welcome, AI Summaries (StorySummaryIntroductionSheet.swift),
//  iCloud (CloudIntroductionPage) and Choose Your Sources
//  (SourcePickerSheet.swift). Each sheet begins only once the one before it
//  has ended. At launch it shows the pages not shown yet, once; the Debug
//  menu's Show Introduction shows them all. Each page is recorded as shown
//  when its sheet begins.
//

import AppKit
import SwiftUI
import RSCore

@MainActor enum StoryIntroductionSheet {

	/// Shows `pages` as sheets on `window`, one after another. Returns false,
	/// and shows nothing, when there are no pages or the window already has a
	/// sheet. The flow stops if something else takes the window between two
	/// sheets.
	@discardableResult static func present(_ pages: [StoryIntroduction.Page], on window: NSWindow) -> Bool {
		guard !pages.isEmpty, window.attachedSheet == nil else {
			return false
		}

		Task { @MainActor in
			for page in pages {
				guard window.attachedSheet == nil else {
					return
				}
				let sheetWindow = makeSheetWindow(for: page, on: window)
				StoryIntroduction.markPageShown(page)
				_ = await window.beginSheet(sheetWindow)
			}
		}
		return true
	}
}

private extension StoryIntroductionSheet {

	/// The Welcome page scrolls, so its sheet's size is set here: the width of
	/// the other introduction sheets, and the height its content takes at the
	/// default text size.
	static let welcomeSheetSize = NSSize(width: 480.0, height: 520.0)

	/// Tall enough for the iCloud page when iCloud can be used, with the
	/// switch showing, at the default text size.
	static let cloudSheetSize = NSSize(width: 480.0, height: 640.0)

	static func makeSheetWindow(for page: StoryIntroduction.Page, on window: NSWindow) -> NSWindow {
		let done = { [weak window] in
			endSheet(of: window)
		}
		switch page {
		case .welcome:
			return makeSheetWindow(rootView: StoryIntroductionSheetView(done: done).frame(width: welcomeSheetSize.width, height: welcomeSheetSize.height))
		case .summaries:
			return makeSheetWindow(rootView: StorySummaryIntroductionSheetView(model: StorySummaryChoiceModel(), done: done))
		case .cloud:
			return makeSheetWindow(rootView: CloudIntroductionPage(model: CloudIntroductionModel(), done: done).frame(width: cloudSheetSize.width, height: cloudSheetSize.height))
		case .sources:
			return SourcePickerSheet.makeSheetWindow(close: done)
		}
	}

	static func makeSheetWindow<Content: View>(rootView: Content) -> NSWindow {
		let hostingController = NSHostingController(rootView: rootView)
		let sheetWindow = NSWindow(contentViewController: hostingController)
		sheetWindow.styleMask = [.titled]
		sheetWindow.isReleasedWhenClosed = false
		sheetWindow.setContentSize(hostingController.view.fittingSize)
		return sheetWindow
	}

	static func endSheet(of window: NSWindow?) {
		guard let window, let sheetWindow = window.attachedSheet else {
			return
		}
		window.endSheet(sheetWindow, returnCode: .OK)
	}
}

// MARK: - StoryIntroductionSheetView

/// The Welcome page in its sheet. Return goes on, and so does Escape: the
/// page has nothing to cancel.
struct StoryIntroductionSheetView: View {

	let done: () -> Void

	var body: some View {
		StoryWelcomePage(done: done)
			.onExitCommand {
				done()
			}
	}
}

// MARK: - AppDelegate

extension AppDelegate {

	/// Adds Show Introduction to the end of the Debug menu, and shows on
	/// `window` the pages of the introduction that have not been shown.
	func prepareStoryIntroduction(window: NSWindow?) {
		if let debugMenu = debugMenuItem?.submenu {
			let item = NSMenuItem(title: "Show Introduction", action: #selector(showStoryIntroduction(_:)), keyEquivalent: "")
			item.target = self
			debugMenu.addItem(item)
		}

		guard !Platform.isRunningUnitTests, let window else {
			return
		}
		// After launch has finished, when the main window is on screen.
		Task { @MainActor in
			StoryIntroductionSheet.present(StoryIntroduction.pagesForLaunch(), on: window)
		}
	}

	@IBAction func showStoryIntroduction(_ sender: Any?) {
		let mainWindow = NSApplication.shared.windows.first { $0.windowController is MainWindowController }
		guard let mainWindow else {
			return
		}
		StoryIntroductionSheet.present(StoryIntroduction.allPages, on: mainWindow)
	}
}
