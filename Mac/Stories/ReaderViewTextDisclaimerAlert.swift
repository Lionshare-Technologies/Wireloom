//
//  ReaderViewTextDisclaimerAlert.swift
//  Wireloom
//
//  The disclaimer shown before Use Reader View Text is turned on
//  (Technotes/PrePublishDesign.md 1.2): an alert sheet on the window that
//  owns the AI Summary or Coverage Gap panel, or on the Settings window.
//  Cancel is the default button, for Return and for Escape, and changes
//  nothing; I Understand, Turn On records the agreement and turns the
//  setting on.
//

import AppKit

@MainActor enum ReaderViewTextDisclaimerAlert {

	/// Shows the disclaimer as a sheet on `window`. `completion` is called
	/// when the sheet has ended, with true when the setting was turned on.
	static func beginSheet(for window: NSWindow, completion: @escaping @MainActor (Bool) -> Void) {
		let alert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = StorySummaryStrings.readerViewTextDisclaimerTitle
		alert.informativeText = StorySummaryStrings.readerViewTextDisclaimerMessage
		// The first button is the default one: Return presses it.
		alert.addButton(withTitle: StorySummaryStrings.readerViewTextDisclaimerCancelTitle)
		alert.addButton(withTitle: StorySummaryStrings.readerViewTextDisclaimerAcceptTitle)

		let escapeKeyMonitor = SheetEscapeKeyMonitor()
		escapeKeyMonitor.start(sheet: alert.window, of: window)
		alert.beginSheetModal(for: window) { response in
			escapeKeyMonitor.stop()
			let didAccept = response == .alertSecondButtonReturn
			if didAccept {
				StorySummarySettings.acceptReaderViewTextDisclaimer()
			}
			completion(didAccept)
		}
	}
}

/// Escape cancels the sheet. A default button answers Return only, and an
/// alert gives Escape to its Cancel button only when that is not the
/// default one, so the sheet's Cancel would otherwise not answer Escape.
@MainActor private final class SheetEscapeKeyMonitor {

	private var monitor: Any?

	func start(sheet sheetWindow: NSWindow, of hostWindow: NSWindow) {
		stop()
		let escapeKeyCode: UInt16 = 53
		monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
			guard event.keyCode == escapeKeyCode else {
				return event
			}
			let didCancel = MainActor.assumeIsolated {
				Self.cancel(sheetWindow, of: hostWindow)
			}
			return didCancel ? nil : event
		}
	}

	func stop() {
		if let monitor {
			NSEvent.removeMonitor(monitor)
		}
		monitor = nil
	}

	/// Ends the sheet as its first button, Cancel, does. False when the sheet is not showing.
	private static func cancel(_ sheetWindow: NSWindow, of hostWindow: NSWindow) -> Bool {
		guard hostWindow.attachedSheet === sheetWindow, sheetWindow.isKeyWindow else {
			return false
		}
		hostWindow.endSheet(sheetWindow, returnCode: .alertFirstButtonReturn)
		return true
	}
}
