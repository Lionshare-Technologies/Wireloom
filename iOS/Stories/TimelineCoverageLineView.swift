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
//  At accessibility text sizes each part gets its own line and the text wraps.
//

import UIKit
import RSCore

/// Where the parts of the coverage line go, and how tall the line is.
@MainActor struct TimelineCoverageLineLayout {

	static let barHeight: CGFloat = 6.0
	static let dotSize: CGFloat = 6.0
	static let accessibilityBarHeight: CGFloat = 10.0
	static let accessibilityBarWidth: CGFloat = 120.0
	static let accessibilityDotSize: CGFloat = 10.0
	static let accessibilityTrackWidth: CGFloat = 80.0
	static let accessibilityLineSpacing: CGFloat = 4.0
	static let trackHeight: CGFloat = 4.0

	static var countFont: UIFont {
		UIFont.preferredFont(forTextStyle: .footnote)
	}

	static var flagFont: UIFont {
		UIFont.systemFont(ofSize: countFont.pointSize, weight: .semibold)
	}

	/// The gap count: tabular digits, so rows line up.
	static var gapCountFont: UIFont {
		UIFont.monospacedDigitSystemFont(ofSize: countFont.pointSize, weight: .regular)
	}

	static var badgeSymbolImage: UIImage? {
		let configuration = UIImage.SymbolConfiguration(font: countFont)
		return UIImage(systemName: CoverageGapStrings.badgeSymbolName, withConfiguration: configuration)
	}

	let height: CGFloat
	let barRect: CGRect
	let countRect: CGRect
	let badgeSymbolRect: CGRect
	/// The badge's side name, or the gap row's side name (the first line at accessibility sizes).
	let flagRect: CGRect
	let stripRect: CGRect
	let stripForm: CoverageGapStripForm
	let tailRect: CGRect
	/// The second line of a gap row at accessibility sizes: "Left and Right: 9 of 11".
	let restRect: CGRect
	/// The count's text when the layout changes it: "6 sources…" when the badge has no room. Nil to keep the usual text.
	let countText: String?

	/// The text of the count label: the source count, or the gap side's count.
	static func countText(for summary: CoverageSummary, style: TimelineCoverageStyle) -> String {
		if style == .coverageGap, let gap = summary.gap {
			return gap.rowCountText
		}
		return summary.sourceCountText
	}

	/// The badge's or the gap row's side name. Nil when there is none.
	static func flagText(for summary: CoverageSummary, style: TimelineCoverageStyle) -> String? {
		switch style {
		case .standard:
			summary.gapSide == nil ? nil : summary.gap?.badgeText
		case .coverageGap:
			summary.gap?.rowSideText
		}
	}

	/// The line's style for a summary: a Coverage Gaps row needs a gap.
	static func effectiveStyle(_ style: TimelineCoverageStyle, summary: CoverageSummary) -> TimelineCoverageStyle {
		style == .coverageGap && summary.gap != nil ? .coverageGap : .standard
	}

	init(summary: CoverageSummary, style requestedStyle: TimelineCoverageStyle, width: CGFloat, isAccessibilityCategory: Bool) {
		let style = Self.effectiveStyle(requestedStyle, summary: summary)
		switch (style, isAccessibilityCategory) {
		case (.coverageGap, false):
			self.init(gapLineFor: summary, width: width)
		case (.coverageGap, true):
			self.init(stackedGapLineFor: summary, width: width)
		case (.standard, false):
			self.init(standardLineFor: summary, width: width)
		case (.standard, true):
			self.init(stackedStandardLineFor: summary, width: width)
		}
	}
}

private extension TimelineCoverageLineLayout {

	init(height: CGFloat, barRect: CGRect = .zero, countRect: CGRect = .zero, badgeSymbolRect: CGRect = .zero, flagRect: CGRect = .zero, stripRect: CGRect = .zero, stripForm: CoverageGapStripForm = .none, tailRect: CGRect = .zero, restRect: CGRect = .zero, countText: String? = nil) {
		self.height = height
		self.barRect = barRect
		self.countRect = countRect
		self.badgeSymbolRect = badgeSymbolRect
		self.flagRect = flagRect
		self.stripRect = stripRect
		self.stripForm = stripForm
		self.tailRect = tailRect
		self.restRect = restRect
		self.countText = countText
	}

