//
//  TimelineCoverageLineView.swift
//  Wireloom
//
//  The extra line on a timeline row whose article belongs to a story with
//  two or more sources (Technotes/CoverageGapsDesign.md 6 and 7.1).
//
//  In Coverage Gaps: the dot strip for the gap side, the side's name and
//  its count ("Right 0 of 5"), and a tail when it fits ("· Center 0 of 3").
//  In every other list: the coverage bar, the source count and, for an
//  open gap, the badge (the gap symbol and the side).
//

import AppKit
import RSCore

final class TimelineCoverageLineView: NSView {

	var summary: CoverageSummary? {
		didSet {
			if summary != oldValue {
				updateContents()
			}
		}
	}

	var style = TimelineCoverageStyle.standard {
		didSet {
			if style != oldValue {
				updateContents()
			}
		}
	}

	var font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize) {
		didSet {
			if font != oldValue {
				updateFonts()
			}
		}
	}

	/// The cell sets this from the row's selection. NSTableCellView also
	/// passes its own background style to subviews that have this property.
	@objc var backgroundStyle: NSView.BackgroundStyle = .normal {
		didSet {
			for label in [countLabel, flagLabel, tailLabel] {
				label.cell?.backgroundStyle = backgroundStyle
			}
			let isEmphasized = backgroundStyle == .emphasized
			barView.isOnEmphasizedSelection = isEmphasized
			stripView.isOnEmphasizedSelection = isEmphasized
			badgeSymbolView.contentTintColor = isEmphasized ? NSColor.white : NSColor.secondaryLabelColor
		}
	}

	private let barView = CoverageBarView()
	private let stripView = CoverageGapStripView()
	private let badgeSymbolView = NSImageView()
	private let countLabel = TimelineCoverageLineView.label()
	private let flagLabel = TimelineCoverageLineView.label()
	private let tailLabel = TimelineCoverageLineView.label()

	private static let barHeight: CGFloat = 6.0
	/// The strip's dots are 5 points on Mac (design 5.4).
	private static let dotSize: CGFloat = 5.0
	private static let trackHeight: CGFloat = 4.0

	/// The line's font: the size of the feed name, at regular weight.
	static func font(for appearance: TimelineCellAppearance) -> NSFont {
		NSFont.systemFont(ofSize: appearance.feedNameFont.pointSize)
	}

	/// The line's height: one line of text.
	static func height(font: NSFont) -> CGFloat {
		SingleLineTextFieldSizer.size(for: "Coverage", font: font).height
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	nonisolated override var isFlipped: Bool {
		return true
	}

	override func resizeSubviews(withOldSize oldSize: NSSize) {
		layoutContents()
	}
}

private extension TimelineCoverageLineView {

	static func label() -> NSTextField {
		let textField = NSTextField(labelWithString: "")
		textField.usesSingleLineMode = true
		textField.maximumNumberOfLines = 1
		textField.lineBreakMode = .byTruncatingTail
		textField.allowsDefaultTighteningForTruncation = false
		return textField
	}

	/// A Coverage Gaps row needs a gap; without one it shows the standard line.
	var isGapLine: Bool {
		style == .coverageGap && summary?.gap != nil
	}

	func commonInit() {
		// On a story row the line shares the date’s line and can be given no width at all. Nothing may draw outside it.
		clipsToBounds = true
		countLabel.textColor = NSColor.secondaryLabelColor
		flagLabel.textColor = NSColor.labelColor
		tailLabel.textColor = NSColor.secondaryLabelColor
		badgeSymbolView.contentTintColor = NSColor.secondaryLabelColor
		badgeSymbolView.imageScaling = .scaleNone
		let lineViews: [NSView] = [barView, stripView, badgeSymbolView, countLabel, flagLabel, tailLabel]
		for lineView in lineViews {
			addSubview(lineView)
		}
		barView.setAccessibilityElement(true)
		barView.setAccessibilityRole(.image)
		stripView.setAccessibilityElement(true)
		stripView.setAccessibilityRole(.image)
		badgeSymbolView.setAccessibilityElement(false)
		// The bar's or the strip's description already says the text, so VoiceOver skips the labels.
		for label in [countLabel, flagLabel, tailLabel] {
			label.setAccessibilityElement(false)
			label.cell?.setAccessibilityElement(false)
		}
		updateFonts()
	}

