//
//  TimelineTableCellView.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 8/31/15.
//  Copyright © 2015 Ranchero Software, LLC. All rights reserved.
//

import AppKit
import QuartzCore
import RSCore
import Articles

final class TimelineTableCellView: NSTableCellView {

	private let titleView = TimelineTableCellView.multiLineTextField()
	private let summaryView = TimelineTableCellView.multiLineTextField()
	private let textView = TimelineTableCellView.multiLineTextField()
	private let unreadIndicatorView = UnreadIndicatorView(frame: NSRect.zero)
	private let dateView = TimelineTableCellView.singleLineTextField()
	private let feedNameView = TimelineTableCellView.singleLineTextField()

	private lazy var iconView = IconView()
	private let thumbnailView = ThumbnailView()
	/// Wireloom: with large thumbnails, the faint fill behind the image, as wide as the widest images.
	/// A thumbnail view with no image is exactly that: the placeholder color, with the thumbnail’s corners.
	private let thumbnailBackingView = ThumbnailView()
	private let coverageLineView = TimelineCoverageLineView() // Wireloom
	private let updatedTagView = TimelineUpdatedTagView() // Wireloom: see TimelineStoryRow.swift
	private let savedMarkView = TimelineSavedMark.makeImageView() // Wireloom

	private var starView = TimelineTableCellView.imageView(with: Assets.Images.timelineStar, scaling: .scaleNone)

	/// Wireloom: the article the cell was last configured for, so a change to the same article’s status can be told from reuse.
	private var configuredArticleKey: ArticleIdentityKey?
	/// Wireloom: how long the unread dot takes to fade out when the row’s article becomes read while it is on screen.
	private static let unreadIndicatorFadeDuration: CFTimeInterval = 0.3
	private static let unreadIndicatorFadeKey = "unreadIndicatorFade"

	private lazy var textFields = {
		return [self.dateView, self.feedNameView, self.titleView, self.summaryView, self.textView]
	}()

	var cellAppearance: TimelineCellAppearance! {
		didSet {
			if cellAppearance != oldValue {
				updateTextFieldFonts()
				iconView.layer?.cornerRadius = cellAppearance.iconCornerRadius
				iconView.slotIconSize = cellAppearance.iconSize // Wireloom
				thumbnailView.cornerRadius = cellAppearance.thumbnailCornerRadius
				thumbnailBackingView.cornerRadius = cellAppearance.thumbnailCornerRadius
				needsLayout = true
			}
		}
	}

	var cellData: TimelineCellData! {
		didSet {
			// The timeline sets `objectValue` to the article before `cellData`.
			let articleKey = (objectValue as? Article).map { ArticleIdentityKey($0) }
			if articleKey != nil, articleKey == configuredArticleKey, shouldFadeUnreadIndicator(from: oldValue) {
				fadeOutUnreadIndicator()
			}
			configuredArticleKey = articleKey
			updateSubviews()
		}
	}

	/// The image shown now, which can be newer than `cellData.thumbnail`. Setting this leaves the rest of the cell as it is.
	var thumbnail: NSImage? {
		get {
			thumbnailView.image
		}
		set {
			setThumbnailImage(newValue)
		}
	}

	var isEmphasized: Bool = false {
		didSet {
			unreadIndicatorView.isEmphasized = isEmphasized
			updateStarView()
			updateCoverageLineBackgroundStyle()
			updateStoryMarksBackgroundStyle()
		}
	}

	var isSelected: Bool = false {
		didSet {
			unreadIndicatorView.isSelected = isSelected
			updateStarView()
			updateCoverageLineBackgroundStyle()
			updateStoryMarksBackgroundStyle()
		}
	}