	/// Bar, count and badge on one line. The bar shrinks first; the badge drops before the count truncates,
	/// and the count then ends in an ellipsis to show the row has more to say.
	init(standardLineFor summary: CoverageSummary, width: CGFloat) {
		var countSize = SingleLineUILabelSizer.size(for: summary.sourceCountText, font: Self.countFont)
		let flagText = Self.flagText(for: summary, style: .standard)
		let flagSize = flagText.map { SingleLineUILabelSizer.size(for: $0, font: Self.flagFont) } ?? CGSize.zero
		let symbolSize = Self.badgeSymbolImage?.size ?? CGSize.zero
		var fit = CoverageBadgeRowFit(width: width, countWidth: countSize.width, badgeSymbolWidth: symbolSize.width, badgeTextWidth: flagText == nil ? nil : flagSize.width)
		var countText: String?
		if flagText != nil && !fit.showsBadge {
			let markedCountText = CoverageGapStrings.countWithMoreMarker(summary.sourceCountText)
			countSize = SingleLineUILabelSizer.size(for: markedCountText, font: Self.countFont)
			fit = CoverageBadgeRowFit(width: width, countWidth: countSize.width, badgeSymbolWidth: 0.0, badgeTextWidth: nil)
			countText = markedCountText
		}
		let lineHeight = max(countSize.height, flagSize.height, Self.barHeight)

		let barRect = CGRect(x: 0.0, y: floor((lineHeight - Self.barHeight) / 2.0), width: fit.barWidth, height: Self.barHeight)
		let countRect = CGRect(x: fit.countOriginX, y: 0.0, width: fit.countWidth, height: lineHeight)
		var symbolRect = CGRect.zero
		var flagRect = CGRect.zero
		if fit.showsBadge {
			symbolRect = CGRect(x: fit.badgeSymbolOriginX, y: floor((lineHeight - symbolSize.height) / 2.0), width: symbolSize.width, height: symbolSize.height)
			flagRect = CGRect(x: fit.badgeTextOriginX, y: 0.0, width: flagSize.width, height: lineHeight)
		}
		self.init(height: lineHeight, barRect: barRect, countRect: countRect, badgeSymbolRect: symbolRect, flagRect: flagRect, countText: countText)
	}

	/// The bar, then the count, then the badge, each on its own line.
	init(stackedStandardLineFor summary: CoverageSummary, width: CGFloat) {
		let barRect = CGRect(x: 0.0, y: 0.0, width: min(width, Self.accessibilityBarWidth), height: Self.accessibilityBarHeight)
		let countHeight = summary.sourceCountText.height(withConstrainedWidth: width, font: Self.countFont)
		let countRect = CGRect(x: 0.0, y: barRect.maxY + Self.accessibilityLineSpacing, width: width, height: countHeight)
		var symbolRect = CGRect.zero
		var flagRect = CGRect.zero
		if let flagText = Self.flagText(for: summary, style: .standard) {
			let symbolSize = Self.badgeSymbolImage?.size ?? CGSize.zero
			let textOriginX = symbolSize.width + CoverageBadgeRowFit.badgeSymbolMarginTrailing
			let textWidth = max(0.0, width - textOriginX)
			let flagHeight = flagText.height(withConstrainedWidth: textWidth, font: Self.flagFont)
			symbolRect = CGRect(x: 0.0, y: countRect.maxY + floor(max(0.0, Self.countFont.lineHeight - symbolSize.height) / 2.0), width: symbolSize.width, height: symbolSize.height)
			flagRect = CGRect(x: textOriginX, y: countRect.maxY, width: textWidth, height: flagHeight)
		}
		self.init(height: max(countRect.maxY, flagRect.maxY), barRect: barRect, countRect: countRect, badgeSymbolRect: symbolRect, flagRect: flagRect)
	}

