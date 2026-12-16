//
//  StorySourceMenuButton.swift
//  Wireloom
//
//  The source menu in the middle of the article cover’s top bar while a
//  story with two or more sources is open: a capsule showing the name of
//  the source being read, glass on iOS 26, whose menu lists the story’s
//  sources. Choosing one shows that source’s article in place
//  (ArticleViewController+SourceMenu.swift).
//

import UIKit

final class StorySourceMenuButton: UIButton {

	/// The story’s sources, asked for each time the menu opens.
	var choicesProvider: (() -> [ArticleCoverageSection.SourceChoice])?
	/// Called with the source the reader chose, unless it is the one being read.
	var chooseHandler: ((ArticleCoverageSection.SourceChoice) -> Void)?

	/// The name of the source being read.
	var sourceName = "" {
		didSet {
			if sourceName != oldValue {
				updateTitle()
			}
		}
	}

	/// The button is never wider than this: the name is cut short at the end instead.
	var maximumWidth: CGFloat {
		get {
			maximumWidthConstraint.constant
		}
		set {
			if maximumWidthConstraint.constant != newValue {
				maximumWidthConstraint.constant = newValue
			}
		}
	}

	private lazy var maximumWidthConstraint: NSLayoutConstraint = widthAnchor.constraint(lessThanOrEqualToConstant: StorySourceMenuButton.initialMaximumWidth)

	private static let initialMaximumWidth: CGFloat = 220.0
	private static let chevronPadding: CGFloat = 4.0
	private static let contentInsets = NSDirectionalEdgeInsets(top: 6.0, leading: 12.0, bottom: 6.0, trailing: 10.0)

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}
}

private extension StorySourceMenuButton {

	func commonInit() {
		var buttonConfiguration: UIButton.Configuration
		if #available(iOS 26, *) {
			buttonConfiguration = .glass()
		} else {
			buttonConfiguration = .gray()
		}
		buttonConfiguration.cornerStyle = .capsule
		buttonConfiguration.baseForegroundColor = .label
		buttonConfiguration.contentInsets = Self.contentInsets
		buttonConfiguration.titleLineBreakMode = .byTruncatingTail
		buttonConfiguration.image = UIImage(systemName: "chevron.down")
		buttonConfiguration.imagePlacement = .trailing
		buttonConfiguration.imagePadding = Self.chevronPadding
		buttonConfiguration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .footnote)
		buttonConfiguration.imageColorTransformer = UIConfigurationColorTransformer { _ in
			.secondaryLabel
		}
		configuration = buttonConfiguration

		// Large text stops growing here, so the bar keeps its height and its buttons their room.
		maximumContentSizeCategory = .extraExtraExtraLarge
		translatesAutoresizingMaskIntoConstraints = false
		setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		maximumWidthConstraint.isActive = true

		showsMenuAsPrimaryAction = true
		// Built each time the menu opens, so its sources and its checkmark are current.
		let sourcesElement = UIDeferredMenuElement.uncached { [weak self] completion in
			completion(self?.menuActions() ?? [])
		}
		menu = UIMenu(title: StoriesListStrings.sourceMenuTitle, children: [sourcesElement])

		accessibilityLabel = StoriesListStrings.sourceMenuAccessibilityLabel
		accessibilityHint = StoriesListStrings.sourceMenuAccessibilityHint

		registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
			self.updateTitle()
		}
		updateTitle()
	}

	/// The source’s name in semibold subheadline, at the button’s own (capped) text size.
	func updateTitle() {
		let subheadlineFont = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traitCollection)
		var title = AttributedString(sourceName)
		title.font = UIFont.systemFont(ofSize: subheadlineFont.pointSize, weight: .semibold)
		configuration?.attributedTitle = title
		accessibilityValue = sourceName
	}

	func menuActions() -> [UIMenuElement] {
		let choices = choicesProvider?() ?? []
		return choices.map { choice in
			UIAction(title: choice.sourceName, subtitle: choice.leanName, state: choice.isCurrent ? .on : .off) { [weak self] _ in
				guard !choice.isCurrent else {
					return
				}
				self?.chooseHandler?(choice)
			}
		}
	}
}
