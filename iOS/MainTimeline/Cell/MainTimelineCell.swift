//
//  MainTimelineCell.swift
//  NetNewsWire-iOS
//
//  Created by Brent Simmons on 6/22/26.
//

import UIKit
import RSCore
import Images

///  Manual-layout timeline cell modeled on the Mac timeline
///  and the pre-7.0 iOS table view cell.
final class MainTimelineCell: UICollectionViewListCell {

	static let reuseIdentifier = "MainTimelineCell"
	private static let readArticleAlpha: CGFloat = 0.6
	/// Wireloom: how long the unread dot takes to fade out when the row’s article becomes read while it is on screen.
	private static let unreadIndicatorFadeDuration: CFTimeInterval = 0.3
	private static let unreadIndicatorFadeKey = "unreadIndicatorFade"

	var isPreview = false

	private let titleView = MainTimelineCell.multiLineLabel()
	private let summaryView = MainTimelineCell.multiLineLabel()
	private let dateView = MainTimelineCell.singleLineLabel()
	private let feedNameView = MainTimelineCell.singleLineLabel()
	private lazy var iconView = IconView()
	private lazy var indicatorView = IconView()
	private let thumbnailView = UIImageView()
	/// Wireloom: with large thumbnails, the faint fill behind the image, as wide as the widest images.
	private let thumbnailBackingView = UIView()
	private let coverageLineView = TimelineCoverageLineView() // Wireloom
	/// Lines up the system separator with the text.
	private lazy var separatorLeadingConstraint = separatorLayoutGuide.leadingAnchor.constraint(equalTo: contentView.leadingAnchor)

	var cellData: MainTimelineCellData! {
		didSet {
			if let oldValue, shouldFadeUnreadIndicator(from: oldValue) {
				fadeOutUnreadIndicator()
			}
			updateSubviews()
		}
	}

	/// The image shown now, which can be newer than `cellData.thumbnail`. Setting this leaves the rest of the cell as it is.
	var thumbnail: UIImage? {
		get {
			thumbnailView.image
		}
		set {
			setThumbnailImage(newValue)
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

	override func prepareForReuse() {
		super.prepareForReuse()
		stopUnreadIndicatorFade()
		indicatorView.isHidden = true
		setThumbnailImage(nil)
	}

	override func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
		guard layoutAttributes.frame.width > 0 else {
			return layoutAttributes
		}
		let layout = updatedLayout(width: layoutAttributes.frame.width)
		layoutAttributes.frame.size.height = layout.height
		return layoutAttributes
	}

	override func layoutSubviews() {
		super.layoutSubviews()

		let layout = updatedLayout(width: contentView.bounds.width)

		setFrame(for: titleView, rect: layout.titleRect)
		setFrame(for: summaryView, rect: layout.summaryRect)
		feedNameView.setFrameIfNotEqual(layout.feedNameRect)
		dateView.setFrameIfNotEqual(layout.dateRect)
		// Wireloom: a stand-in logo is in the thumbnail’s slot.
		iconView.setFrameIfNotEqual(showsStandInLogo ? layout.thumbnailRect : layout.iconImageRect)
		// Sized to the image, so the corner radius rounds the image itself. All of the rect until the image arrives.
		thumbnailView.setFrameIfNotEqual(layout.thumbnailRect.aspectFitRect(for: thumbnailView.image?.size ?? .zero))
		thumbnailBackingView.setFrameIfNotEqual(layout.thumbnailRect)
		indicatorView.setFrameIfNotEqual(cellData.starred ? layout.starRect : layout.unreadIndicatorRect)
		if let coverageLayout = layout as? MainTimelineCoverageCellLayout {
			coverageLineView.setFrameIfNotEqual(coverageLayout.coverageRect)
		}
		if separatorLeadingConstraint.constant != layout.separatorRect.minX {
			separatorLeadingConstraint.constant = layout.separatorRect.minX
		}
	}

	override func updateConfiguration(using state: UICellConfigurationState) {
		super.updateConfiguration(using: state)

		var backgroundConfig = UIBackgroundConfiguration.listCell().updated(for: state)
		// A rectangle the full width of the row, on iPhone and iPad (the row is as wide as the list’s column).
		// The Settings timeline preview fills its card, like the other Settings rows.
		backgroundConfig.cornerRadius = 0
		backgroundConfig.backgroundInsets = .zero
		backgroundConfig.edgesAddingLayoutMarginsToBackgroundInsets = []

		if state.isSwiped {
			backgroundConfig.backgroundColor = .secondarySystemFill
		} else if !state.isSelected {
			// A selected row keeps the standard system selection color from updated(for: state).
			backgroundConfig.backgroundColor = .clear
		}

		if isPreview {
			backgroundConfig.backgroundColor = traitCollection.userInterfaceStyle == .dark ? .secondarySystemBackground : .white
		}
		backgroundConfiguration = backgroundConfig

		updateColors()
		updateIndicatorView()
		updateFading(isSelected: state.isSelected)
	}
}

// MARK: - Private

private extension MainTimelineCell {