	/// Strip, side name, count and, when it fits entirely, the tail.
	init(gapLineFor summary: CoverageSummary, width: CGFloat) {
		guard let gap = summary.gap else {
			self.init(height: 0.0)
			return
		}
		let sideSize = SingleLineUILabelSizer.size(for: gap.rowSideText, font: Self.flagFont)
		let countSize = SingleLineUILabelSizer.size(for: gap.rowCountText, font: Self.gapCountFont)
		let tailSize = gap.rowTailText.map { SingleLineUILabelSizer.size(for: $0, font: Self.countFont) }
		let fit = CoverageGapRowFit(width: width, markCount: gap.primary.active, dotSize: Self.dotSize, sideWidth: sideSize.width, countWidth: countSize.width, tailWidth: tailSize?.width)
		let lineHeight = max(sideSize.height, countSize.height, Self.dotSize)

		let stripHeight = fit.stripForm == .dots ? Self.dotSize : Self.trackHeight
		let stripRect = CGRect(x: 0.0, y: floor((lineHeight - stripHeight) / 2.0), width: fit.stripWidth, height: stripHeight)
		let flagRect = CGRect(x: fit.sideOriginX, y: 0.0, width: sideSize.width, height: lineHeight)
		let countRect = CGRect(x: fit.countOriginX, y: 0.0, width: countSize.width, height: lineHeight)
		var tailRect = CGRect.zero
		if fit.showsTail, let tailSize {
			tailRect = CGRect(x: fit.tailOriginX, y: 0.0, width: tailSize.width, height: lineHeight)
		}
		self.init(height: lineHeight, countRect: countRect, flagRect: flagRect, stripRect: stripRect, stripForm: fit.stripForm, tailRect: tailRect)
	}

	/// The strip, then "Center: 0 of your 3 sources", then "Left and Right: 9 of 11", each on its own line.
	init(stackedGapLineFor summary: CoverageSummary, width: CGFloat) {
		guard let gap = summary.gap else {
			self.init(height: 0.0)
			return
		}
		let lines = gap.accessibilitySizeLines
		let isDots = gap.primary.active <= CoverageGapRowFit.maximumDots
		let stripForm: CoverageGapStripForm = isDots ? .dots : .track(width: Self.accessibilityTrackWidth)
		let stripWidth = min(width, CoverageGapRowFit.width(of: stripForm, markCount: gap.primary.active, dotSize: Self.accessibilityDotSize))
		let stripHeight = isDots ? Self.accessibilityDotSize : Self.trackHeight
		let stripRect = CGRect(x: 0.0, y: 0.0, width: stripWidth, height: stripHeight)

		let firstLine = lines.first ?? ""
		let firstHeight = firstLine.height(withConstrainedWidth: width, font: Self.flagFont)
		let flagRect = CGRect(x: 0.0, y: stripRect.maxY + Self.accessibilityLineSpacing, width: width, height: firstHeight)
		let secondLine = lines.count > 1 ? lines[1] : ""
		let secondHeight = secondLine.height(withConstrainedWidth: width, font: Self.countFont)
		let restRect = CGRect(x: 0.0, y: flagRect.maxY, width: width, height: secondHeight)
		self.init(height: restRect.maxY, flagRect: flagRect, stripRect: stripRect, stripForm: stripForm, restRect: restRect)
	}
}

final class TimelineCoverageLineView: UIView {

	/// Setting it always updates the fonts too, which follow the text size setting.
	var summary: CoverageSummary? {
		didSet {
			updateContents()
		}
	}

	var style = TimelineCoverageStyle.standard {
		didSet {
			if style != oldValue {
				updateContents()
			}
		}
	}

	/// True on a row selected with the accent colour, where the text and marks are white.
	var isOnAccentSelection = false {
		didSet {
			if isOnAccentSelection != oldValue {
				updateColors()
			}
		}
	}

	private let barView = CoverageBarView()
	private let stripView = CoverageGapStripView()
	private let badgeSymbolView = UIImageView()
	private let countLabel = NonIntrinsicLabel()
	private let flagLabel = NonIntrinsicLabel()
	private let tailLabel = NonIntrinsicLabel()
	private let restLabel = NonIntrinsicLabel()

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		guard let summary, bounds.width > 0.0 else {
			return
		}
		let isAccessibilityCategory = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		let layout = TimelineCoverageLineLayout(summary: summary, style: style, width: bounds.width, isAccessibilityCategory: isAccessibilityCategory)
		barView.setFrameIfNotEqual(layout.barRect)
		stripView.setFrameIfNotEqual(layout.stripRect)
		stripView.form = layout.stripForm
		badgeSymbolView.setFrameIfNotEqual(layout.badgeSymbolRect)
		countLabel.setFrameIfNotEqual(layout.countRect)
		flagLabel.setFrameIfNotEqual(layout.flagRect)
		tailLabel.setFrameIfNotEqual(layout.tailRect)
		restLabel.setFrameIfNotEqual(layout.restRect)
		if let countText = layout.countText, countLabel.text != countText {
			countLabel.text = countText
		}
		tailLabel.isHidden = layout.tailRect.width <= 0.0
		// When the badge is dropped for lack of room its rect is zero, but a centred image would still draw at the origin.
		badgeSymbolView.isHidden = badgeSymbolView.image == nil || layout.badgeSymbolRect.width <= 0.0
		flagLabel.isHidden = flagLabel.text == nil || layout.flagRect.width <= 0.0
	}
}

