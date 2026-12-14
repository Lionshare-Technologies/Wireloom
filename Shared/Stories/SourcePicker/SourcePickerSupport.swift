//
//  SourcePickerSupport.swift
//  Wireloom
//
//  What the source picker's views share (Technotes/PrePublishDesign.md 3):
//  where it is used, the flag for its onboarding step, the state that is
//  only the interface's (the chosen category, which sources are expanded,
//  the row the keyboard is on), and its sizes, type and colours on each
//  platform.
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Account

/// Where the picker is shown.
enum SourcePickerMode: Hashable, Sendable {
	/// The introduction's Choose Your Sources step: with the header, and Skip for Now.
	case onboarding
	/// Add Feed's Browse Sources: no header, and Cancel.
	case addFeed
}

/// The two halves of Add Feed.
enum AddFeedMode: Int, Hashable, Sendable, CaseIterable {
	case browseSources
	case enterAddress

	var title: String {
		switch self {
		case .browseSources:
			SourceCatalogStrings.browseSourcesTitle
		case .enterAddress:
			SourceCatalogStrings.enterAddressTitle
		}
	}
}

/// The introduction's Choose Your Sources step. It was added after the
/// introduction and the AI Summaries screen, and has its own flag: people
/// who had already seen those are shown this step once, by itself, and only
/// if they follow no feeds at all.
@MainActor enum SourcePickerIntroduction {

	private static let wasShownKey = "sourcePickerIntroductionWasShown"

	/// True once the step has been shown, with the rest of the introduction
	/// or by itself, or once it was found not to be needed.
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}

	/// Whether the step still has to be shown by itself to someone who has
	/// seen the rest of the introduction. Someone who follows any feed is
	/// never interrupted: for them the step is recorded as shown.
	static func needsShowingByItself() -> Bool {
		guard !wasShown else {
			return false
		}
		if AccountManager.shared.anyAccountHasAtLeastOneFeed() {
			wasShown = true
			return false
		}
		return true
	}
}

/// The picker's interface state. The selection itself is in `SourceSelectionModel`.
@MainActor @Observable final class SourcePickerState {

	/// The chosen category chip. Nil is All.
	var selectedCategory: SourceCatalogCategory?
	/// The sources whose other feeds are showing.
	var expandedSourceIDs = Set<String>()
	/// The row the keyboard is on (Mac).
	var highlightedRowID: String?
	/// Raised by a click on a row, so the list takes the keyboard (Mac).
	var listFocusRequestCount = 0
	/// True while the list has the keyboard (Mac).
	var isListFocused = false
	var isShowingFailures = false
	var isShowingLeanExplanation = false
	/// The tallest the picker has been. The keyboard only makes it shorter,
	/// so this is the room it has without the keyboard.
	var tallestHeight: CGFloat = 0.0

	func isExpanded(_ item: SourceSelectionModel.SourceItem) -> Bool {
		expandedSourceIDs.contains(item.id)
	}

	func setExpanded(_ isExpanded: Bool, for item: SourceSelectionModel.SourceItem) {
		if isExpanded {
			expandedSourceIDs.insert(item.id)
		} else {
			expandedSourceIDs.remove(item.id)
		}
	}

	/// A click on a row puts the keyboard's row there.
	func rowWasActivated(_ rowID: String) {
		highlightedRowID = rowID
		listFocusRequestCount += 1
	}
}

/// One row of the list as the keyboard walks it: a source, or one of an
/// expanded source's other feeds.
enum SourcePickerRowReference: Hashable, Identifiable {
	case source(SourceSelectionModel.SourceItem)
	case feed(SourceCatalogFeed, SourceSelectionModel.SourceItem)

	var id: String {
		switch self {
		case .source(let item):
			Self.rowID(for: item)
		case .feed(let feed, _):
			Self.rowID(for: feed)
		}
	}

	static func rowID(for item: SourceSelectionModel.SourceItem) -> String {
		"source:" + item.id
	}

	static func rowID(for feed: SourceCatalogFeed) -> String {
		"feed:" + feed.url
	}
}

/// Sizes and type, from the approved frames 3a to 3g: 3e and 3f for Mac,
/// the others for iPhone and iPad.
enum SourcePickerMetrics {

	static let rowMinimumHeight: CGFloat = 60.0
	static let balanceBarHeight: CGFloat = 8.0
	static let headerHorizontalPadding: CGFloat = 20.0
	/// Below this height the header, search, balance strip and chips scroll with the list.
	static let minimumHeightForFixedTop: CGFloat = 560.0

