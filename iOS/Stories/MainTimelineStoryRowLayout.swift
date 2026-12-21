//
//  MainTimelineStoryRowLayout.swift
//  Wireloom
//
//  What a row of the Stories and Coverage Gaps lists adds in 1.2
//  (Technotes/Wireloom12Design.md 1 and 3):
//
//  - the “New since your last visit” line, drawn inside the row of the
//    first story the reader had already seen, above its content, so the
//    data source still holds only articles;
//  - the Updated tag in the meta line, before the time, on a saved story
//    that gained a source;
//  - a small bookmark at the end of the last line of text of a saved story,
//    in room the text leaves clear.
//
//  The layout starts from the row's standard layout (with or without the
//  coverage line) and moves it down for the line.
//

import UIKit
import RSCore

/// What a story list's row shows about its story. Nil in every other list.
struct StoryRowState: Equatable {
	/// The story's lead article is read: the row is dimmed.
	var isOpened = false
	var isSaved = false
	/// Saved, and it gained a source since the reader last opened it.
	var hasUpdate = false
	/// New since the reader's last visit to the list. Said by VoiceOver.
	var isNew = false
	/// The “New since your last visit” line goes above this row.
	var showsNewSinceLine = false
}

@MainActor enum StoryRowMetrics {

	// The bookmark keeps its size at every text size.
	static let savedGlyphPointSize: CGFloat = 13.0
	static let savedGlyphSize = CGSize(width: 14.0, height: 16.0)
	/// The room the last text of a saved story's row leaves clear at its trailing end.
	static let savedGlyphReserve: CGFloat = 18.0

	static let updatedTagMinimumHeight: CGFloat = 18.0
	static let updatedTagHorizontalPadding: CGFloat = 7.0
	static let updatedTagSpacing: CGFloat = 8.0

	static let newSinceLineLeadingMargin: CGFloat = 22.0
	static let newSinceLineTrailingMargin: CGFloat = 16.0
	static let newSinceLineVerticalMargin: CGFloat = 4.0
	static let newSinceLineRuleSpacing: CGFloat = 10.0
	static let newSinceLineMinimumRuleWidth: CGFloat = 16.0
	static let newSinceLineKerning: CGFloat = 0.36

	static var savedGlyphImage: UIImage? {
		let configuration = UIImage.SymbolConfiguration(pointSize: savedGlyphPointSize, weight: .semibold)
		return UIImage(systemName: StoryReadingStrings.savedSymbolName, withConfiguration: configuration)
	}

	/// 11 pt bold at the default text size.
	static var updatedTagFont: UIFont {
		UIFontMetrics(forTextStyle: .caption2).scaledFont(for: UIFont.systemFont(ofSize: 11.0, weight: .bold), maximumPointSize: 22.0)
	}

	static var updatedTagText: String {
		StoryReadingStrings.updatedTag.uppercased(with: Locale.current)
	}

	static var updatedTagSize: CGSize {
		let font = updatedTagFont
		let textSize = SingleLineUILabelSizer.size(for: updatedTagText, font: font)
		let height = max(updatedTagMinimumHeight, ceil(font.lineHeight) + 4.0)
		return CGSize(width: ceil(textSize.width) + (updatedTagHorizontalPadding * 2.0), height: height)
	}

	/// 12 pt semibold at the default text size. One line, so it stops growing before it would not fit a narrow list.
	static var newSinceLineFont: UIFont {
		UIFontMetrics(forTextStyle: .caption1).scaledFont(for: UIFont.systemFont(ofSize: 12.0, weight: .semibold), maximumPointSize: 17.0)
	}

	/// The height the line adds above its row's content.
	static var newSinceLineHeight: CGFloat {
		ceil(newSinceLineFont.lineHeight) + (newSinceLineVerticalMargin * 2.0)
	}
}

struct MainTimelineStoryRowCellLayout: MainTimelineCellLayout {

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
	/// Zero when the row has no line above it.
	let newSinceLineRect: CGRect
	let updatedTagRect: CGRect
	let savedGlyphRect: CGRect