private extension TimelineCoverageLineView {

	var effectiveStyle: TimelineCoverageStyle {
		guard let summary else {
			return .standard
		}
		return TimelineCoverageLineLayout.effectiveStyle(style, summary: summary)
	}

	func commonInit() {
		isUserInteractionEnabled = false
		// On a story row the line shares the date’s line and can be given no width at all. Nothing may draw outside it.
		clipsToBounds = true
		for label in [countLabel, flagLabel, tailLabel, restLabel] {
			label.numberOfLines = 0
			label.lineBreakMode = .byTruncatingTail
			label.allowsDefaultTighteningForTruncation = false
			label.isAccessibilityElement = false
		}
		barView.isAccessibilityElement = false
		stripView.isAccessibilityElement = false
		badgeSymbolView.isAccessibilityElement = false
		badgeSymbolView.contentMode = .center
		let lineViews: [UIView] = [barView, stripView, badgeSymbolView, countLabel, flagLabel, tailLabel, restLabel]
		for lineView in lineViews {
			addSubview(lineView)
		}
		updateColors()
	}

	func updateContents() {
		let isAccessibilityCategory = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		let lineStyle = effectiveStyle
		let isGapLine = lineStyle == .coverageGap

		barView.segments = summary?.segments ?? []
		barView.isHidden = isGapLine
		stripView.marks = isGapLine ? (summary?.gap?.stripMarks ?? []) : []
		stripView.isHidden = !isGapLine

		countLabel.font = isGapLine ? TimelineCoverageLineLayout.gapCountFont : TimelineCoverageLineLayout.countFont
		flagLabel.font = TimelineCoverageLineLayout.flagFont
		tailLabel.font = TimelineCoverageLineLayout.countFont
		restLabel.font = TimelineCoverageLineLayout.countFont
		// One line, except at accessibility sizes, where the text wraps.
		for label in [countLabel, flagLabel, restLabel] {
			label.numberOfLines = isAccessibilityCategory ? 0 : 1
		}
		tailLabel.numberOfLines = 1

		updateTexts(isGapLine: isGapLine, isAccessibilityCategory: isAccessibilityCategory)
		updateColors()
		setNeedsLayout()
	}

	func updateTexts(isGapLine: Bool, isAccessibilityCategory: Bool) {
		guard let summary else {
			countLabel.text = nil
			flagLabel.text = nil
			tailLabel.text = nil
			restLabel.text = nil
			badgeSymbolView.image = nil
			return
		}
		let flagText = TimelineCoverageLineLayout.flagText(for: summary, style: effectiveStyle)
		badgeSymbolView.image = isGapLine ? nil : (flagText == nil ? nil : TimelineCoverageLineLayout.badgeSymbolImage)
		badgeSymbolView.isHidden = badgeSymbolView.image == nil
		tailLabel.text = isGapLine && !isAccessibilityCategory ? summary.gap?.rowTailText : nil
		if isGapLine && isAccessibilityCategory {
			let lines = summary.gap?.accessibilitySizeLines ?? []
			countLabel.text = nil
			flagLabel.text = lines.first
			restLabel.text = lines.count > 1 ? lines[1] : nil
		} else {
			countLabel.text = TimelineCoverageLineLayout.countText(for: summary, style: effectiveStyle)
			flagLabel.text = flagText
			restLabel.text = nil
		}
		flagLabel.isHidden = flagLabel.text == nil
		countLabel.isHidden = countLabel.text == nil
		restLabel.isHidden = restLabel.text == nil
	}

	func updateColors() {
		countLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		flagLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.label
		tailLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		restLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		badgeSymbolView.tintColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		barView.isOnAccentSelection = isOnAccentSelection
		stripView.isOnAccentSelection = isOnAccentSelection
		// After the label's colour, which would otherwise colour the whole line.
		updateStackedSideLine()
	}