	func updateFonts() {
		countLabel.font = isGapLine ? NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular) : font
		flagLabel.font = NSFont.systemFont(ofSize: font.pointSize, weight: .semibold)
		tailLabel.font = font
		let configuration = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .regular)
		badgeSymbolView.image = NSImage(systemSymbolName: CoverageGapStrings.badgeSymbolName, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
		layoutContents()
	}

	func updateContents() {
		let gapLine = isGapLine
		barView.segments = summary?.segments ?? []
		barView.isHidden = gapLine
		stripView.marks = gapLine ? (summary?.gap?.stripMarks ?? []) : []
		stripView.isHidden = !gapLine

		let accessibilityText = lineAccessibilityText
		barView.setAccessibilityLabel(gapLine ? nil : accessibilityText)
		stripView.setAccessibilityLabel(gapLine ? accessibilityText : nil)
		// How the sources are spread is drawn with colour, so it is also there in words.
		toolTip = accessibilityText

		if gapLine, let gap = summary?.gap {
			flagLabel.stringValue = gap.rowSideText
			countLabel.stringValue = gap.rowCountText
			tailLabel.stringValue = gap.rowTailText ?? ""
		} else {
			countLabel.stringValue = summary?.sourceCountText ?? ""
			flagLabel.stringValue = badgeText ?? ""
			tailLabel.stringValue = ""
		}
		flagLabel.isHidden = flagLabel.stringValue.isEmpty
		updateFonts()
	}

	/// The badge's side, for an open gap in a list other than Coverage Gaps.
	var badgeText: String? {
		guard let summary, summary.gapSide != nil else {
			return nil
		}
		return summary.gap?.badgeText
	}

	var lineAccessibilityText: String? {
		guard let summary else {
			return nil
		}
		if isGapLine, let gap = summary.gap {
			return gap.rowAccessibilityLabel
		}
		return summary.rowAccessibilityDescription
	}

	func layoutContents() {
		let availableWidth = bounds.width
		guard availableWidth > 0.0, bounds.height > 0.0 else {
			return
		}
		if isGapLine {
			layoutGapLine(width: availableWidth)
		} else {
			layoutStandardLine(width: availableWidth)
		}
	}

	/// Bar, count and badge. The bar shrinks first; the badge drops before the count truncates.
	func layoutStandardLine(width: CGFloat) {
		let countWidth = SingleLineTextFieldSizer.size(for: countLabel.stringValue, font: countLabel.font ?? font).width
		let flagText = badgeText
		var flagWidth: CGFloat?
		if let flagText, let flagFont = flagLabel.font {
			flagWidth = SingleLineTextFieldSizer.size(for: flagText, font: flagFont).width
		}
		let symbolSize = badgeSymbolView.image?.size ?? NSSize.zero
		let fit = CoverageBadgeRowFit(width: width, countWidth: countWidth, badgeSymbolWidth: symbolSize.width, badgeTextWidth: flagWidth)

		let barOriginY = floor((bounds.height - Self.barHeight) / 2.0)
		barView.setFrameIfNotEqual(NSRect(x: 0.0, y: barOriginY, width: fit.barWidth, height: Self.barHeight))
		countLabel.setFrameIfNotEqual(NSRect(x: fit.countOriginX, y: 0.0, width: fit.countWidth, height: bounds.height))
		badgeSymbolView.isHidden = !fit.showsBadge
		flagLabel.isHidden = !fit.showsBadge
		tailLabel.isHidden = true
		stripView.setFrameIfNotEqual(NSRect.zero)
		if fit.showsBadge {
			let symbolOriginY = floor((bounds.height - symbolSize.height) / 2.0)
			badgeSymbolView.setFrameIfNotEqual(NSRect(x: fit.badgeSymbolOriginX, y: symbolOriginY, width: symbolSize.width, height: symbolSize.height))
			flagLabel.setFrameIfNotEqual(NSRect(x: fit.badgeTextOriginX, y: 0.0, width: flagWidth ?? 0.0, height: bounds.height))
		}
	}

	/// Strip, side name, count and, when it fits entirely, the tail.
	func layoutGapLine(width: CGFloat) {
		guard let gap = summary?.gap else {
			return
		}
		let sideWidth = SingleLineTextFieldSizer.size(for: flagLabel.stringValue, font: flagLabel.font ?? font).width
		let countWidth = SingleLineTextFieldSizer.size(for: countLabel.stringValue, font: countLabel.font ?? font).width
		var tailWidth: CGFloat?
		if !tailLabel.stringValue.isEmpty {
			tailWidth = SingleLineTextFieldSizer.size(for: tailLabel.stringValue, font: tailLabel.font ?? font).width
		}
		let fit = CoverageGapRowFit(width: width, markCount: gap.primary.active, dotSize: Self.dotSize, sideWidth: sideWidth, countWidth: countWidth, tailWidth: tailWidth)

		let stripHeight = fit.stripForm == .dots ? Self.dotSize : Self.trackHeight
		stripView.form = fit.stripForm
		stripView.setFrameIfNotEqual(NSRect(x: 0.0, y: floor((bounds.height - stripHeight) / 2.0), width: fit.stripWidth, height: stripHeight))
		flagLabel.isHidden = false
		flagLabel.setFrameIfNotEqual(NSRect(x: fit.sideOriginX, y: 0.0, width: sideWidth, height: bounds.height))
		countLabel.setFrameIfNotEqual(NSRect(x: fit.countOriginX, y: 0.0, width: countWidth, height: bounds.height))
		tailLabel.isHidden = !fit.showsTail
		if fit.showsTail, let tailWidth {
			tailLabel.setFrameIfNotEqual(NSRect(x: fit.tailOriginX, y: 0.0, width: tailWidth, height: bounds.height))
		}
		badgeSymbolView.isHidden = true
		barView.setFrameIfNotEqual(NSRect.zero)
	}
}

