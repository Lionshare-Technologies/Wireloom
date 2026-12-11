//
//  CoverageGapSheets.swift
//  Wireloom
//
//  The sheets Coverage Gaps puts over the main window
//  (Technotes/CoverageGapsDesign.md 4.3 and 4.4): Your Feeds by Side, and
//  Feed Lean Labels for Label Feeds….
//

import AppKit
import SwiftUI

@MainActor enum CoverageGapSheets {

	static func feedsBySide(labelFeeds: @escaping () -> Void, close: @escaping () -> Void) -> NSViewController {
		let sheetView = FeedMixSheet(mix: CoverageGapModel.shared.feedMix, labelFeeds: labelFeeds, close: close)
		return NSHostingController(rootView: sheetView)
	}

	/// Feed Lean Labels, showing only the feeds with no label when `showsOnlyUnlabelled` is true and there are any.
	static func feedLeanLabels(showsOnlyUnlabelled: Bool, done: @escaping () -> Void) -> NSViewController {
		let sheetView = FeedLeanLabelsSheetView(showsOnlyUnlabelled: showsOnlyUnlabelled, done: done)
		return NSHostingController(rootView: sheetView)
	}
}