	#if os(macOS)
	static let horizontalMargin: CGFloat = 20.0
	static let headerTopPadding: CGFloat = 20.0
	static let blockSpacing: CGFloat = 12.0
	static let chipSpacing: CGFloat = 6.0
	static let chipHeight: CGFloat = 24.0
	static let chipHorizontalPadding: CGFloat = 10.0
	static let chipsBottomPadding: CGFloat = 10.0
	static let rowLeadingPadding: CGFloat = 12.0
	static let rowTrailingPadding: CGFloat = 12.0
	static let rowSpacing: CGFloat = 10.0
	static let selectionCircleSize: CGFloat = 22.0
	static let feedSelectionCircleSize: CGFloat = 18.0
	static let tileSize: CGFloat = 28.0
	static let feedRowMinimumHeight: CGFloat = 36.0
	static let feedRowLeadingPadding: CGFloat = 52.0
	static let separatorLeadingInset: CGFloat = 92.0
	static let expandButtonSize: CGFloat = 24.0
	static let expandButtonHitSize: CGFloat = 28.0
	static let sectionHeaderLeadingPadding: CGFloat = 14.0
	static let sectionHeaderTopPadding: CGFloat = 8.0
	static let sectionHeaderBottomPadding: CGFloat = 2.0
	static let listCornerRadius: CGFloat = 10.0
	static let bottomBarVerticalPadding: CGFloat = 14.0
	static let progressMaximumWidth: CGFloat = 260.0

	static var titleFont: Font {
		Font.system(size: 20.0, weight: .bold)
	}
	static var introductionFont: Font {
		Font.body
	}
	static var nameFont: Font {
		Font.body
	}
	static var detailFont: Font {
		Font.subheadline
	}
	static var balanceFont: Font {
		Font.subheadline
	}
	static var chipFont: Font {
		Font.callout
	}
	static var sectionHeaderFont: Font {
		Font.subheadline.weight(.semibold)
	}
	static var subscribedFont: Font {
		Font.body
	}
	static var progressFont: Font {
		Font.body
	}
	#else
	static let horizontalMargin: CGFloat = 16.0
	static let headerTopPadding: CGFloat = 6.0
	static let blockSpacing: CGFloat = 12.0
	static let chipSpacing: CGFloat = 8.0
	static let chipHeight: CGFloat = 32.0
	static let chipHorizontalPadding: CGFloat = 14.0
	static let chipsBottomPadding: CGFloat = 10.0
	static let rowLeadingPadding: CGFloat = 18.0
	static let rowTrailingPadding: CGFloat = 16.0
	static let rowSpacing: CGFloat = 12.0
	static let selectionCircleSize: CGFloat = 28.0
	static let feedSelectionCircleSize: CGFloat = 24.0
	static let tileSize: CGFloat = 32.0
	static let feedRowMinimumHeight: CGFloat = 48.0
	static let feedRowLeadingPadding: CGFloat = 62.0
	static let separatorLeadingInset: CGFloat = 104.0
	static let expandButtonSize: CGFloat = 30.0
	static let expandButtonHitSize: CGFloat = 44.0
	static let sectionHeaderLeadingPadding: CGFloat = 20.0
	static let sectionHeaderTopPadding: CGFloat = 8.0
	static let sectionHeaderBottomPadding: CGFloat = 4.0
	static let searchFieldHeight: CGFloat = 38.0
	static let helpButtonSize: CGFloat = 28.0
	static let bottomBarVerticalPadding: CGFloat = 12.0

	static var titleFont: Font {
		Font.title.bold()
	}
	static var introductionFont: Font {
		Font.subheadline
	}
	static var nameFont: Font {
		Font.body
	}
	static var detailFont: Font {
		Font.caption
	}
	static var balanceFont: Font {
		Font.footnote
	}
	static var chipFont: Font {
		Font.subheadline.weight(.medium)
	}
	static var sectionHeaderFont: Font {
		Font.footnote.weight(.semibold)
	}
	static var subscribedFont: Font {
		Font.footnote
	}
	static var progressFont: Font {
		Font.subheadline.weight(.medium)
	}
	#endif
}

/// The picker's colours that are not SwiftUI's own semantic styles. All are system colours.
@MainActor enum SourcePickerColors {

	/// Chips, letter tiles, the search field on iOS and the empty balance strip.
	static var fill: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.tertiarySystemFill)
		#else
		return Color(uiColor: UIColor.secondarySystemFill)
		#endif
	}

	/// The round button that shows a source's other feeds.
	static var lightFill: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.quaternarySystemFill)
		#else
		return Color(uiColor: UIColor.tertiarySystemFill)
		#endif
	}

	/// Behind the list and its pinned headers.
	static var listBackground: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.textBackgroundColor)
		#else
		return Color(uiColor: UIColor.systemBackground)
		#endif
	}

	static var separator: Color {
		#if os(macOS)
		return Color(nsColor: NSColor.separatorColor)
		#else
		return Color(uiColor: UIColor.separator)
		#endif
	}

	#if os(macOS)
	/// The row the keyboard is on.
	static var keyboardHighlight: Color {
		Color(nsColor: NSColor.unemphasizedSelectedContentBackgroundColor)
	}
	#endif
}