// MARK: - CoverageGapStripView

/// The dot strip of a Coverage Gaps row (design 5.4): one dot per source on
/// the gap side, filled in its position's colour if it covered the story
/// and a ring if not; or, with more sources than fit, a track filled to the
/// share that covered it.
final class CoverageGapStripView: NSView {

	var marks = [CoverageGapMark]() {
		didSet {
			if marks != oldValue {
				needsDisplay = true
			}
		}
	}

	var form = CoverageGapStripForm.none {
		didSet {
			if form != oldValue {
				needsDisplay = true
			}
		}
	}

	var isOnEmphasizedSelection = false {
		didSet {
			if isOnEmphasizedSelection != oldValue {
				needsDisplay = true
			}
		}
	}

	/// Rings are 1.25 points, Center's 2 points so its light grey stays visible, and 2 points with Increase Contrast (design 12).
	private static let ringWidth: CGFloat = 1.25
	private static let strongRingWidth: CGFloat = 2.0

	nonisolated override var isFlipped: Bool {
		return true
	}

	override func draw(_ dirtyRect: NSRect) {
		switch form {
		case .dots:
			drawDots()
		case .track:
			drawTrack()
		case .none:
			break
		}
	}
}

private extension CoverageGapStripView {

	func color(for mark: CoverageGapMark) -> NSColor {
		if isOnEmphasizedSelection {
			return NSColor.white
		}
		return (mark.position ?? fallbackPosition).color
	}

	/// The side's main position, for a mark whose position is not known.
	var fallbackPosition: LeanScalePosition {
		marks.first { $0.position != nil }?.position ?? .center
	}

	func drawDots() {
		let size = bounds.height
		guard size > 0.0 else {
			return
		}
		let isRightToLeft = userInterfaceLayoutDirection == .rightToLeft
		let increasesContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
		for (index, mark) in marks.enumerated() {
			let offset = CGFloat(index) * (size + CoverageGapRowFit.dotSpacing)
			let originX = isRightToLeft ? bounds.width - offset - size : offset
			let dotRect = NSRect(x: originX, y: 0.0, width: size, height: size)
			let markColor = color(for: mark)
			if mark.isCovering {
				markColor.setFill()
				NSBezierPath(ovalIn: dotRect).fill()
			} else {
				let lineWidth = increasesContrast || mark.position?.side == .center ? Self.strongRingWidth : Self.ringWidth
				markColor.setStroke()
				let path = NSBezierPath(ovalIn: dotRect.insetBy(dx: lineWidth / 2.0, dy: lineWidth / 2.0))
				path.lineWidth = lineWidth
				path.stroke()
			}
		}
	}

	func drawTrack() {
		let trackRect = bounds
		guard trackRect.width > 0.0, trackRect.height > 0.0 else {
			return
		}
		let radius = trackRect.height / 2.0
		let trackColor = isOnEmphasizedSelection ? NSColor.white.withAlphaComponent(0.35) : NSColor.tertiaryLabelColor.withAlphaComponent(0.35)
		trackColor.setFill()
		NSBezierPath(roundedRect: trackRect, xRadius: radius, yRadius: radius).fill()

		let coveringCount = marks.count(where: \.isCovering)
		guard !marks.isEmpty, coveringCount > 0 else {
			return
		}
		let fillWidth = max(trackRect.height, trackRect.width * CGFloat(coveringCount) / CGFloat(marks.count))
		let isRightToLeft = userInterfaceLayoutDirection == .rightToLeft
		let fillOriginX = isRightToLeft ? trackRect.maxX - fillWidth : trackRect.minX
		let fillRect = NSRect(x: fillOriginX, y: trackRect.minY, width: fillWidth, height: trackRect.height)
		let fillMark = marks.first { $0.isCovering } ?? CoverageGapMark(position: nil, isCovering: true)
		color(for: fillMark).setFill()
		NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius).fill()
	}
}
