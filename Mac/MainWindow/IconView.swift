//
//  TimelineIconView.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 9/15/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import AppKit
import Images

final class IconView: NSView {

	var iconImage: IconImage? {
		didSet {
			if iconImage !== oldValue {
				imageView.image = iconImage?.image
				if let tintColor = iconImage?.preferredColor {
					imageView.contentTintColor = tintColor
				}

				if iconImage?.isBackgroundSuppressed ?? false {
					isDiscernable = true
				} else if NSApplication.shared.effectiveAppearance.isDarkMode {
					if iconImage?.isDark ?? false {
						isDiscernable = false
					} else {
						isDiscernable = true
					}
				} else {
					if iconImage?.isBright ?? false {
						isDiscernable = false
					} else {
						isDiscernable = true
					}
				}

				needsDisplay = true
				needsLayout = true
			}
		}
	}

	/// Wireloom: true when the view fills a timeline row’s thumbnail slot, standing in for a picture the article
	/// doesn’t have. The slot has the thumbnail placeholder’s faint fill, and the icon is drawn on it, centered,
	/// at `slotIconSize` at most and no larger than it can be drawn sharply. See TimelineRowLayout.swift.
	var isThumbnailSlot = false {
		didSet {
			if isThumbnailSlot != oldValue {
				layer?.masksToBounds = isThumbnailSlot
				needsDisplay = true
				needsLayout = true
			}
		}
	}

	/// Wireloom: the Feed Icon Size, which is the most an icon is drawn at in a thumbnail slot.
	var slotIconSize = NSSize.zero {
		didSet {
			if slotIconSize != oldValue {
				needsLayout = true
			}
		}
	}

	private var isDiscernable = true

	nonisolated override var isFlipped: Bool {
		return true
	}

	private let imageView: NSImageView = {
		let imageView = NSImageView(frame: NSRect.zero)
		imageView.animates = false
		imageView.imageAlignment = .alignCenter
		imageView.imageScaling = .scaleProportionallyUpOrDown
		return imageView
	}()

	private var hasExposedVerticalBackground: Bool {
		return imageView.frame.size.height < bounds.size.height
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

	override func viewDidMoveToSuperview() {
		needsLayout = true
		needsDisplay = true
	}

	override func layout() {
		resizeSubviews(withOldSize: NSSize.zero)
	}

	override func resizeSubviews(withOldSize oldSize: NSSize) {
		imageView.setFrameIfNotEqual(rectForImageView())
	}

	override func viewDidChangeBackingProperties() {
		super.viewDidChangeBackingProperties()
		if isThumbnailSlot {
			needsLayout = true // The size at which the icon is sharp depends on the screen.
		}
	}

	override func draw(_ dirtyRect: NSRect) {
		if isThumbnailSlot {
			Assets.Colors.thumbnailPlaceholder.set()
			dirtyRect.fill(using: .sourceOver)
			return
		}
		guard !(iconImage?.isBackgroundSuppressed ?? false) else { return }
		guard hasExposedVerticalBackground || !isDiscernable else { return }

		// The fill is translucent, so it’s blended, not copied.
		Assets.Colors.iconBackground.set()
		dirtyRect.fill(using: .sourceOver)
	}
}

private extension IconView {

	func commonInit() {
		addSubview(imageView)
		wantsLayer = true
		layer?.cornerRadius = 4.0
	}

	func rectForImageView() -> NSRect {
		guard !(iconImage?.isSymbol ?? false) else {
			if isThumbnailSlot {
				// A symbol is sharp at any size, so it is drawn at the Feed Icon Size, centered.
				let symbolSize = maximumSizeInSlot()
				return NSRect(x: floor((bounds.size.width - symbolSize.width) / 2.0), y: floor((bounds.size.height - symbolSize.height) / 2.0), width: symbolSize.width, height: symbolSize.height)
			}
			return NSRect(x: 0.0, y: 0.0, width: bounds.size.width, height: bounds.size.height)
		}

		guard let image = iconImage?.image else {
			return NSRect.zero
		}

		var imageSize = image.size
		let viewSize = bounds.size
		guard imageSize.width > 0.0, imageSize.height > 0.0 else {
			return NSRect.zero
		}
		if isThumbnailSlot {
			// What matters in the slot is the icon’s pixels, not its size in points.
			let screenScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
			imageSize = TimelineRowLayout.standInLogoSize(pixelSize: Self.pixelSize(of: image), maximumSize: maximumSizeInSlot(), screenScale: screenScale)
			guard imageSize.width > 0.0, imageSize.height > 0.0 else {
				return NSRect.zero
			}
		}

		// Aspect-fit, but never scale up — small icons render at natural size, centered.
		let factor = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height, 1.0)
		let width = imageSize.width * factor
		let height = imageSize.height * factor
		let originX = floor((viewSize.width - width) / 2.0)
		let originY = floor((viewSize.height - height) / 2.0)
		return NSRect(x: originX, y: originY, width: width, height: height)
	}

	/// The Feed Icon Size, or the slot’s size where that is smaller.
	func maximumSizeInSlot() -> NSSize {
		guard slotIconSize.width > 0.0, slotIconSize.height > 0.0 else {
			return bounds.size
		}
		return NSSize(width: min(slotIconSize.width, bounds.size.width), height: min(slotIconSize.height, bounds.size.height))
	}

	/// The image’s largest bitmap, in pixels. Its size in points when it has no bitmap.
	static func pixelSize(of image: NSImage) -> CGSize {
		var largestBitmapSize = CGSize.zero
		for representation in image.representations where representation.pixelsWide > Int(largestBitmapSize.width) {
			largestBitmapSize = CGSize(width: representation.pixelsWide, height: representation.pixelsHigh)
		}
		return largestBitmapSize.width > 0.0 && largestBitmapSize.height > 0.0 ? largestBitmapSize : image.size
	}
}
