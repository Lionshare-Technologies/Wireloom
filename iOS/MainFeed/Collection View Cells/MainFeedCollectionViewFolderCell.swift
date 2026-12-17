//
//  MainFeedCollectionViewFolderCell.swift
//  NetNewsWire-iOS
//
//  Created by Stuart Breckenridge on 14/07/2025.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import UIKit
import RSCore
import Images
import StoryKit

@MainActor protocol MainFeedCollectionViewFolderCellDelegate: AnyObject {
	func mainFeedCollectionFolderViewCellDisclosureDidToggle(_ sender: MainFeedCollectionViewFolderCell, expanding: Bool)
}

class MainFeedCollectionViewFolderCell: UICollectionViewCell {
	@IBOutlet var folderTitle: UILabel!
	@IBOutlet var faviconView: IconView!
	@IBOutlet var unreadCountLabel: UILabel!
	@IBOutlet var disclosureButton: UIButton!
	@IBOutlet var faviconWidthConstraint: NSLayoutConstraint?
	@IBOutlet var folderTitleLeadingConstraint: NSLayoutConstraint?

	private static let faviconWidth: CGFloat = 24
	private static let folderTitleSpacing: CGFloat = 8

	/// Without the icon, the title starts where the icon would be.
	var showsIcon = true {
		didSet {
			guard showsIcon != oldValue else {
				return
			}
			faviconView.isHidden = !showsIcon
			faviconWidthConstraint?.constant = showsIcon ? Self.faviconWidth : 0
			folderTitleLeadingConstraint?.constant = showsIcon ? Self.folderTitleSpacing : 0
		}
	}

	var delegate: MainFeedCollectionViewFolderCellDelegate?

	/// Wireloom: the worst health among the folder’s feeds, shown before the unread count
	/// while the folder is collapsed (Feeds tab only).
	var healthLevel: FeedHealthLevel? {
		didSet {
			updateHealthSymbol()
		}
	}
	private let healthSymbolView = FeedHealthSymbolView(frame: .zero)

	private func updateHealthSymbol() {
		healthSymbolView.updateSymbolSize()
		healthSymbolView.level = disclosureExpanded ? nil : healthLevel
	}

	private var _unreadCount: Int = 0
	var unreadCount: Int {
		get {
			return _unreadCount
		}
		set {
			_unreadCount = newValue
			let unreadCountText = unreadCountText
			unreadCountLabel.isHidden = unreadCountText == nil
			if unreadCountText != nil {
				updateUnreadCountVisibility()
			}
			unreadCountLabel.setUnreadCount(newValue)
			setNeedsUpdateConfiguration()
		}
	}

	private var unreadCountText: String? {
		AppDefaults.unreadCountDisplay.text(for: unreadCount)
	}

	/// Gray when grayscale icons are on.
	private var iconTintColor: UIColor {
		iconImage?.preferredColor ?? Assets.Colors.primaryAccent
	}

	var iconImage: IconImage? {
		didSet {
			faviconView.iconImage = iconImage
			faviconView.tintColor = iconTintColor
		}
	}

	// Mutate via setDisclosure(isExpanded:animated:) so configure-time calls
	// can skip animation — a 0.3s chevron spin during a diffable apply is wrong.
	private(set) var disclosureExpanded = true

	override func awakeFromNib() {
		MainActor.assumeIsolated {
			super.awakeFromNib()
			isAccessibilityElement = true
			folderTitle.isAccessibilityElement = false
			unreadCountLabel.isAccessibilityElement = false
			faviconView.isAccessibilityElement = false
			disclosureButton.isAccessibilityElement = false
			disclosureButton.addInteraction(UIPointerInteraction())
			healthSymbolView.install(in: contentView, after: folderTitle, before: unreadCountLabel)
		}
	}

	func updateExpandedState(animate: Bool) {
		let angle: CGFloat = disclosureExpanded ? 0 : -.pi / 2
		let transform = CGAffineTransform(rotationAngle: angle)
		let animations = {
			self.disclosureButton.transform = transform
		}
		if animate {
			UIView.animate(withDuration: 0.3, animations: animations)
		} else {
			animations()
		}
	}

	func updateUnreadCountVisibility(animated: Bool = true) {
		let alpha: CGFloat = (!disclosureExpanded && unreadCountText != nil) ? 1 : 0
		if animated {
			UIView.animate {
				self.unreadCountLabel.alpha = alpha
			}
		} else {
			unreadCountLabel.alpha = alpha
		}
	}

	@IBAction
	func toggleDisclosure() {
		setDisclosure(isExpanded: !disclosureExpanded, animated: true)
		delegate?.mainFeedCollectionFolderViewCellDisclosureDidToggle(self, expanding: disclosureExpanded)
	}

	func setDisclosure(isExpanded: Bool, animated: Bool) {
		disclosureExpanded = isExpanded
		updateExpandedState(animate: animated)
		updateUnreadCountVisibility(animated: animated)
		updateHealthSymbol()
	}

	override var accessibilityLabel: String? {
		get {
			var name = folderTitle.text ?? ""
			if !disclosureExpanded, let healthLevel, healthLevel != .healthy {
				name += ", \(SubscriptionsStrings.healthName(healthLevel))" // Wireloom
			}
			guard let unreadText = AppDefaults.unreadCountDisplay.accessibilityText(for: unreadCount) else {
				return "\(name) \(expandedStateMessage)"
			}
			return "\(name) \(unreadText) \(expandedStateMessage)"
		}
		set {}
	}

	private var expandedStateMessage: String {
		if disclosureExpanded {
			return NSLocalizedString("Expanded", comment: "Expanded")
		}
		return NSLocalizedString("Collapsed", comment: "Collapsed")
	}

	override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
		get {
			let name: String
			if disclosureExpanded {
				name = NSLocalizedString("Collapse", comment: "Collapse")
			} else {
				name = NSLocalizedString("Expand", comment: "Expand")
			}
			let toggleAction = UIAccessibilityCustomAction(name: name) { [weak self] _ in
				self?.toggleDisclosure()
				return true
			}
			return [toggleAction]
		}
		set {}
	}

	override func updateConfiguration(using state: UICellConfigurationState) {
		var backgroundConfig = UIBackgroundConfiguration.listCell().updated(for: state)

		// One style on iPhone and iPad: the system’s list cell background for the state, and the row’s usual text.
		folderTitle.textColor = .label
		faviconView.tintColor = iconTintColor
		folderTitle.font = UIFont.preferredFont(forTextStyle: .body)
		unreadCountLabel.textColor = .secondaryLabel
		unreadCountLabel.font = UIFont.preferredFont(forTextStyle: .body)
		disclosureButton.configuration?.baseForegroundColor = .label

		if state.cellDropState == .targeted {
			backgroundConfig.backgroundColor = .tertiarySystemFill
		}

		self.backgroundConfiguration = backgroundConfig
	}
}
