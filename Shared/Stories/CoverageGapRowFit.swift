//
//  CoverageGapRowFit.swift
//  Wireloom
//
//  How a timeline row's coverage line shares its width
//  (Technotes/CoverageGapsDesign.md 5.4, 6 and 7.1), for both apps.
//
//  A Coverage Gaps row: the dot strip, 6 points, the side name, 4 points,
//  the count, and an optional tail ("· Center 0 of 3") shown only when it
//  fits entirely. When space runs out the tail goes first, then the strip
//  shrinks to a track. The side name and the count never truncate.
//
//  Any other row: the coverage bar, 6 points, the source count, then the
//  badge (symbol and side). The bar shrinks first; the badge drops before
//  the count truncates.
//

import Foundation
import CoreGraphics

/// Which of the two coverage lines a row shows.
enum TimelineCoverageStyle: Sendable, Hashable {
	/// The coverage bar, the source count and, for an open gap, the badge.
	case standard
	/// Coverage Gaps: the dot strip, the side and its count.
	case coverageGap
}

/// The dot strip's form.
enum CoverageGapStripForm: Sendable, Hashable {
	/// One dot per source.
	case dots
	/// A track filled to covering of active, `width` points long.
	case track(width: CGFloat)
	/// No room for any strip.
	case none
}

/// Where a Coverage Gaps row's parts go, from left to right (leading to trailing).
struct CoverageGapRowFit: Sendable, Hashable {

	/// The strip draws dots up to this many sources, and a track above.
	static let maximumDots = 8
	static let trackWidth: CGFloat = 40.0
	static let minimumTrackWidth: CGFloat = 16.0
	static let dotSpacing: CGFloat = 2.0
	static let stripMarginTrailing: CGFloat = 6.0
	static let countMarginLeading: CGFloat = 4.0
	static let tailMarginLeading: CGFloat = 4.0

	let stripForm: CoverageGapStripForm
	let stripWidth: CGFloat
	let showsTail: Bool
	/// Where the side name starts.
	let sideOriginX: CGFloat
	let countOriginX: CGFloat
	let tailOriginX: CGFloat

	/// - Parameters:
	///   - markCount: The gap side's active sources.
	///   - dotSize: 6 points on iPhone and iPad, 5 on Mac.
	///   - tailWidth: Nil when the row has no tail.
	init(width: CGFloat, markCount: Int, dotSize: CGFloat, sideWidth: CGFloat, countWidth: CGFloat, tailWidth: CGFloat?) {
		let textWidth = sideWidth + Self.countMarginLeading + countWidth
		let preferredForm: CoverageGapStripForm = markCount <= Self.maximumDots ? .dots : .track(width: Self.trackWidth)
		let preferredStripWidth = Self.width(of: preferredForm, markCount: markCount, dotSize: dotSize)
		let stripSpace = preferredStripWidth > 0.0 ? preferredStripWidth + Self.stripMarginTrailing : 0.0

		var showsTail = false
		if let tailWidth, stripSpace + textWidth + Self.tailMarginLeading + tailWidth <= width {
			showsTail = true
		}

		var form = preferredForm
		if stripSpace + textWidth > width {
			// The tail has gone; now the strip becomes a track, as long as there is room.
			let roomForTrack = width - textWidth - Self.stripMarginTrailing
			if roomForTrack >= Self.minimumTrackWidth {
				form = .track(width: min(Self.trackWidth, floor(roomForTrack)))
			} else {
				form = .none
			}
		}
		if markCount <= 0 {
			form = .none
		}

		let stripWidth = Self.width(of: form, markCount: markCount, dotSize: dotSize)
		let sideOriginX = stripWidth > 0.0 ? stripWidth + Self.stripMarginTrailing : 0.0
		let countOriginX = sideOriginX + sideWidth + Self.countMarginLeading
		self.stripForm = form
		self.stripWidth = stripWidth
		self.showsTail = showsTail
		self.sideOriginX = sideOriginX
		self.countOriginX = countOriginX
		self.tailOriginX = countOriginX + countWidth + Self.tailMarginLeading
	}

	/// The strip's width in a form.
	static func width(of form: CoverageGapStripForm, markCount: Int, dotSize: CGFloat) -> CGFloat {
		switch form {
		case .dots:
			guard markCount > 0 else {
				return 0.0
			}
			return CGFloat(markCount) * dotSize + CGFloat(markCount - 1) * dotSpacing
		case .track(let width):
			return width
		case .none:
			return 0.0
		}
	}
}

/// Where a standard row's parts go: the bar, the count and the badge.
struct CoverageBadgeRowFit: Sendable, Hashable {

	static let preferredBarWidth: CGFloat = 56.0
	static let minimumBarWidth: CGFloat = 24.0
	static let barMarginTrailing: CGFloat = 6.0
	/// Between the count and the badge's symbol.
	static let badgeMarginLeading: CGFloat = 4.0
	/// Between the badge's symbol and its side name.
	static let badgeSymbolMarginTrailing: CGFloat = 3.0

	let barWidth: CGFloat
	let showsBadge: Bool
	let countOriginX: CGFloat
	/// The count's width, cut to what is left when even the bar at its minimum and the count do not fit.
	let countWidth: CGFloat
	let badgeSymbolOriginX: CGFloat
	let badgeTextOriginX: CGFloat

	/// - Parameter badgeTextWidth: The badge's side name; nil when the row has no badge.
	init(width: CGFloat, countWidth: CGFloat, badgeSymbolWidth: CGFloat, badgeTextWidth: CGFloat?) {
		var badgeWidth: CGFloat = 0.0
		if let badgeTextWidth {
			badgeWidth = Self.badgeMarginLeading + badgeSymbolWidth + Self.badgeSymbolMarginTrailing + badgeTextWidth
		}
		let minimumWithBadge = Self.minimumBarWidth + Self.barMarginTrailing + countWidth + badgeWidth
		let showsBadge = badgeTextWidth != nil && minimumWithBadge <= width
		let textWidth = countWidth + (showsBadge ? badgeWidth : 0.0)

		// The bar gives up width before the text does, and is never wider than the line itself.
		let widthLeftForBar = width - Self.barMarginTrailing - textWidth
		let barWidth = min(max(0.0, width), max(Self.minimumBarWidth, min(Self.preferredBarWidth, widthLeftForBar)))
		let countOriginX = barWidth + Self.barMarginTrailing
		let fittedCountWidth = max(0.0, min(countWidth, width - countOriginX))

		self.barWidth = barWidth
		self.showsBadge = showsBadge
		self.countOriginX = countOriginX
		self.countWidth = fittedCountWidth
		let symbolOriginX = countOriginX + fittedCountWidth + Self.badgeMarginLeading
		self.badgeSymbolOriginX = symbolOriginX
		self.badgeTextOriginX = symbolOriginX + badgeSymbolWidth + Self.badgeSymbolMarginTrailing
	}
}
