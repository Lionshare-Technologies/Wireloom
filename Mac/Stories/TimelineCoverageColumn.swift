//
//  TimelineCoverageColumn.swift
//  Wireloom
//
//  The Coverage column of the timeline's column layout. A row whose article
//  belongs to a story with two or more sources shows the same coverage line
//  as the standard layout: the bar, the source count and, for an open coverage
//  gap, the badge; in Coverage Gaps, the gap side’s dots and count. Other
//  rows leave the column empty.
//
//  The column is not one of `TimelineColumn`'s cases, because every one of
//  those sorts the timeline, and coverage is not something articles are
//  sorted by. It is added after them, and its header does nothing when clicked.
//

import AppKit
import RSCore
import Articles

@MainActor enum TimelineCoverageColumn {

	static let identifier = NSUserInterfaceItemIdentifier("wireloomCoverage")

	private static let width: CGFloat = 150.0
	private static let minimumWidth: CGFloat = 70.0
	private static let maximumWidth: CGFloat = 2000.0

	static var headerTitle: String {
		NSLocalizedString("Coverage", comment: "Title of the article view section that lists a story’s sources")
	}

	static func makeTableColumn() -> NSTableColumn {
		let column = NSTableColumn(identifier: identifier)
		column.headerCell = TimelineColumnHeaderCell(textCell: headerTitle)
		column.width = width
		column.minWidth = minimumWidth
		column.maxWidth = maximumWidth
		column.resizingMask = .userResizingMask
		return column
	}
}

extension TimelineViewController {

	func coverageColumnCellView(row: Int) -> NSView? {
		let identifier = TimelineCoverageColumn.identifier
		let cell: TimelineCoverageColumnCellView
		if let reusedCell = tableView.makeView(withIdentifier: identifier, owner: nil) as? TimelineCoverageColumnCellView {
			cell = reusedCell
		} else {
			cell = TimelineCoverageColumnCellView()
			cell.identifier = identifier
		}
		cell.font = columnFont
		cell.style = isCoverageGapsList ? .coverageGap : .standard
		cell.summary = articles.articleAtRow(row).flatMap { StoryCoverageProvider.shared.timelineSummary(for: $0) }
		return cell
	}
}

// MARK: - TimelineCoverageColumnCellView

final class TimelineCoverageColumnCellView: NSTableCellView {

	var summary: CoverageSummary? {
		didSet {
			coverageLineView.summary = summary
			coverageLineView.isHidden = summary == nil
		}
	}

	var style: TimelineCoverageStyle {
		get {
			coverageLineView.style
		}
		set {
			coverageLineView.style = newValue
		}
	}

	var font: NSFont {
		get {
			coverageLineView.font
		}
		set {
			if coverageLineView.font != newValue {
				coverageLineView.font = newValue
				layoutCoverageLine()
			}
		}
	}

	override var backgroundStyle: NSView.BackgroundStyle {
		didSet {
			coverageLineView.backgroundStyle = backgroundStyle
		}
	}

	private let coverageLineView = TimelineCoverageLineView()

	private static let horizontalPadding: CGFloat = 8.0

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	override func layout() {
		super.layout()
		layoutCoverageLine()
	}

	override func resizeSubviews(withOldSize oldSize: NSSize) {
		super.resizeSubviews(withOldSize: oldSize)
		layoutCoverageLine()
	}
}

private extension TimelineCoverageColumnCellView {

	func commonInit() {
		coverageLineView.isHidden = true
		addSubview(coverageLineView)
	}

	/// One line of text high, centered in the row, with the same side padding as the other columns.
	func layoutCoverageLine() {
		let lineWidth = bounds.width - (Self.horizontalPadding * 2.0)
		guard lineWidth > 0.0, bounds.height > 0.0 else {
			return
		}
		let lineHeight = min(bounds.height, ceil(TimelineCoverageLineView.height(font: coverageLineView.font)))
		let originY = floor((bounds.height - lineHeight) / 2.0)
		coverageLineView.setFrameIfNotEqual(NSRect(x: Self.horizontalPadding, y: originY, width: lineWidth, height: lineHeight))
	}
}
