//
//  IconView.swift
//  NetNewsWire-iOS
//
//  Created by Maurice Parker on 9/17/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import UIKit
import RSCore
import Images

@IBDesignable
final class IconView: UIView {

	var iconImage: IconImage? {
		didSet {
			guard iconImage !== oldValue else {
				return
			}
			imageView.image = iconImage?.image
			if iconImage?.isBackgroundSuppressed ?? false {
				isDiscernable = true
			} else if traitCollection.userInterfaceStyle == .dark {
				let isDark = iconImage?.isDark ?? false
				isDiscernable = !isDark
			} else {
				let isBright = iconImage?.isBright ?? false
				isDiscernable = !isBright
			}
			setNeedsLayout()
		}
	}

	/// Wireloom: true when the view fills a timeline row’s thumbnail slot, standing in for a picture the article
	/// doesn’t have. The slot has the thumbnail placeholder’s faint fill, and the icon is drawn on it, centered,
	/// at `slotIconSize` at most and no larger than it can be drawn sharply. See TimelineRowLayout.swift.
	var isThumbnailSlot = false {
		didSet {
			if isThumbnailSlot != oldValue {
				setNeedsLayout()
			}
		}
	}

	/// Wireloom: the Feed Icon Size, which is the most an icon is drawn at in a thumbnail slot.
	var slotIconSize = CGSize.zero {
		didSet {
			if slotIconSize != oldValue {
				setNeedsLayout()
			}
		}
	}

	private var isDiscernable = true

	private let imageView: UIImageView = {
		let imageView = NonIntrinsicImageView(image: Assets.Images.faviconTemplate)
		imageView.contentMode = .scaleAspectFit
		imageView.clipsToBounds = true
		imageView.layer.cornerRadius = 2.0
		imageView.layer.cornerCurve = .continuous
		return imageView
	}()

	private var isVerticalBackgroundExposed: Bool {
		return imageView.frame.size.height < bounds.size.height
	}

	private var isSymbolImage: Bool {
		return iconImage?.isSymbol ?? false
	}

	private var isBackgroundSuppressed: Bool {
		return iconImage?.isBackgroundSuppressed ?? false
	}

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	convenience init() {
		self.init(frame: .zero)
	}

	override func didMoveToSuperview() {
		setNeedsLayout()
	}

	override func didMoveToWindow() {
		super.didMoveToWindow()
		if isThumbnailSlot {
			setNeedsLayout() // The size at which the icon is sharp depends on the screen.
		}
	}

	override func layoutSubviews() {
		imageView.setFrameIfNotEqual(rectForImageView())
		updateBackgroundColor()
	}
}

private extension IconView {

	func commonInit() {
		layer.cornerRadius = 4
		clipsToBounds = true
		addSubview(imageView)
	}

	func rectForImageView() -> CGRect {
		guard !(iconImage?.isSymbol ?? false) else {
			if isThumbnailSlot {
				// A symbol is sharp at any size, so it is drawn at the Feed Icon Size, centered.
				let symbolSize = maximumSizeInSlot()
				return CGRect(x: floor((bounds.size.width - symbolSize.width) / 2.0), y: floor((bounds.size.height - symbolSize.height) / 2.0), width: symbolSize.width, height: symbolSize.height)
			}
			return CGRect(x: 0.0, y: 0.0, width: bounds.size.width, height: bounds.size.height)
		}

		guard let image = iconImage?.image else {
			return CGRect.zero
		}

		var imageSize = image.size
		let viewSize = bounds.size
		guard imageSize.width > 0.0, imageSize.height > 0.0 else {
			return CGRect.zero
		}
		if isThumbnailSlot {
			// What matters in the slot is the icon’s pixels, not its size in points.
			let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
			// The trait is zero until the view is in a window.
			let screenScale = traitCollection.displayScale > 0.0 ? traitCollection.displayScale : (window?.screen.scale ?? 2.0)
			imageSize = TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: maximumSizeInSlot(), screenScale: screenScale)
			guard imageSize.width > 0.0, imageSize.height > 0.0 else {
				return CGRect.zero
			}
		}

		// Aspect-fit, but never scale up — small icons render at natural size, centered.
		let factor = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height, 1.0)
		let width = imageSize.width * factor
		let height = imageSize.height * factor
		let originX = floor((viewSize.width - width) / 2.0)
		let originY = floor((viewSize.height - height) / 2.0)
		return CGRect(x: originX, y: originY, width: width, height: height)
	}

	/// The Feed Icon Size, or the slot’s size where that is smaller.
	func maximumSizeInSlot() -> CGSize {
		guard slotIconSize.width > 0.0, slotIconSize.height > 0.0 else {
			return bounds.size
		}
		return CGSize(width: min(slotIconSize.width, bounds.size.width), height: min(slotIconSize.height, bounds.size.height))
	}

	private func updateBackgroundColor() {
		if isThumbnailSlot {
			backgroundColor = Assets.Colors.thumbnailPlaceholder
			return
		}
		if !isBackgroundSuppressed && ((iconImage != nil && isVerticalBackgroundExposed) || !isDiscernable) {
			backgroundColor = Assets.Colors.iconBackground
		} else {
			backgroundColor = nil
		}
	}
}
