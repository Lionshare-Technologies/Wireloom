//
//  MainFeedCollectionViewCell.swift
//  NetNewsWire-iOS
//
//  Created by Stuart Breckenridge on 23/06/2025.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import UIKit
import RSCore
import Account
import RSTree
import Images
import StoryKit

final class MainFeedCollectionViewCell: UICollectionViewCell {
	@IBOutlet var feedTitle: UILabel!
	@IBOutlet var faviconView: IconView!
	@IBOutlet var unreadCountLabel: UILabel!
	@IBOutlet var faviconWidthConstraint: NSLayoutConstraint?
	@IBOutlet var feedTitleLeadingConstraint: NSLayoutConstraint?
	private var faviconLeadingConstraint: NSLayoutConstraint?

	private static let faviconWidth: CGFloat = 24
	private static let feedTitleSpacing: CGFloat = 8

	/// Without the icon, the title starts where the icon would be.
	var showsIcon = true {
		didSet {
			guard showsIcon != oldValue else {
				return
			}
			faviconView.isHidden = !showsIcon
			faviconWidthConstraint?.constant = showsIcon ? Self.faviconWidth : 0
			feedTitleLeadingConstraint?.constant = showsIcon ? Self.feedTitleSpacing : 0
		}
	}

	var iconImage: IconImage? {
		didSet {
			faviconView.iconImage = iconImage
			faviconView.tintColor = iconImage?.preferredColor ?? Assets.Colors.secondaryAccent
		}
	}

	/// Wireloom: the feed’s health, shown before the unread count when it isn’t Healthy (Feeds tab only).
	var healthLevel: FeedHealthLevel? {
		get {
			healthSymbolView.level
		}
		set {
			healthSymbolView.updateSymbolSize()
			healthSymbolView.level = newValue
		}
	}
	private let healthSymbolView = FeedHealthSymbolView(frame: .zero)

	private var _unreadCount: Int = 0

	var unreadCount: Int {
		get {
			return _unreadCount
		}
		set {
			_unreadCount = newValue
			unreadCountLabel.isHidden = AppDefaults.unreadCountDisplay.text(for: newValue) == nil
			unreadCountLabel.setUnreadCount(newValue)
			setNeedsUpdateConfiguration()
		}
	}

	/// If the feed is contained in a folder, the indentation level is 1
	/// and the cell's favicon leading constrain is increased. Otherwise,
	/// it has the standard leading constraint.
	///
	/// On the storyboard, no leading constraint is set.
	var indentationLevel: Int = 0 {
		didSet {
			if indentationLevel == 1 {
				faviconLeadingConstraint?.constant = 32
			} else {
				faviconLeadingConstraint?.constant = 16
			}
		}
	}

	override var accessibilityLabel: String? {
		get {
			var name = feedTitle.text ?? ""
			if let healthLevel, healthLevel != .healthy {
				name += ", \(SubscriptionsStrings.healthName(healthLevel))" // Wireloom
			}
			guard let unreadText = AppDefaults.unreadCountDisplay.accessibilityText(for: unreadCount) else {
				return name
			}
			return "\(name) \(unreadText)"
		}
		set {}
	}

    override func awakeFromNib() {
		MainActor.assumeIsolated {
			super.awakeFromNib()
			isAccessibilityElement = true
			feedTitle.isAccessibilityElement = false
			unreadCountLabel.isAccessibilityElement = false
			faviconView.isAccessibilityElement = false
			faviconLeadingConstraint = faviconView.leadingAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.leadingAnchor)
			faviconLeadingConstraint?.isActive = true
			healthSymbolView.install(in: contentView, after: feedTitle, before: unreadCountLabel)
		}
    }

	override func updateConfiguration(using state: UICellConfigurationState) {
		// One style on iPhone and iPad: the system’s list cell background for the state, and the row’s usual text.
		feedTitle.textColor = .label
		feedTitle.font = UIFont.preferredFont(forTextStyle: .body)
		unreadCountLabel.font = UIFont.preferredFont(forTextStyle: .body)
		unreadCountLabel.textColor = .secondaryLabel
		faviconView.tintColor = iconImage?.preferredColor ?? Assets.Colors.secondaryAccent
		backgroundConfiguration = UIBackgroundConfiguration.listCell().updated(for: state)
	}
}