	nonisolated override var isFlipped: Bool {
		return true
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	convenience init() {
		self.init(frame: NSRect.zero)
	}

	override func setFrameSize(_ newSize: NSSize) {

		if newSize == self.frame.size {
			return
		}

		super.setFrameSize(newSize)
		needsLayout = true
	}

	override func viewDidMoveToSuperview() {

		updateSubviews()
	}

	override func layout() {

		resizeSubviews(withOldSize: NSSize.zero)
	}

	override func resizeSubviews(withOldSize oldSize: NSSize) {

		let layoutRects = updatedLayoutRects()

		setFrame(for: titleView, rect: layoutRects.titleRect)
		setFrame(for: summaryView, rect: layoutRects.summaryRect)
		setFrame(for: textView, rect: layoutRects.textRect)

		dateView.setFrameIfNotEqual(layoutRects.dateRect)
		unreadIndicatorView.setFrameIfNotEqual(layoutRects.unreadIndicatorRect)
		feedNameView.setFrameIfNotEqual(layoutRects.feedNameRect)
		// Wireloom: a stand-in logo is in the thumbnail’s slot.
		iconView.setFrameIfNotEqual(showsStandInLogo ? layoutRects.thumbnailRect : layoutRects.iconImageRect)
		// Sized to the image, so the corner radius rounds the image itself. All of the rect until the image arrives.
		thumbnailView.setFrameIfNotEqual(layoutRects.thumbnailRect.aspectFitRect(for: thumbnailView.image?.size ?? .zero))
		thumbnailBackingView.setFrameIfNotEqual(layoutRects.thumbnailRect)
		starView.setFrameIfNotEqual(layoutRects.starRect)
		coverageLineView.setFrameIfNotEqual(layoutRects.coverageRect)
		updatedTagView.setFrameIfNotEqual(layoutRects.updatedTagRect)
		savedMarkView.setFrameIfNotEqual(layoutRects.savedMarkRect)
	}
}

// MARK: - Private

private extension TimelineTableCellView {

	static func singleLineTextField() -> NSTextField {

		let textField = NSTextField(labelWithString: "")
		textField.usesSingleLineMode = true
		textField.maximumNumberOfLines = 1
		textField.isEditable = false
		textField.lineBreakMode = .byTruncatingTail
		textField.allowsDefaultTighteningForTruncation = false
		return textField
	}

	static func multiLineTextField() -> NSTextField {

		let textField = NSTextField(wrappingLabelWithString: "")
		textField.usesSingleLineMode = false
		textField.maximumNumberOfLines = 0
		textField.isEditable = false
		textField.cell?.truncatesLastVisibleLine = true
		textField.allowsDefaultTighteningForTruncation = false
		return textField
	}

	static func imageView(with image: NSImage?, scaling: NSImageScaling) -> NSImageView {

		let imageView = image != nil ? NSImageView(image: image!) : NSImageView(frame: NSRect.zero)
		imageView.animates = false
		imageView.imageAlignment = .alignCenter
		imageView.imageScaling = scaling
		return imageView
	}

	func setFrame(for textField: NSTextField, rect: NSRect) {

		if Int(floor(rect.height)) == 0 || Int(floor(rect.width)) == 0 {
			hideView(textField)
		} else {
			showView(textField)
			textField.setFrameIfNotEqual(rect)
		}
	}

	func makeTextFieldColorsNormal() {
		titleView.textColor = NSColor.labelColor
		feedNameView.textColor = NSColor.secondaryLabelColor
		dateView.textColor = NSColor.secondaryLabelColor
		summaryView.textColor = NSColor.secondaryLabelColor
		textView.textColor = NSColor.labelColor
	}

	func updateTextFieldFonts() {

		feedNameView.font = cellAppearance.feedNameFont
		dateView.font = cellAppearance.dateFont
		titleView.font = cellAppearance.titleFont
		summaryView.font = cellAppearance.textFont
		textView.font = cellAppearance.textOnlyFont
		coverageLineView.font = TimelineCoverageLineView.font(for: cellAppearance)
		updatedTagView.font = TimelineUpdatedTagView.font(for: cellAppearance)
	}

	func addSubviewAtInit(_ view: NSView, hidden: Bool) {

		addSubview(view)
		view.translatesAutoresizingMaskIntoConstraints = false
		view.isHidden = hidden
	}

	func commonInit() {
		addSubviewAtInit(titleView, hidden: false)
		addSubviewAtInit(summaryView, hidden: true)
		addSubviewAtInit(textView, hidden: true)
		addSubviewAtInit(unreadIndicatorView, hidden: true)
		unreadIndicatorView.wantsLayer = true // Wireloom: its layer fades (see fadeOutUnreadIndicator)
		addSubviewAtInit(dateView, hidden: false)
		addSubviewAtInit(feedNameView, hidden: true)
		addSubviewAtInit(iconView, hidden: true)
		addSubviewAtInit(thumbnailBackingView, hidden: true)
		addSubviewAtInit(thumbnailView, hidden: true)
		addSubviewAtInit(starView, hidden: true)
		addSubviewAtInit(coverageLineView, hidden: true)
		addSubviewAtInit(updatedTagView, hidden: true)
		addSubviewAtInit(savedMarkView, hidden: true)

		makeTextFieldColorsNormal()
	}