	static func singleLineLabel() -> UILabel {
		let label = NonIntrinsicLabel()
		label.lineBreakMode = .byTruncatingTail
		label.allowsDefaultTighteningForTruncation = false
		label.adjustsFontForContentSizeCategory = true
		return label
	}

	static func multiLineLabel() -> UILabel {
		let label = NonIntrinsicLabel()
		label.numberOfLines = 0
		label.lineBreakMode = .byTruncatingTail
		label.allowsDefaultTighteningForTruncation = false
		label.adjustsFontForContentSizeCategory = true
		return label
	}

	func commonInit() {
		isAccessibilityElement = true
		separatorLeadingConstraint.isActive = true
		thumbnailView.contentMode = .scaleAspectFit
		thumbnailView.clipsToBounds = true
		thumbnailView.layer.cornerRadius = MainTimelineDefaultCellLayout.thumbnailCornerRadius
		thumbnailView.backgroundColor = Assets.Colors.thumbnailPlaceholder
		thumbnailBackingView.clipsToBounds = true
		thumbnailBackingView.layer.cornerRadius = MainTimelineDefaultCellLayout.thumbnailCornerRadius
		thumbnailBackingView.backgroundColor = Assets.Colors.thumbnailPlaceholder
		thumbnailBackingView.isUserInteractionEnabled = false
		thumbnailBackingView.isHidden = true
		for view in [titleView, summaryView, dateView, feedNameView, iconView, indicatorView, thumbnailBackingView, thumbnailView] {
			contentView.addSubview(view)
			view.isAccessibilityElement = false
		}
		indicatorView.isHidden = true
		thumbnailView.isHidden = true
		contentView.addSubview(coverageLineView)
		coverageLineView.isAccessibilityElement = false
		coverageLineView.isHidden = true
	}

	func updatedLayout(width: CGFloat) -> MainTimelineCellLayout {
		guard cellData != nil else {
			return MainTimelineDefaultCellLayout(width: width, insets: .zero, cellData: MainTimelineCellData())
		}
		let isAccessibilityCategory = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		let standardLayout: MainTimelineCellLayout
		if isAccessibilityCategory {
			standardLayout = MainTimelineAccessibilityCellLayout(width: width, insets: .zero, cellData: cellData)
		} else {
			standardLayout = MainTimelineDefaultCellLayout(width: width, insets: .zero, cellData: cellData)
		}
		// Wireloom: room for the coverage line when the article’s story has two or more sources.
		guard let coverage = cellData.coverage else {
			return standardLayout
		}
		return MainTimelineCoverageCellLayout(standard: standardLayout, summary: coverage, style: cellData.coverageStyle, isAccessibilityCategory: isAccessibilityCategory, takesPlaceOfFeedName: cellData.showFeedName == .none, hasSmallThumbnail: cellData.showThumbnail && cellData.thumbnailsDisplay == .small)
	}