	/// - Parameters:
	///   - base: The row's layout without these additions. A saved story's text already leaves
	///     `StoryRowMetrics.savedGlyphReserve` clear (`MainTimelineCellData.trailingTextReserve`), and
	///     its coverage line the Updated tag's width (`updatedTagReserve`).
	///   - coverageRect: The coverage line's rect in `base`; zero when it has none.
	init(base: MainTimelineCellLayout, coverageRect: CGRect, width: CGFloat, state: StoryRowState, isAccessibilityCategory: Bool) {
		let topInset = state.showsNewSinceLine ? StoryRowMetrics.newSinceLineHeight : 0.0
		func movedDown(_ rect: CGRect) -> CGRect {
			guard topInset > 0.0, rect != CGRect.zero else {
				return rect
			}
			return rect.offsetBy(dx: 0.0, dy: topInset)
		}

		let titleRect = movedDown(base.titleRect)
		let summaryRect = movedDown(base.summaryRect)
		var dateRect = movedDown(base.dateRect)
		let textMinX = base.separatorRect.minX
		let textMaxX = base.separatorRect.maxX

		// The Updated tag: before the time. At accessibility sizes the time is at the leading edge and moves along.
		var updatedTagRect = CGRect.zero
		if state.hasUpdate && dateRect.height > 0.0 {
			let tagSize = StoryRowMetrics.updatedTagSize
			let tagOriginY = floor(dateRect.midY - (tagSize.height / 2.0))
			if isAccessibilityCategory {
				let tagWidth = min(tagSize.width, max(0.0, textMaxX - dateRect.minX))
				updatedTagRect = CGRect(x: dateRect.minX, y: tagOriginY, width: tagWidth, height: tagSize.height)
				dateRect.origin.x = updatedTagRect.maxX + StoryRowMetrics.updatedTagSpacing
				dateRect.size.width = max(0.0, min(dateRect.width, textMaxX - dateRect.minX))
			} else {
				let tagOriginX = dateRect.minX - StoryRowMetrics.updatedTagSpacing - tagSize.width
				if tagOriginX >= textMinX {
					updatedTagRect = CGRect(x: tagOriginX, y: tagOriginY, width: tagSize.width, height: tagSize.height)
				}
			}
		}

		// The bookmark: at the end of the last line of text, in the room that text left clear.
		var savedGlyphRect = CGRect.zero
		var height = base.height + topInset
		if state.isSaved {
			let glyphSize = StoryRowMetrics.savedGlyphSize
			let lastTextRect = summaryRect.height > 0.0 ? summaryRect : titleRect
			if lastTextRect.height > 0.0 {
				let originX = lastTextRect.maxX + StoryRowMetrics.savedGlyphReserve - glyphSize.width
				savedGlyphRect = CGRect(x: originX, y: lastTextRect.maxY - glyphSize.height - 1.0, width: glyphSize.width, height: glyphSize.height)
			} else {
				// No text at all: the row's trailing bottom corner.
				let originY = max(dateRect.maxY, height - MainTimelineDefaultCellLayout.cellPadding.bottom - glyphSize.height)
				savedGlyphRect = CGRect(x: textMaxX - glyphSize.width, y: originY, width: glyphSize.width, height: glyphSize.height)
				height = max(height, savedGlyphRect.maxY + MainTimelineDefaultCellLayout.cellPadding.bottom)
			}
		}

		self.height = max(height, updatedTagRect.maxY + MainTimelineDefaultCellLayout.cellPadding.bottom)
		self.unreadIndicatorRect = movedDown(base.unreadIndicatorRect)
		self.starRect = movedDown(base.starRect)
		self.iconImageRect = movedDown(base.iconImageRect)
		self.titleRect = titleRect
		self.summaryRect = summaryRect
		self.feedNameRect = movedDown(base.feedNameRect)
		self.dateRect = dateRect
		self.thumbnailRect = movedDown(base.thumbnailRect)
		self.separatorRect = base.separatorRect
		self.coverageRect = movedDown(coverageRect)
		self.newSinceLineRect = topInset > 0.0 ? CGRect(x: 0.0, y: 0.0, width: width, height: topInset) : CGRect.zero
		self.updatedTagRect = updatedTagRect
		self.savedGlyphRect = savedGlyphRect
	}
}