	/// At accessibility text sizes, a Coverage Gaps row's first line has its side and colon
	/// semibold and the rest regular: "Center:" then "0 of your 3 sources" (as in the mockups).
	func updateStackedSideLine() {
		guard effectiveStyle == .coverageGap, traitCollection.preferredContentSizeCategory.isAccessibilityCategory, let gap = summary?.gap, let line = gap.accessibilitySizeLines.first else {
			return
		}
		flagLabel.attributedText = Self.stackedSideLine(line, sideName: gap.rowSideText, isOnAccentSelection: isOnAccentSelection)
	}

	static func stackedSideLine(_ line: String, sideName: String, isOnAccentSelection: Bool) -> NSAttributedString {
		let restColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		let sideColor = isOnAccentSelection ? UIColor.white : UIColor.label
		let attributedLine = NSMutableAttributedString(string: line, attributes: [.font: TimelineCoverageLineLayout.countFont, .foregroundColor: restColor])
		let prefix = sideName + ":"
		if line.hasPrefix(prefix) {
			let range = NSRange(location: 0, length: (prefix as NSString).length)
			attributedLine.addAttributes([.font: TimelineCoverageLineLayout.flagFont, .foregroundColor: sideColor], range: range)
		}
		return attributedLine
	}
}

// MARK: - CoverageGapStripView

/// The dot strip of a Coverage Gaps row (design 5.4): one dot per source on
/// the gap side, filled in its position's colour if it covered the story
/// and a ring if not; or, with more sources than fit, a track filled to the
/// share that covered it.
final class CoverageGapStripView: UIView {

	var marks = [CoverageGapMark]() {
		didSet {
			if marks != oldValue {
				setNeedsDisplay()
			}
		}
	}

	var form = CoverageGapStripForm.none {
		didSet {
			if form != oldValue {
				setNeedsDisplay()
			}
		}
	}

	var isOnAccentSelection = false {
		didSet {
			if isOnAccentSelection != oldValue {
				setNeedsDisplay()
			}
		}
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	@objc func contrastDidChange() {
		setNeedsDisplay()
	}

	override func draw(_ rect: CGRect) {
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

	/// Rings are 1.25 points, Center's 2 points so its light grey stays visible, and 2 points with Increase Contrast (design 12).
	static let ringWidth: CGFloat = 1.25
	static let strongRingWidth: CGFloat = 2.0

	func commonInit() {
		isOpaque = false
		backgroundColor = UIColor.clear
		contentMode = .redraw
		isUserInteractionEnabled = false
		registerForTraitChanges([UITraitAccessibilityContrast.self], target: self, action: #selector(contrastDidChange))
	}

	var isHighContrast: Bool {
		traitCollection.accessibilityContrast == .high
	}

	func color(for mark: CoverageGapMark) -> UIColor {
		if isOnAccentSelection {
			return UIColor.white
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
		let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
		for (index, mark) in marks.enumerated() {
			let offset = CGFloat(index) * (size + CoverageGapRowFit.dotSpacing)
			let originX = isRightToLeft ? bounds.width - offset - size : offset
			let dotRect = CGRect(x: originX, y: 0.0, width: size, height: size)
			let markColor = color(for: mark)
			if mark.isCovering {
				markColor.setFill()
				UIBezierPath(ovalIn: dotRect).fill()
			} else {
				let lineWidth = isHighContrast || mark.position?.side == .center ? Self.strongRingWidth : Self.ringWidth
				markColor.setStroke()
				let path = UIBezierPath(ovalIn: dotRect.insetBy(dx: lineWidth / 2.0, dy: lineWidth / 2.0))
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
		let trackColor = isOnAccentSelection ? UIColor.white.withAlphaComponent(0.35) : UIColor.tertiarySystemFill
		trackColor.setFill()
		UIBezierPath(roundedRect: trackRect, cornerRadius: radius).fill()

		let coveringCount = marks.count(where: \.isCovering)
		guard !marks.isEmpty, coveringCount > 0 else {
			return
		}
		let fillWidth = max(trackRect.height, trackRect.width * CGFloat(coveringCount) / CGFloat(marks.count))
		let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
		let fillOriginX = isRightToLeft ? trackRect.maxX - fillWidth : trackRect.minX
		let fillRect = CGRect(x: fillOriginX, y: trackRect.minY, width: fillWidth, height: trackRect.height)
		let fillMark = marks.first { $0.isCovering } ?? CoverageGapMark(position: nil, isCovering: true)
		color(for: fillMark).setFill()
		UIBezierPath(roundedRect: fillRect, cornerRadius: radius).fill()
	}
}
