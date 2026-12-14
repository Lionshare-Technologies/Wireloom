//
//  StoryIntroductionSheet.swift
//  Wireloom
//
//  The introduction on Mac: a sheet on the main window with the three
//  topics, a button that opens the Feed Lean Labels list, and Continue,
//  followed by a second sheet where the user chooses how AI summaries are
//  written (StorySummaryIntroductionSheet.swift), and a third, Choose Your
//  Sources (SourcePickerSheet.swift). It is shown once, at the first launch
//  with stories, and can be opened again from the Debug menu. People who
//  saw the introduction before it had the summary sheet are shown that
//  sheet once, by itself; people who saw it before it had Choose Your
//  Sources are shown that once, by itself, and only if they follow no feeds.
//

import AppKit
import SwiftUI
import RSCore

@MainActor enum StoryIntroductionSheet {

	/// Shows the introduction as a sheet on `window`, then the summary sheet,
	/// then Choose Your Sources. Returns false, and shows nothing, when the
	/// window already has a sheet.
	@discardableResult static func present(on window: NSWindow) -> Bool {
		guard window.attachedSheet == nil else {
			return false
		}

		let sheetView = StoryIntroductionSheetView(showFeedLeanLabels: { [weak window] in
			endSheet(of: window, returnCode: .continue)
		}, done: { [weak window] in
			endSheet(of: window, returnCode: .OK)
		})
		let sheetWindow = makeSheetWindow(rootView: sheetView)

		Task { @MainActor in
			let response = await window.beginSheet(sheetWindow)
			// The introduction is gone by now, so the list can take its place.
			if response == .continue, window.attachedSheet == nil {
				let labelsView = FeedLeanLabelsSheetView(done: { [weak window] in
					endSheet(of: window, returnCode: .OK)
				})
				_ = await window.beginSheet(makeSheetWindow(rootView: labelsView))
			}
			// Then how summaries are written, and last the sources.
			presentSummaryChoice(on: window, followedBySources: true)
		}
		return true
	}

	/// Shows the sheet where the user chooses how AI summaries are written,
	/// and records that it was shown. With `followedBySources`, Choose Your
	/// Sources is shown when that sheet closes. Returns false, and shows
	/// nothing, when the window already has a sheet.
	@discardableResult static func presentSummaryChoice(on window: NSWindow, followedBySources: Bool = false) -> Bool {
		guard window.attachedSheet == nil else {
			return false
		}
		let model = StorySummaryChoiceModel()
		let sheetView = StorySummaryIntroductionSheetView(model: model, done: { [weak window] in
			endSheet(of: window, returnCode: .OK)
		})
		let sheetWindow = makeSheetWindow(rootView: sheetView)
		StorySummaryIntroduction.wasShown = true
		Task { @MainActor in
			_ = await window.beginSheet(sheetWindow)
			if followedBySources {
				SourcePickerSheet.present(on: window)
			}
		}
		return true
	}
}

private extension StoryIntroductionSheet {

	static func makeSheetWindow<Content: View>(rootView: Content) -> NSWindow {
		let hostingController = NSHostingController(rootView: rootView)
		let sheetWindow = NSWindow(contentViewController: hostingController)
		sheetWindow.styleMask = [.titled]
		sheetWindow.isReleasedWhenClosed = false
		sheetWindow.setContentSize(hostingController.view.fittingSize)
		return sheetWindow
	}

	static func endSheet(of window: NSWindow?, returnCode: NSApplication.ModalResponse) {
		guard let window, let sheetWindow = window.attachedSheet else {
			return
		}
		window.endSheet(sheetWindow, returnCode: returnCode)
	}
}

// MARK: - StoryIntroductionSheetView

struct StoryIntroductionSheetView: View {

	let showFeedLeanLabels: () -> Void
	let done: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: StoryIntroduction.title)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				ForEach(StoryIntroduction.topics) { topic in
					StoryIntroductionTopicView(topic: topic)
				}
			}
			.padding(20.0)
			Divider()
			HStack {
				Button {
					showFeedLeanLabels()
				} label: {
					Text("Label Feeds…", comment: "Stories preferences: button that opens the list of feed lean labels")
				}
				Spacer()
				Button {
					done()
				} label: {
					Text("Continue", comment: "Introduction: button that goes on to the next screen")
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 480.0)
		.onExitCommand {
			done()
		}
	}
}

// MARK: - AppDelegate

extension AppDelegate {

	/// Adds Show Introduction to the end of the Debug menu, and shows the
	/// introduction on `window` if it has never been shown. If it has, but
	/// from before it had the summary sheet, shows that sheet by itself. If
	/// both have, but from before there was Choose Your Sources, shows that
	/// by itself, and only to someone who follows no feeds.
	func prepareStoryIntroduction(window: NSWindow?) {
		if let debugMenu = debugMenuItem?.submenu {
			let item = NSMenuItem(title: "Show Introduction", action: #selector(showStoryIntroduction(_:)), keyEquivalent: "")
			item.target = self
			debugMenu.addItem(item)
		}

		guard !Platform.isRunningUnitTests, let window else {
			return
		}
		let needsIntroduction = !StoryIntroduction.wasShown
		let needsSummaryChoice = !StorySummaryIntroduction.wasShown
		// Not asked while the whole introduction is still to come: it ends with the sources.
		let needsSources = !needsIntroduction && SourcePickerIntroduction.needsShowingByItself()
		guard needsIntroduction || needsSummaryChoice || needsSources else {
			return
		}
		// After launch has finished, when the main window is on screen.
		Task { @MainActor in
			if needsIntroduction {
				if StoryIntroductionSheet.present(on: window) {
					StoryIntroduction.wasShown = true
				}
			} else if needsSummaryChoice {
				StoryIntroductionSheet.presentSummaryChoice(on: window, followedBySources: needsSources)
			} else {
				SourcePickerSheet.present(on: window)
			}
		}
	}

	@IBAction func showStoryIntroduction(_ sender: Any?) {
		let mainWindow = NSApplication.shared.windows.first { $0.windowController is MainWindowController }
		guard let mainWindow else {
			return
		}
		StoryIntroductionSheet.present(on: mainWindow)
	}
}