// MARK: - StoryNewSinceLineView

/// “NEW SINCE YOUR LAST VISIT” between two hairlines.
final class StoryNewSinceLineView: UIView {

	private let label = UILabel()
	private let leadingRule = UIView()
	private let trailingRule = UIView()

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	/// The text in the font for the current text size.
	func updateText() {
		let text = StoryReadingStrings.newSinceLastVisit
		let attributes: [NSAttributedString.Key: Any] = [
			.font: StoryRowMetrics.newSinceLineFont,
			.kern: StoryRowMetrics.newSinceLineKerning,
			.foregroundColor: UIColor.secondaryLabel
		]
		label.attributedText = NSAttributedString(string: text.uppercased(with: Locale.current), attributes: attributes)
		accessibilityLabel = text
		setNeedsLayout()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		let contentMinX = StoryRowMetrics.newSinceLineLeadingMargin
		let contentMaxX = bounds.width - StoryRowMetrics.newSinceLineTrailingMargin
		let contentWidth = max(0.0, contentMaxX - contentMinX)
		let sideRoom = StoryRowMetrics.newSinceLineRuleSpacing + StoryRowMetrics.newSinceLineMinimumRuleWidth
		let maximumLabelWidth = max(0.0, contentWidth - (sideRoom * 2.0))
		let fittingSize = label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: bounds.height))
		let labelWidth = min(ceil(fittingSize.width), maximumLabelWidth)
		let labelOriginX = contentMinX + floor((contentWidth - labelWidth) / 2.0)
		label.frame = CGRect(x: labelOriginX, y: 0.0, width: labelWidth, height: bounds.height)

		let ruleHeight = 1.0 / max(1.0, traitCollection.displayScale)
		let ruleOriginY = floor(bounds.midY)
		let leadingRuleWidth = max(0.0, label.frame.minX - StoryRowMetrics.newSinceLineRuleSpacing - contentMinX)
		leadingRule.frame = CGRect(x: contentMinX, y: ruleOriginY, width: leadingRuleWidth, height: ruleHeight)
		let trailingRuleOriginX = label.frame.maxX + StoryRowMetrics.newSinceLineRuleSpacing
		trailingRule.frame = CGRect(x: trailingRuleOriginX, y: ruleOriginY, width: max(0.0, contentMaxX - trailingRuleOriginX), height: ruleHeight)
	}

	private func commonInit() {
		isUserInteractionEnabled = false
		label.textAlignment = .center
		label.numberOfLines = 1
		label.adjustsFontSizeToFitWidth = true
		label.minimumScaleFactor = 0.7
		label.isAccessibilityElement = false
		for rule in [leadingRule, trailingRule] {
			rule.backgroundColor = UIColor.separator
			rule.isAccessibilityElement = false
			addSubview(rule)
		}
		addSubview(label)
		accessibilityTraits = .header
		updateText()
	}
}

// MARK: - StoryUpdatedTagView

/// “UPDATED” in the accent colour on a capsule of the accent colour at 14%.
final class StoryUpdatedTagView: UIView {

	private static let fillOpacity: CGFloat = 0.14

	private let label = UILabel()

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	/// The text in the font for the current text size.
	func updateText() {
		label.font = StoryRowMetrics.updatedTagFont
		label.text = StoryRowMetrics.updatedTagText
		setNeedsLayout()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		layer.cornerRadius = bounds.height / 2.0
		label.frame = bounds.insetBy(dx: min(StoryRowMetrics.updatedTagHorizontalPadding, bounds.width / 2.0), dy: 0.0)
	}

	private func commonInit() {
		isUserInteractionEnabled = false
		isAccessibilityElement = false
		clipsToBounds = true
		layer.cornerCurve = .continuous
		backgroundColor = Assets.Colors.primaryAccent.withAlphaComponent(Self.fillOpacity)
		label.textColor = Assets.Colors.primaryAccent
		label.textAlignment = .center
		label.numberOfLines = 1
		label.lineBreakMode = .byClipping
		label.isAccessibilityElement = false
		addSubview(label)
		updateText()
	}
}
