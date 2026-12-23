//
//  NewStoriesCapsuleButton.swift
//  Wireloom
//
//  “3 new stories”, with an up arrow: the capsule under the navigation bar
//  of Stories and Coverage Gaps when stories arrived while the list is
//  scrolled down (Technotes/Wireloom12Design.md 1). Accent fill, white
//  text, at least 36 pt high. The timeline places it and scrolls to the top
//  when it is tapped (MainTimelineViewController+Reading.swift).
//

import UIKit

final class NewStoriesCapsuleButton: UIButton {

	static let minimumHeight: CGFloat = 36.0
	private static let horizontalPadding: CGFloat = 16.0
	private static let verticalPadding: CGFloat = 6.0
	private static let imagePadding: CGFloat = 6.0
	private static let titlePointSize: CGFloat = 15.0
	private static let symbolPointSize: CGFloat = 13.0
	private static let maximumTitlePointSize: CGFloat = 28.0

	/// How many stories arrived. The title follows it.
	var count = 0 {
		didSet {
			if count != oldValue {
				updateContents()
			}
		}
	}

	/// What the timeline last asked for; the button fades in and out.
	var isShown = false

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
		layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height / 2.0).cgPath
	}
}

private extension NewStoriesCapsuleButton {

	func commonInit() {
		var buttonConfiguration = UIButton.Configuration.filled()
		buttonConfiguration.cornerStyle = .capsule
		buttonConfiguration.baseBackgroundColor = Assets.Colors.primaryAccent
		buttonConfiguration.baseForegroundColor = UIColor.white
		buttonConfiguration.imagePadding = Self.imagePadding
		buttonConfiguration.titleLineBreakMode = .byTruncatingTail
		buttonConfiguration.contentInsets = NSDirectionalEdgeInsets(top: Self.verticalPadding, leading: Self.horizontalPadding, bottom: Self.verticalPadding, trailing: Self.horizontalPadding)
		configuration = buttonConfiguration

		layer.shadowColor = UIColor.black.cgColor
		layer.shadowOpacity = 0.22
		layer.shadowRadius = 9.0
		layer.shadowOffset = CGSize(width: 0.0, height: 6.0)

		heightAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumHeight).isActive = true
		setContentCompressionResistancePriority(.defaultHigh, for: .vertical)
		isPointerInteractionEnabled = true

		registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: NewStoriesCapsuleButton, _: UITraitCollection) in
			button.updateContents()
		}
		updateContents()
	}

	/// The title and the arrow, in the fonts for the current text size.
	func updateContents() {
		guard var buttonConfiguration = configuration else {
			return
		}
		let metrics = UIFontMetrics(forTextStyle: .subheadline)
		let titleFont = metrics.scaledFont(for: UIFont.systemFont(ofSize: Self.titlePointSize, weight: .semibold), maximumPointSize: Self.maximumTitlePointSize)
		let symbolPointSize = metrics.scaledValue(for: Self.symbolPointSize)
		let symbolConfiguration = UIImage.SymbolConfiguration(pointSize: min(symbolPointSize, Self.maximumTitlePointSize), weight: .bold)
		buttonConfiguration.image = UIImage(systemName: StoryReadingStrings.newStoriesSymbolName, withConfiguration: symbolConfiguration)

		var attributes = AttributeContainer()
		attributes.uiKit.font = titleFont
		buttonConfiguration.attributedTitle = AttributedString(StoryReadingStrings.newStories(count), attributes: attributes)
		configuration = buttonConfiguration
	}
}