	/// Lays out again, since the thumbnail view is sized to the image. The placeholder color shows until there’s an image.
	func setThumbnailImage(_ image: UIImage?) {
		if thumbnailView.image !== image {
			thumbnailView.image = image
			thumbnailView.backgroundColor = image == nil ? Assets.Colors.thumbnailPlaceholder : nil
			setNeedsLayout()
		}
		updateThumbnailBacking()
	}

	/// Wireloom: true when the article has no picture and the feed’s icon is drawn in the thumbnail’s slot instead.
	var showsStandInLogo: Bool {
		guard let cellData else {
			return false
		}
		return cellData.showThumbnail && cellData.thumbnailSlotShowsIcon
	}

	/// Wireloom: large thumbnails have a faint fill behind them, across the whole thumbnail area, so a
	/// narrow image doesn’t leave the row looking different from its neighbors. Until the image arrives
	/// the fill alone shows, in place of the image view’s own placeholder, so nothing changes shade when it does.
	func updateThumbnailBacking() {
		var showsBacking = false
		if let cellData {
			showsBacking = cellData.showThumbnail && cellData.thumbnailsDisplay == .large
		}
		thumbnailBackingView.isHidden = !showsBacking
		if showsBacking {
			thumbnailView.backgroundColor = nil
		} else if thumbnailView.image == nil {
			thumbnailView.backgroundColor = Assets.Colors.thumbnailPlaceholder
		}
	}

	/// Wireloom: a Coverage Gaps row says its gap (design 6); any other row its bar and badge (design 7.1).
	static func coverageAccessibilityDescription(_ summary: CoverageSummary, style: TimelineCoverageStyle) -> String {
		if style == .coverageGap, let gap = summary.gap {
			return gap.rowAccessibilityLabel
		}
		return summary.rowAccessibilityDescription
	}

	func setFrame(for label: UILabel, rect: CGRect) {
		if Int(floor(rect.height)) == 0 || Int(floor(rect.width)) == 0 {
			label.isHidden = true
		} else {
			label.isHidden = false
			label.setFrameIfNotEqual(rect)
		}
	}

	func updateSubviews() {
		titleView.font = MainTimelineDefaultCellLayout.titleFont
		titleView.attributedText = cellData.attributedTitle.applyingBaseFont(MainTimelineDefaultCellLayout.titleFont)

		summaryView.font = MainTimelineDefaultCellLayout.summaryFont
		summaryView.text = cellData.summary

		dateView.font = MainTimelineDefaultCellLayout.dateFont
		dateView.text = cellData.dateString

		switch cellData.showFeedName {
		case .feed:
			feedNameView.font = MainTimelineDefaultCellLayout.feedNameFont
			feedNameView.text = cellData.feedName
			feedNameView.isHidden = false
		case .byline:
			feedNameView.font = MainTimelineDefaultCellLayout.feedNameFont
			feedNameView.text = cellData.byline
			feedNameView.isHidden = false
		case .none:
			feedNameView.isHidden = true
		}

		// Wireloom: a stand-in logo’s slot shows, with its fill, even while there is no icon for it.
		iconView.isThumbnailSlot = showsStandInLogo
		iconView.slotIconSize = cellData.iconSize.size
		if showsStandInLogo {
			iconView.iconImage = cellData.iconImage
			iconView.isHidden = false
		} else if cellData.showIcon, let iconImage = cellData.iconImage {
			iconView.iconImage = iconImage
			iconView.isHidden = false
		} else {
			iconView.iconImage = nil
			iconView.isHidden = true
		}

		if cellData.showThumbnail && !showsStandInLogo {
			setThumbnailImage(cellData.thumbnail)
			thumbnailView.isHidden = false
		} else {
			setThumbnailImage(nil)
			thumbnailView.isHidden = true
		}

		coverageLineView.style = cellData.coverageStyle
		coverageLineView.summary = cellData.coverage
		coverageLineView.isHidden = cellData.coverage == nil

		updateColors()
		updateIndicatorView()
		updateFading(isSelected: configurationState.isSelected)
		updateAccessibilityLabel()
		setNeedsLayout()
	}