	func updatedLayoutRects() -> TimelineCellLayout {

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: bounds.width, height: bounds.height, cellData: cellData, appearance: cellAppearance)
		return layout.addingStoryMarks(cellData: cellData, appearance: cellAppearance) // Wireloom
	}

	func updateTitleView() {

		updateTextFieldText(titleView, cellData?.title)
		updateTextFieldAttributedText(titleView, cellData?.attributedTitle)
	}

	func updateSummaryView() {

		updateTextFieldText(summaryView, cellData?.text)
	}

	func updateTextView() {

		updateTextFieldText(textView, cellData?.text)
	}

	func updateDateView() {

		updateTextFieldText(dateView, cellData.dateString)
	}

	func updateTextFieldText(_ textField: NSTextField, _ text: String?) {
		let s = text ?? ""
		if textField.stringValue != s {
			textField.stringValue = s
			needsLayout = true
		}
	}

	func updateTextFieldAttributedText(_ textField: NSTextField, _ text: NSAttributedString?) {
		var s = text ?? NSAttributedString(string: "")

		if let fieldFont = textField.font {
			s = s.applyingBaseFont(fieldFont)
		}

		if textField.attributedStringValue != s {
			textField.attributedStringValue = s
			needsLayout = true
		}
	}

	func updateFeedNameView() {
		switch cellData.showFeedName {
		case .byline:
			showView(feedNameView)
			updateTextFieldText(feedNameView, cellData.byline)
		case .feed:
			showView(feedNameView)
			updateTextFieldText(feedNameView, cellData.feedName)
		case .none:
			hideView(feedNameView)
		}
	}

	func updateUnreadIndicator() {
		// Wireloom: in Stories and Coverage Gaps the dot marks a story new since the last visit.
		let hidesIndicator = !cellData.showsLeadingIndicator
		let isNewStoryDot = cellData.storyRow != nil && !hidesIndicator
		unreadIndicatorView.setAccessibilityElement(isNewStoryDot)
		unreadIndicatorView.setAccessibilityLabel(isNewStoryDot ? MacStoryListStrings.newStoryAccessibilityLabel : nil)
		if !hidesIndicator {
			stopUnreadIndicatorFade()
		}
		// While the dot fades, it stays in place; it is hidden the next time the cell is configured.
		if hidesIndicator && isUnreadIndicatorFading {
			return
		}
		showOrHideView(unreadIndicatorView, hidesIndicator)
	}

	var isUnreadIndicatorFading: Bool {
		unreadIndicatorView.layer?.animation(forKey: Self.unreadIndicatorFadeKey) != nil
	}

