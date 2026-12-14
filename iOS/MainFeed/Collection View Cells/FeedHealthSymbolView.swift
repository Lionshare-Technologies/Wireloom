//
//  FeedHealthSymbolView.swift
//  Wireloom
//
//  The health symbol a feeds list row shows before its unread count when
//  the feed is not Healthy (PrePublishDesign.md section 5.3), and the
//  symbols and colours of the three health levels.
//
//  The rows are storyboard cells. The symbol is added in code, between the
//  title and the unread count, so the storyboard stays as it is upstream.
//

import UIKit
import StoryKit

extension FeedHealthLevel {

	var symbolName: String {
		switch self {
		case .needsAttention:
			"exclamationmark.triangle.fill"
		case .limited:
			"minus.circle.fill"
		case .healthy:
			"checkmark.circle.fill"
		}
	}

	/// Never the only sign of the level: the symbols differ in shape, and VoiceOver reads the level’s name.
	var symbolColor: UIColor {
		switch self {
		case .needsAttention:
			.systemOrange
		case .limited:
			.systemYellow
		case .healthy:
			.systemGreen
		}
	}
}

final class FeedHealthSymbolView: UIImageView {

	/// The symbol’s size at the default text size. It grows with the text.
	private static let pointSize: CGFloat = 15
	private static let spacingBeforeUnreadCount: CGFloat = 6

	/// Nil and Healthy show nothing, and take no room.
	var level: FeedHealthLevel? {
		didSet {
			if level != oldValue {
				update()
			}
		}
	}

	/// On the accent-coloured selected row the symbol is white, as the row’s text is.
	var isOnAccentBackground = false {
		didSet {
			if isOnAccentBackground != oldValue {
				updateTintColor()
			}
		}
	}

	private var zeroWidthConstraint: NSLayoutConstraint?
	private var spacingConstraint: NSLayoutConstraint?

	private var shownLevel: FeedHealthLevel? {
		guard let level, level != .healthy else {
			return nil
		}
		return level
	}

	/// Puts the symbol between the title and the unread count, in place of the storyboard’s
	/// constraint that ties those two together. Does nothing when that constraint isn’t found.
	func install(in contentView: UIView, after titleLabel: UILabel, before unreadCountLabel: UILabel) {
		guard superview == nil, let titleToCount = Self.constraint(in: contentView, from: unreadCountLabel, to: titleLabel) else {
			return
		}

		translatesAutoresizingMaskIntoConstraints = false
		isAccessibilityElement = false
		contentMode = .center
		isHidden = true
		setContentHuggingPriority(.required, for: .horizontal)
		setContentCompressionResistancePriority(.required, for: .horizontal)
		contentView.addSubview(self)

		titleToCount.isActive = false
		let zeroWidth = widthAnchor.constraint(equalToConstant: 0)
		let spacing = unreadCountLabel.leadingAnchor.constraint(equalTo: trailingAnchor, constant: 0)
		NSLayoutConstraint.activate([
			leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: titleToCount.constant),
			centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
			spacing,
			zeroWidth
		])
		zeroWidthConstraint = zeroWidth
		spacingConstraint = spacing
		update()
	}

	/// The symbol follows the text size. Call when the row is configured.
	func updateSymbolSize() {
		let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: Self.pointSize))
		preferredSymbolConfiguration = UIImage.SymbolConfiguration(font: font)
	}
}

private extension FeedHealthSymbolView {

	/// The storyboard’s constraint between the unread count’s leading edge and the title’s trailing edge.
	static func constraint(in contentView: UIView, from unreadCountLabel: UILabel, to titleLabel: UILabel) -> NSLayoutConstraint? {
		contentView.constraints.first { constraint in
			let isCountToTitle = constraint.firstItem === unreadCountLabel && constraint.firstAttribute == .leading && constraint.secondItem === titleLabel && constraint.secondAttribute == .trailing
			let isTitleToCount = constraint.firstItem === titleLabel && constraint.firstAttribute == .trailing && constraint.secondItem === unreadCountLabel && constraint.secondAttribute == .leading
			return isCountToTitle || isTitleToCount
		}
	}

	func update() {
		guard superview != nil else {
			return
		}
		let visibleLevel = shownLevel
		if let visibleLevel {
			updateSymbolSize()
			image = UIImage(systemName: visibleLevel.symbolName)
		} else {
			image = nil
		}
		isHidden = visibleLevel == nil
		zeroWidthConstraint?.isActive = visibleLevel == nil
		spacingConstraint?.constant = visibleLevel == nil ? 0 : Self.spacingBeforeUnreadCount
		updateTintColor()
	}

	func updateTintColor() {
		tintColor = isOnAccentBackground ? .white : shownLevel?.symbolColor
	}
}