	func updateColors() {
		titleView.textColor = .label
		summaryView.textColor = cellData.title.isEmpty ? .label : .secondaryLabel
		dateView.textColor = .secondaryLabel
		feedNameView.textColor = .secondaryLabel
	}

	func updateIndicatorView() {
		guard cellData != nil else {
			indicatorView.isHidden = true
			return
		}
		if cellData.starred {
			stopUnreadIndicatorFade()
			indicatorView.iconImage = Assets.Images.starredFeed
			indicatorView.tintColor = Assets.Colors.star
			indicatorView.isHidden = false
		} else if !cellData.read {
			stopUnreadIndicatorFade()
			indicatorView.iconImage = Assets.Images.unreadCellIndicator
			indicatorView.tintColor = Assets.Colors.secondaryAccent
			indicatorView.isHidden = false
		} else if !isUnreadIndicatorFading {
			indicatorView.isHidden = true
		}
	}

	var isUnreadIndicatorFading: Bool {
		indicatorView.layer.animation(forKey: Self.unreadIndicatorFadeKey) != nil
	}

	/// Wireloom: true when the same article, shown in this cell on screen with its unread dot, has just become read.
	/// A cell reused for another article, or configured for the first time, changes at once.
	func shouldFadeUnreadIndicator(from oldCellData: MainTimelineCellData) -> Bool {
		guard let cellData, window != nil, !isPreview, !indicatorView.isHidden, !UIAccessibility.isReduceMotionEnabled else {
			return false
		}
		guard oldCellData.articleID == cellData.articleID, oldCellData.accountID == cellData.accountID else {
			return false
		}
		return !oldCellData.read && !oldCellData.starred && cellData.read && !cellData.starred
	}

	/// The dot stays in place, transparent, until the cell is next configured, so nothing moves.
	/// An explicit animation, since the cell is reconfigured where UIKit animations are turned off.
	func fadeOutUnreadIndicator() {
		let fade = CABasicAnimation(keyPath: "opacity")
		fade.fromValue = indicatorView.layer.presentation()?.opacity ?? Float(indicatorView.alpha)
		fade.toValue = Float(0)
		fade.duration = Self.unreadIndicatorFadeDuration
		indicatorView.alpha = 0
		indicatorView.layer.add(fade, forKey: Self.unreadIndicatorFadeKey)
	}

	/// The indicator shows again: a star, or the article is unread again.
	func stopUnreadIndicatorFade() {
		indicatorView.layer.removeAnimation(forKey: Self.unreadIndicatorFadeKey)
		if indicatorView.alpha != 1 {
			indicatorView.alpha = 1
		}
	}

	/// Fades the content view, not the background, so the selection highlight stays full strength.
	/// The selected row never fades, since selecting an article marks it read.
	func updateFading(isSelected: Bool) {
		var alpha: CGFloat = 1.0
		if let cellData, cellData.fadesReadArticles, cellData.read, !isSelected {
			alpha = Self.readArticleAlpha
		}
		if contentView.alpha != alpha {
			contentView.alpha = alpha
		}
	}

	func updateAccessibilityLabel() {
		let starredStatus = cellData.starred ? "\(NSLocalizedString("Starred", comment: "Starred")), " : ""
		let unreadStatus = cellData.read ? "" : "\(NSLocalizedString("Unread", comment: "Unread")), "
		let coverageDescription = cellData.coverage.map { ", " + Self.coverageAccessibilityDescription($0, style: cellData.coverageStyle) } ?? ""
		let feedNameDescription = cellData.feedName.isEmpty ? "" : "\(cellData.feedName), " // Wireloom: a story row has no feed name
		accessibilityLabel = starredStatus + unreadStatus + feedNameDescription + "\(cellData.title), \(cellData.summary), \(cellData.dateString)" + coverageDescription
	}
}