	/// Wireloom: true when the same article, shown in this cell in a window with its unread dot, has just become read.
	/// A cell configured for another article, or for the first time, changes at once.
	func shouldFadeUnreadIndicator(from oldCellData: TimelineCellData?) -> Bool {
		guard let oldCellData, let cellData, window != nil, !unreadIndicatorView.isHidden, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
			return false
		}
		return oldCellData.showsLeadingIndicator && !cellData.showsLeadingIndicator && !cellData.showsStar
	}

	/// An explicit animation of the dot’s layer, so nothing else in the cell moves or animates.
	func fadeOutUnreadIndicator() {
		guard let layer = unreadIndicatorView.layer else {
			return
		}
		let fade = CABasicAnimation(keyPath: "opacity")
		fade.fromValue = Float(1)
		fade.toValue = Float(0)
		fade.duration = Self.unreadIndicatorFadeDuration
		unreadIndicatorView.alphaValue = 0
		layer.add(fade, forKey: Self.unreadIndicatorFadeKey)
	}

	/// The dot shows again: the article is unread again.
	func stopUnreadIndicatorFade() {
		unreadIndicatorView.layer?.removeAnimation(forKey: Self.unreadIndicatorFadeKey)
		if unreadIndicatorView.alphaValue != 1 {
			unreadIndicatorView.alphaValue = 1
		}
	}

	func updateStarView() {
		starView.contentTintColor = (isSelected && isEmphasized) ? .white : Assets.Colors.star
		showOrHideView(starView, !cellData.showsStar) // Wireloom: story rows show the saved bookmark instead
	}

	/// Wireloom: true when the article has no picture and the feed’s icon is drawn in the thumbnail’s slot instead.
	var showsStandInLogo: Bool {
		guard let cellData else {
			return false
		}
		return cellData.showThumbnail && cellData.thumbnailSlotShowsIcon
	}

	func updateIcon() {
		// Wireloom: a stand-in logo’s slot shows, with its fill, even while there is no icon for it.
		if iconView.isThumbnailSlot != showsStandInLogo {
			iconView.isThumbnailSlot = showsStandInLogo
			needsLayout = true
		}
		guard showsStandInLogo || (cellData.showIcon && cellData.iconImage != nil) else {
			makeIconEmpty()
			return
		}

		showView(iconView)
		if iconView.iconImage !== cellData.iconImage {
			iconView.iconImage = cellData.iconImage
			needsLayout = true
		}
	}

	func makeIconEmpty() {
		if iconView.iconImage != nil {
			iconView.iconImage = nil
			needsLayout = true
		}
		hideView(iconView)
	}

	func updateThumbnail() {
		guard cellData.showThumbnail, !cellData.thumbnailSlotShowsIcon else {
			makeThumbnailEmpty()
			return
		}

		if thumbnailView.isHidden {
			showView(thumbnailView)
			needsLayout = true
		}
		setThumbnailImage(cellData.thumbnail)
	}

	func makeThumbnailEmpty() {
		if !thumbnailView.isHidden {
			hideView(thumbnailView)
			needsLayout = true
		}
		setThumbnailImage(nil)
	}

	/// Lays out again, since the thumbnail view is sized to the image.
	func setThumbnailImage(_ image: NSImage?) {
		if thumbnailView.image !== image {
			thumbnailView.image = image
			needsLayout = true
		}
		updateThumbnailBacking()
	}

	/// Wireloom: large thumbnails have a faint fill behind them, across the whole thumbnail area, so a
	/// narrow image doesn’t leave the row looking different from its neighbors. Until the image arrives
	/// the fill alone shows, in place of the thumbnail view’s own placeholder, so nothing changes shade when it does.
	func updateThumbnailBacking() {
		let showsThumbnail = (cellData?.showThumbnail ?? false) && !showsStandInLogo
		let showsBacking = showsThumbnail && (cellAppearance?.showsLargeThumbnails ?? false)
		showOrHideView(thumbnailBackingView, !showsBacking)
		if showsBacking {
			showOrHideView(thumbnailView, thumbnailView.image == nil)
		}
	}

	/// Wireloom: the coverage bar and source count, for an article whose story has two or more sources.
	func updateCoverageLine() {
		let coverage = cellData?.coverage
		let coverageStyle = cellData?.coverageStyle ?? .standard
		if coverageLineView.style != coverageStyle {
			coverageLineView.style = coverageStyle
			needsLayout = true
		}
		if coverageLineView.summary != coverage {
			coverageLineView.summary = coverage
			needsLayout = true
		}
		showOrHideView(coverageLineView, coverage == nil)
	}

	/// Wireloom: the Updated tag and the saved bookmark of a story row.
	func updateStoryMarks() {
		let storyRow = cellData?.storyRow
		let hidesTag = !(storyRow?.hasUpdate ?? false)
		let hidesSavedMark = !(storyRow?.isSaved ?? false)
		if updatedTagView.isHidden != hidesTag || savedMarkView.isHidden != hidesSavedMark {
			// The coverage line ends before the tag.
			needsLayout = true
		}
		showOrHideView(updatedTagView, hidesTag)
		showOrHideView(savedMarkView, hidesSavedMark)
	}

	func updateStoryMarksBackgroundStyle() {
		let isOnEmphasizedSelection = isSelected && isEmphasized
		updatedTagView.isOnEmphasizedSelection = isOnEmphasizedSelection
		savedMarkView.contentTintColor = isOnEmphasizedSelection ? NSColor.white : NSColor.controlAccentColor
	}

	/// Wireloom: the coverage line’s text and bar follow the row’s selection.
	func updateCoverageLineBackgroundStyle() {
		coverageLineView.backgroundStyle = (isSelected && isEmphasized) ? .emphasized : .normal
	}

	func hideView(_ view: NSView) {
		if !view.isHidden {
			view.isHidden = true
		}
	}

	func showView(_ view: NSView) {
		if view.isHidden {
			view.isHidden = false
		}
	}

	func showOrHideView(_ view: NSView, _ shouldHide: Bool) {
		if shouldHide {
			hideView(view)
		} else {
			showView(view)
		}
	}

	func updateSubviews() {
		updateTitleView()
		updateSummaryView()
		updateTextView()
		updateDateView()
		updateFeedNameView()
		updateUnreadIndicator()
		updateStarView()
		updateIcon()
		updateThumbnail()
		updateCoverageLine()
		updateStoryMarks()
	}
}
