//
//  MainTimelineCoverageCellLayout.swift
//  Wireloom
//
//  A timeline cell layout with the coverage line added directly under the
//  feed name and date. It starts from the standard layout (default or
//  accessibility) and moves the text below that line down. A small
//  thumbnail beside the text stays where it is, directly below the feed
//  name and date line, and the coverage line ends before it. A thumbnail
//  below the text moves down with the text.
//
//  A row that shows no feed name, which is every row of the Stories and
//  Coverage Gaps lists, has the coverage line where the feed name would
//  be: on the date’s line, from the text’s left edge to the date. Nothing
//  else in the row moves. At accessibility text sizes the feed name and
//  the date are on separate lines, and the date already has the first
//  line when there is no feed name, so the coverage line stays stacked
//  under the date there.
//

import UIKit

struct MainTimelineCoverageCellLayout: MainTimelineCellLayout {

	static let coverageLineMarginTop: CGFloat = 3.0

	let height: CGFloat
	let unreadIndicatorRect: CGRect
	let starRect: CGRect
	let iconImageRect: CGRect
	let titleRect: CGRect
	let summaryRect: CGRect
	let feedNameRect: CGRect
	let dateRect: CGRect
	let thumbnailRect: CGRect
	let separatorRect: CGRect
	let coverageRect: CGRect

	/// - Parameters:
	///   - takesPlaceOfFeedName: True when the row shows no feed name, so the coverage line goes on the date’s line.
	///   - hasSmallThumbnail: True when the row has a small thumbnail, which at regular text sizes is beside the text.
	///   - updatedTagReserve: The room a coverage line on the date’s line leaves before the date, for a saved story’s
	///     Updated tag and the space after it (MainTimelineStoryRowLayout.swift).
	init(standard: MainTimelineCellLayout, summary: CoverageSummary, style: TimelineCoverageStyle, isAccessibilityCategory: Bool, takesPlaceOfFeedName: Bool, hasSmallThumbnail: Bool, updatedTagReserve: CGFloat = 0.0) {
		if takesPlaceOfFeedName && !isAccessibilityCategory {
			self.init(standardWithCoverageLineOnDateLine: standard, summary: summary, style: style, updatedTagReserve: updatedTagReserve)
		} else {
			self.init(standardWithCoverageLineUnderDate: standard, summary: summary, style: style, isAccessibilityCategory: isAccessibilityCategory, thumbnailIsBesideText: hasSmallThumbnail && !isAccessibilityCategory)
		}
	}

	/// The standard layout with the coverage line under the feed name and date, and the text below it moved down.
	/// A thumbnail beside the text stays in place, and the line ends before one on the trailing side.
	private init(standardWithCoverageLineUnderDate standard: MainTimelineCellLayout, summary: CoverageSummary, style: TimelineCoverageStyle, isAccessibilityCategory: Bool, thumbnailIsBesideText: Bool) {
		// The line spans the text area. In the default layout the date ends at
		// the text area’s right edge; the accessibility layout has no thumbnail beside the text.
		let lineOriginX = standard.separatorRect.minX
		var lineMaxX = isAccessibilityCategory ? standard.separatorRect.maxX : standard.dateRect.maxX
		if thumbnailIsBesideText && standard.thumbnailRect.width > 0.0 && standard.thumbnailRect.minX > lineOriginX {
			lineMaxX = min(lineMaxX, standard.thumbnailRect.minX - MainTimelineDefaultCellLayout.thumbnailMarginLeft)
		}
		let lineWidth = max(0.0, lineMaxX - lineOriginX)
		let lineLayout = TimelineCoverageLineLayout(summary: summary, style: style, width: lineWidth, isAccessibilityCategory: isAccessibilityCategory)

		let insertionY = max(standard.feedNameRect.maxY, standard.dateRect.maxY)
		let addedHeight = lineLayout.height + Self.coverageLineMarginTop
		func movedDown(_ rect: CGRect) -> CGRect {
			guard rect.height > 0.0, rect.minY >= insertionY else {
				return rect
			}
			return rect.offsetBy(dx: 0.0, dy: addedHeight)
		}

		let coverageRect = CGRect(x: lineOriginX, y: insertionY + Self.coverageLineMarginTop, width: lineWidth, height: lineLayout.height)
		let titleRect = movedDown(standard.titleRect)
		let summaryRect = movedDown(standard.summaryRect)
		let thumbnailRect = thumbnailIsBesideText ? standard.thumbnailRect : movedDown(standard.thumbnailRect)
		let iconImageRect = standard.iconImageRect

		var contentMaxY = coverageRect.maxY
		for rect in [titleRect, summaryRect, thumbnailRect, iconImageRect] {
			contentMaxY = max(contentMaxY, rect.maxY)
		}

		self.height = max(standard.height, contentMaxY + MainTimelineDefaultCellLayout.cellPadding.bottom)
		self.unreadIndicatorRect = standard.unreadIndicatorRect
		self.starRect = standard.starRect
		self.iconImageRect = iconImageRect
		self.titleRect = titleRect
		self.summaryRect = summaryRect
		self.feedNameRect = standard.feedNameRect
		self.dateRect = standard.dateRect
		self.thumbnailRect = thumbnailRect
		self.separatorRect = standard.separatorRect
		self.coverageRect = coverageRect
	}

	/// The standard layout, with the coverage line on the date’s line, from the text’s left edge
	/// to the date, as the feed name is when it is shown. The date keeps its full width, and the
	/// coverage line truncates to what is left.
	private init(standardWithCoverageLineOnDateLine standard: MainTimelineCellLayout, summary: CoverageSummary, style: TimelineCoverageStyle, updatedTagReserve: CGFloat) {
		let lineOriginX = standard.separatorRect.minX
		let lineWidth = max(0.0, floor(standard.dateRect.minX - MainTimelineDefaultCellLayout.feedRightMargin - updatedTagReserve - lineOriginX))
		let lineLayout = TimelineCoverageLineLayout(summary: summary, style: style, width: lineWidth, isAccessibilityCategory: false)
		let lineOriginY = floor(standard.dateRect.midY - (lineLayout.height / 2.0))
		let coverageRect = lineWidth > 0.0 ? CGRect(x: lineOriginX, y: lineOriginY, width: lineWidth, height: lineLayout.height) : CGRect.zero

		self.height = max(standard.height, coverageRect.maxY + MainTimelineDefaultCellLayout.cellPadding.bottom)
		self.unreadIndicatorRect = standard.unreadIndicatorRect
		self.starRect = standard.starRect
		self.iconImageRect = standard.iconImageRect
		self.titleRect = standard.titleRect
		self.summaryRect = standard.summaryRect
		self.feedNameRect = standard.feedNameRect
		self.dateRect = standard.dateRect
		self.thumbnailRect = standard.thumbnailRect
		self.separatorRect = standard.separatorRect
		self.coverageRect = coverageRect
	}
}
