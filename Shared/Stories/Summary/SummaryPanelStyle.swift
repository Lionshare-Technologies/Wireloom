//
//  SummaryPanelStyle.swift
//  Wireloom
//
//  The AI Summary panel's sizes, text styles and symbols (design 4.1, 4.2
//  and 12.2), in one place for all three platforms.
//

import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Sizes of the panel (design 4, 4.1, 4.2).
enum SummaryPanelMetrics {

	/// The vertical gap between blocks.
	static let blockSpacing: CGFloat = 20.0
	static let bottomPadding: CGFloat = 20.0
	/// Cards and notices.
	static let cardCornerRadius: CGFloat = 16.0
	static let cardPadding: CGFloat = 14.0
	static let noticePadding: CGFloat = 12.0
	static let noticeSpacing: CGFloat = 8.0
	static let noticeSymbolSize: CGFloat = 17.0
	static let coverageBarHeight: CGFloat = 6.0
	static let leanDotSize: CGFloat = 10.0
	static let leanRingLineWidth: CGFloat = 1.5
	static let sideBarWidth: CGFloat = 3.0
	static let sideBarGap: CGFloat = 12.0
	static let sideRowSpacing: CGFloat = 14.0
	static let bulletSize: CGFloat = 5.0
	static let bulletIndent: CGFloat = 14.0
	static let bulletSpacing: CGFloat = 8.0
	static let sectionSpacing: CGFloat = 8.0
	static let textLineSpacing: CGFloat = 2.0
	/// The idle and error layouts.
	static let stateTopPadding: CGFloat = 24.0
	static let stateSpacing: CGFloat = 16.0
	static let stateSymbolSize: CGFloat = 36.0
	/// With Increase Contrast, lean marks get this outline.
	static let contrastOutlineWidth: CGFloat = 1.0
	static let contrastOutlineOpacity: Double = 0.3

	#if os(macOS)
	/// The popover's width.
	static let popoverWidth: CGFloat = 400.0
	static let horizontalMargin: CGFloat = 16.0
	static let popoverHeaderHeight: CGFloat = 36.0
	static let popoverMinimumHeight: CGFloat = 220.0
	static let popoverMaximumHeight: CGFloat = 640.0
	static let sourceRowMinimumHeight: CGFloat = 28.0
	#else
	/// The popover's width on iPad.
	static let popoverWidth: CGFloat = 440.0
	static let horizontalMargin: CGFloat = 20.0
	static let popoverHeaderHeight: CGFloat = 44.0
	static let popoverMinimumHeight: CGFloat = 240.0
	static let popoverMaximumHeight: CGFloat = 720.0
	static let sourceRowMinimumHeight: CGFloat = 44.0
	#endif

	/// The popover's height for content of `contentHeight`, header included, up to `maximumHeight`.
	static func popoverHeight(contentHeight: CGFloat, maximumHeight: CGFloat) -> CGFloat {
		let fittingHeight = popoverHeaderHeight + contentHeight
		return min(max(fittingHeight, popoverMinimumHeight), maximumHeight)
	}
}

/// The popover's background on iPad: opaque, so the article behind the popover does not show
/// through the panel's text. On Mac the popover's own material is the background.
struct SummaryPopoverBackground: ViewModifier {

	func body(content: Content) -> some View {
		#if os(macOS)
		content
		#else
		content
			.background(Color(uiColor: UIColor.systemBackground))
		#endif
	}
}

/// The panel's text styles (design 4.2). They scale with Dynamic Type on
/// iPhone and iPad; on Mac they are the fixed sizes of the named styles.
enum SummaryTextRole {
	case lead
	case summaryText
	case sectionHeader
	case sourceName
	case footnote
	case timestamp
	case stateTitle
	case stateMessage

	#if os(macOS)
	var font: Font {
		switch self {
		case .lead, .stateTitle:
			Font.title2.weight(.semibold)
		case .summaryText:
			Font.title3
		case .sectionHeader:
			Font.body.weight(.semibold)
		case .sourceName, .stateMessage:
			Font.body
		case .footnote:
			Font.callout
		case .timestamp:
			Font.subheadline
		}
	}
	#else
	var font: Font {
		switch self {
		case .lead, .stateTitle:
			Font.title3.weight(.semibold)
		case .summaryText:
			Font.body
		case .sectionHeader:
			Font.subheadline.weight(.semibold)
		case .sourceName, .stateMessage:
			Font.subheadline
		case .footnote:
			Font.footnote
		case .timestamp:
			Font.caption
		}
	}
	#endif
}

/// SF Symbol names the design asks for, with a stand-in for each name that
/// could not be checked against the symbol set when this was written
/// (design 12.2). The stand-in is used only when the system has no symbol
/// of the first name.
@MainActor enum SummarySymbol {

	/// The Summarize symbol: `text.line.3.summary`, or `sparkles`.
	static var summarize: String {
		resolved("text.line.3.summary")
	}

	/// `name` when the system has that symbol, otherwise its stand-in.
	static func resolved(_ name: String) -> String {
		if let known = resolvedNames[name] {
			return known
		}
		let resolvedName = exists(name) ? name : standIn(for: name)
		resolvedNames[name] = resolvedName
		return resolvedName
	}

	private static var resolvedNames = [String: String]()

	private static func standIn(for name: String) -> String {
		switch name {
		case "text.line.3.summary":
			"sparkles"
		case "key.slash":
			"key"
		case "exclamationmark.icloud":
			"exclamationmark.triangle"
		case "switch.2":
			"gearshape"
		case "text.justify.leading":
			"doc.text"
		case "gauge.with.dots.needle.100percent":
			"hourglass"
		case "doc.text.magnifyingglass":
			"doc.text"
		default:
			"exclamationmark.triangle"
		}
	}

	private static func exists(_ name: String) -> Bool {
		#if os(macOS)
		return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
		#else
		return UIImage(systemName: name) != nil
		#endif
	}
}

/// What the panel needs to know about the system's motion setting outside a view.
@MainActor enum SummaryMotion {

	static var isReduced: Bool {
		#if os(macOS)
		return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
		#else
		return UIAccessibility.isReduceMotionEnabled
		#endif
	}

	/// The animation for a change of state inside the panel (design 7).
	static var stateChange: Animation {
		isReduced ? Animation.easeInOut(duration: 0.2) : Animation.smooth(duration: 0.3)
	}

	/// The cross-fade when the panel moves to another article (design 4).
	static var articleChange: Animation {
		Animation.easeInOut(duration: 0.2)
	}
}
