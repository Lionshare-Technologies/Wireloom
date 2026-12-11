//
//  TimelineCellLayout+Coverage.swift
//  Wireloom
//
//  Makes room in a timeline row for the coverage line, directly under the
//  feed name and date. Rows without coverage get the standard layout,
//  unchanged.
//
//  A row that shows no feed name, which is every row of the Stories and
//  Coverage Gaps lists, has the coverage line where the feed name would
//  be: on the date’s line, from the text’s left edge to the date. Nothing
//  else in the row moves and the row is no taller.
//

import AppKit

@MainActor extension TimelineCellLayout {

	static let coverageLineMarginTop: CGFloat = 3.0

	/// The layout for a cell. When `cellData` has coverage, the coverage line
	/// goes under the feed name and date, and the text below moves down.
	/// A small thumbnail and the icon stay where they are: the thumbnail is
	/// directly below the feed name and date line whether or not there is a
	/// coverage line, and the coverage line ends before it. A large
	/// thumbnail, which is below the text, moves down with the text.
	/// As with the standard layout, a `height` of zero means the height is calculated.
	static func layoutIncludingCoverageLine(width: CGFloat, height: CGFloat, cellData: TimelineCellData, appearance: TimelineCellAppearance) -> TimelineCellLayout {
		guard cellData.coverage != nil else {
			return TimelineCellLayout(width: width, height: height, cellData: cellData, appearance: appearance)
		}
		if cellData.showFeedName == .none {
			return layoutWithCoverageLineInPlaceOfFeedName(width: width, height: height, cellData: cellData, appearance: appearance)
		}

		let lineHeight = TimelineCoverageLineView.height(font: TimelineCoverageLineView.font(for: appearance))
		let addedHeight = lineHeight + coverageLineMarginTop

		// When a thumbnail moves down with the text, the standard layout is made
		// for a cell shorter by the line’s height, so the thumbnail, which is
		// fitted to the cell’s height, still fits once it has moved.
		let isCalculatingHeight = height <= 0.1
		let thumbnailMovesDown = appearance.showsLargeThumbnails
		var standardHeight = height
		if isCalculatingHeight {
			standardHeight = 0.0
		} else if thumbnailMovesDown {
			standardHeight = max(1.0, height - addedHeight)
		}
		let standard = TimelineCellLayout(width: width, height: standardHeight, cellData: cellData, appearance: appearance)

		let insertionY = max(standard.dateRect.maxY, standard.feedNameRect.maxY)
		func movedDown(_ rect: NSRect) -> NSRect {
			guard rect.height > 0.0, rect.minY >= insertionY else {
				return rect
			}
			return rect.offsetBy(dx: 0.0, dy: addedHeight)
		}

		// The text’s left edge, which is past the icon or a leading thumbnail. The title’s rect has it even when there is no title.
		let lineOriginX = standard.titleRect.minX
		// Beside a small thumbnail on the trailing side the line ends before it, with the gap the text has.
		var lineMaxX = standard.dateRect.maxX
		if !thumbnailMovesDown && standard.thumbnailRect.width > 0.0 && standard.thumbnailRect.minX > lineOriginX {
			lineMaxX = min(lineMaxX, standard.thumbnailRect.minX - appearance.thumbnailMarginLeft)
		}
		let lineWidth = max(0.0, lineMaxX - lineOriginX)
		let coverageRect = NSRect(x: lineOriginX, y: insertionY + coverageLineMarginTop, width: lineWidth, height: lineHeight)

		let titleRect = movedDown(standard.titleRect)
		let summaryRect = movedDown(standard.summaryRect)
		let textRect = movedDown(standard.textRect)
		let thumbnailRect = thumbnailMovesDown ? movedDown(standard.thumbnailRect) : standard.thumbnailRect
		let iconImageRect = standard.iconImageRect

		var separatorRect = standard.separatorRect
		var layoutHeight = height
		if isCalculatingHeight {
			var contentMaxY = coverageRect.maxY
			for rect in [titleRect, summaryRect, textRect, thumbnailRect, iconImageRect] {
				contentMaxY = max(contentMaxY, rect.maxY)
			}
			layoutHeight = max(standard.height, contentMaxY + standard.paddingBottom)
		} else {
			separatorRect.origin.y = height - 1.0
		}

		var layout = TimelineCellLayout(width: width, height: layoutHeight, feedNameRect: standard.feedNameRect, dateRect: standard.dateRect, titleRect: titleRect, numberOfLinesForTitle: standard.numberOfLinesForTitle, summaryRect: summaryRect, textRect: textRect, unreadIndicatorRect: standard.unreadIndicatorRect, starRect: standard.starRect, iconImageRect: iconImageRect, thumbnailRect: thumbnailRect, separatorRect: separatorRect, paddingBottom: standard.paddingBottom)
		layout.coverageRect = coverageRect
		return layout
	}

	/// The standard layout, with the coverage line in the rect the feed name has when it is shown:
	/// on the date’s line, wherever the feed name and date line is, ending before the date.
	/// The date keeps its full width, and the coverage line view truncates to what is left.
	static func layoutWithCoverageLineInPlaceOfFeedName(width: CGFloat, height: CGFloat, cellData: TimelineCellData, appearance: TimelineCellAppearance) -> TimelineCellLayout {
		var layout = TimelineCellLayout(width: width, height: height, cellData: cellData, appearance: appearance)

		// The text’s left edge, which is past the story’s image when the row has a small one. The title’s rect has it even when there is no title.
		let lineOriginX = layout.titleRect.minX
		let lineWidth = floor(layout.dateRect.minX - appearance.dateMarginLeft - lineOriginX)
		guard lineWidth > 0.0, layout.dateRect.height > 0.0 else {
			return layout
		}
		layout.coverageRect = NSRect(x: lineOriginX, y: layout.dateRect.minY, width: lineWidth, height: layout.dateRect.height)
		return layout
	}
}
