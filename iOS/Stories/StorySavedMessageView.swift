//
//  StorySavedMessageView.swift
//  Wireloom
//
//  The message shown above the article’s bottom bar after the reader saved
//  the article’s story with the Save button (Technotes/Wireloom12Design.md 3):
//  a filled bookmark, “Story saved” and a button, Notify Me of Updates.
//  It goes after four seconds, at a touch anywhere else, or when its owner
//  dismisses it (the article changed, the cover is closing). Choosing the
//  button turns updates on for the story, says so for a moment, and goes.
//
//  `show(in:above:story:)` is the only way in. The view holds nothing once
//  it is removed: its waiting tasks are cancelled and its touch recognizer
//  is taken off the container.
//

import UIKit
// swiftlint:disable:next duplicate_imports
import UIKit.UIGestureRecognizerSubclass
import StoryKit

final class StorySavedMessageView: UIView {

	private let story: Story
	private weak var anchorView: UIView?
	private weak var containerView: UIView?

	private let effectView = UIVisualEffectView(effect: nil)
	private let contentStackView = UIStackView()
	private let iconView = UIImageView()
	private let messageLabel = UILabel()
	private let notifyButton = UIButton(configuration: .plain())

	private var bottomConstraint: NSLayoutConstraint?
	private var touchDownRecognizer: TouchDownRecognizer?
	private var dismissalTask: Task<Void, Never>?
	private var announcementTask: Task<Void, Never>?
	private var isConfirmingUpdates = false
	private var isDismissing = false

	private static let cornerRadius: CGFloat = 22.0
	private static let gapAboveAnchor: CGFloat = 10.0
	private static let sideMargin: CGFloat = 16.0
	private static let maximumWidth: CGFloat = 500.0
	private static let contentInsets = NSDirectionalEdgeInsets(top: 12.0, leading: 16.0, bottom: 12.0, trailing: 12.0)
	private static let contentSpacing: CGFloat = 10.0
	private static let buttonContentInsets = NSDirectionalEdgeInsets(top: 6.0, leading: 10.0, bottom: 6.0, trailing: 10.0)
	/// Where the bar's row is taken to be when it can't be found on screen.
	private static let fallbackBarHeight: CGFloat = 44.0
	private static let slideDistance: CGFloat = 8.0
	private static let appearDuration: TimeInterval = 0.25
	private static let disappearDuration: TimeInterval = 0.2
	private static let showingDuration: TimeInterval = 4.0
	private static let confirmationDuration: TimeInterval = 1.5
	/// How long to wait again while VoiceOver is on the message.
	private static let voiceOverHoldDuration: TimeInterval = 1.0
	/// VoiceOver first reads the Save button's new value; the announcement follows it.
	private static let announcementDelay: TimeInterval = 0.4

	/// Shows the message in `container`, 10 pt above `anchor` (the bottom bar's row of buttons, which
	/// may be anywhere in the same window). The caller keeps the returned view weakly, to dismiss it
	/// when the article changes or the cover closes.
	@discardableResult
	static func show(in container: UIView, above anchor: UIView, story: Story) -> StorySavedMessageView {
		let messageView = StorySavedMessageView(story: story, anchorView: anchor)
		messageView.install(in: container)
		return messageView
	}

	private init(story: Story, anchorView: UIView) {
		self.story = story
		self.anchorView = anchorView
		super.init(frame: .zero)
		configureViews()
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not used")
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		// The bar's row moves when the window turns or is resized.
		updateBottomConstraint()
	}

	override func didMoveToSuperview() {
		super.didMoveToSuperview()
		if superview == nil {
			// Removed, by `dismiss` or with its container: nothing is left waiting.
			cancelWaiting()
		}
	}

	/// Takes the message away. Safe to call more than once.
	func dismiss(animated: Bool = true) {
		guard !isDismissing else {
			return
		}
		isDismissing = true
		cancelWaiting()

		guard animated, window != nil else {
			removeFromSuperview()
			return
		}
		UIView.animate(withDuration: Self.disappearDuration, delay: 0.0, options: [.curveEaseIn, .beginFromCurrentState]) {
			self.effectView.effect = nil
			self.contentStackView.alpha = 0.0
			if !UIAccessibility.isReduceMotionEnabled {
				self.transform = CGAffineTransform(translationX: 0.0, y: Self.slideDistance)
			}
		} completion: { _ in
			self.removeFromSuperview()
		}
	}
}

// MARK: - Private

private extension StorySavedMessageView {

	static func makeEffect() -> UIVisualEffect {
		if #available(iOS 26, *) {
			return UIGlassEffect(style: .regular)
		}
		return UIBlurEffect(style: .systemThickMaterial)
	}

	static var messageFont: UIFont {
		UIFont.preferredFont(forTextStyle: .subheadline)
	}

	static var buttonFont: UIFont {
		UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: UIFont.systemFont(ofSize: 15.0, weight: .semibold))
	}

	func configureViews() {
		translatesAutoresizingMaskIntoConstraints = false
		backgroundColor = .clear

		effectView.translatesAutoresizingMaskIntoConstraints = false
		if #available(iOS 26, *) {
			effectView.cornerConfiguration = .corners(radius: .fixed(Double(Self.cornerRadius)))
		} else {
			effectView.layer.cornerRadius = Self.cornerRadius
			effectView.layer.cornerCurve = .continuous
			effectView.clipsToBounds = true
		}
		addSubview(effectView)

		iconView.image = UIImage(systemName: StorySavingStrings.savedSymbolName)
		iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body, scale: .medium)
		iconView.tintColor = Assets.Colors.primaryAccent
		iconView.contentMode = .center
		iconView.setContentHuggingPriority(.required, for: .horizontal)
		iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

		messageLabel.text = StorySavingStrings.storySavedMessage
		messageLabel.font = Self.messageFont
		messageLabel.adjustsFontForContentSizeCategory = true
		messageLabel.textColor = .label
		messageLabel.numberOfLines = 0
		messageLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
		messageLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)

		var title = AttributedString(StorySavingStrings.notifyMeOfUpdatesTitle)
		title.font = Self.buttonFont
		var configuration = UIButton.Configuration.plain()
		configuration.attributedTitle = title
		configuration.baseForegroundColor = Assets.Colors.primaryAccent
		configuration.contentInsets = Self.buttonContentInsets
		notifyButton.configuration = configuration
		notifyButton.addTarget(self, action: #selector(notifyMeOfUpdates(_:)), for: .touchUpInside)
		notifyButton.isPointerInteractionEnabled = true
		notifyButton.setContentHuggingPriority(.required, for: .horizontal)
		notifyButton.setContentCompressionResistancePriority(UILayoutPriority(751), for: .horizontal)
		// Updates already on for the story (saved again): only “Story saved”.
		notifyButton.isHidden = SavedStories.shared.notifiesOfUpdates(story)

		contentStackView.axis = .horizontal
		contentStackView.alignment = .center
		contentStackView.spacing = Self.contentSpacing
		contentStackView.translatesAutoresizingMaskIntoConstraints = false
		contentStackView.isLayoutMarginsRelativeArrangement = true
		contentStackView.directionalLayoutMargins = Self.contentInsets
		contentStackView.addArrangedSubview(iconView)
		contentStackView.addArrangedSubview(messageLabel)
		contentStackView.addArrangedSubview(notifyButton)
		effectView.contentView.addSubview(contentStackView)

		NSLayoutConstraint.activate([
			effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
			effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
			effectView.topAnchor.constraint(equalTo: topAnchor),
			effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
			contentStackView.leadingAnchor.constraint(equalTo: effectView.contentView.leadingAnchor),
			contentStackView.trailingAnchor.constraint(equalTo: effectView.contentView.trailingAnchor),
			contentStackView.topAnchor.constraint(equalTo: effectView.contentView.topAnchor),
			contentStackView.bottomAnchor.constraint(equalTo: effectView.contentView.bottomAnchor)
		])
	}

	func install(in container: UIView) {
		containerView = container
		container.addSubview(self)

		// Side margins of 16 pt, and no wider than 500 pt, centred.
		let safeArea = container.safeAreaLayoutGuide
		let fullWidthConstraint = leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: Self.sideMargin)
		fullWidthConstraint.priority = UILayoutPriority(999)
		let bottomConstraint = bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: bottomConstant(in: container))
		self.bottomConstraint = bottomConstraint
		NSLayoutConstraint.activate([
			centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
			leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: Self.sideMargin),
			widthAnchor.constraint(lessThanOrEqualToConstant: Self.maximumWidth),
			fullWidthConstraint,
			bottomConstraint
		])

		let recognizer = TouchDownRecognizer(target: nil, action: nil)
		recognizer.cancelsTouchesInView = false
		recognizer.delaysTouchesEnded = false
		recognizer.touchDownHandler = { [weak self] touch in
			self?.touchDidBegin(touch)
		}
		container.addGestureRecognizer(recognizer)
		touchDownRecognizer = recognizer

		appear(in: container)
		scheduleDismissal(after: Self.showingDuration)
		announce(StorySavingStrings.storySavedMessage, after: Self.announcementDelay)
	}

	func appear(in container: UIView) {
		effectView.effect = nil
		contentStackView.alpha = 0.0
		if !UIAccessibility.isReduceMotionEnabled {
			transform = CGAffineTransform(translationX: 0.0, y: Self.slideDistance)
		}
		// So the message fades in where it belongs, not from an empty frame.
		container.layoutIfNeeded()
		UIView.animate(withDuration: Self.appearDuration, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction]) {
			self.effectView.effect = Self.makeEffect()
			self.contentStackView.alpha = 1.0
			self.transform = .identity
		}
	}

	/// The distance from the container's bottom edge to the message's, as a constraint constant:
	/// 10 pt above the anchor's top edge, wherever the bar has put it.
	func bottomConstant(in container: UIView) -> CGFloat {
		if let anchorView, anchorView.window != nil, anchorView.window === container.window {
			let anchorFrame = anchorView.convert(anchorView.bounds, to: container)
			return -(container.bounds.maxY - anchorFrame.minY + Self.gapAboveAnchor)
		}
		return -(container.safeAreaInsets.bottom + Self.fallbackBarHeight + Self.gapAboveAnchor)
	}

	func updateBottomConstraint() {
		guard let containerView, let bottomConstraint, !isDismissing else {
			return
		}
		let constant = bottomConstant(in: containerView)
		if abs(bottomConstraint.constant - constant) > 0.5 {
			bottomConstraint.constant = constant
		}
	}

	func touchDidBegin(_ touch: UITouch) {
		if let touchedView = touch.view, touchedView.isDescendant(of: self) {
			return
		}
		dismiss()
	}

	@objc func notifyMeOfUpdates(_ sender: Any?) {
		guard !isDismissing, !isConfirmingUpdates else {
			return
		}
		isConfirmingUpdates = true
		SavedStories.shared.setNotifiesOfUpdates(true, for: story)

		iconView.image = UIImage(systemName: StorySavingStrings.confirmedSymbolName)
		messageLabel.text = StorySavingStrings.willNotifyOfUpdatesMessage
		notifyButton.isHidden = true
		announce(StorySavingStrings.willNotifyOfUpdatesMessage, after: 0.0)
		scheduleDismissal(after: Self.confirmationDuration)
	}

	func scheduleDismissal(after seconds: TimeInterval) {
		dismissalTask?.cancel()
		dismissalTask = Task { [weak self] in
			try? await Task.sleep(for: .seconds(seconds))
			guard !Task.isCancelled else {
				return
			}
			self?.dismissalTimeDidArrive()
		}
	}

	func dismissalTimeDidArrive() {
		// A VoiceOver reader on the message keeps it until they move on.
		if UIAccessibility.isVoiceOverRunning, !isConfirmingUpdates, hasVoiceOverFocus {
			scheduleDismissal(after: Self.voiceOverHoldDuration)
			return
		}
		dismiss()
	}

	var hasVoiceOverFocus: Bool {
		let identifier = UIAccessibility.AssistiveTechnologyIdentifier.notificationVoiceOver
		guard let focusedElement = UIAccessibility.focusedElement(using: identifier) else {
			return false
		}
		let focusedObject = focusedElement as AnyObject
		return focusedObject === notifyButton || focusedObject === messageLabel
	}

	func announce(_ text: String, after delay: TimeInterval) {
		guard UIAccessibility.isVoiceOverRunning else {
			return
		}
		announcementTask?.cancel()
		announcementTask = Task {
			if delay > 0.0 {
				try? await Task.sleep(for: .seconds(delay))
			}
			guard !Task.isCancelled else {
				return
			}
			UIAccessibility.post(notification: .announcement, argument: text)
		}
	}

	func cancelWaiting() {
		dismissalTask?.cancel()
		dismissalTask = nil
		announcementTask?.cancel()
		announcementTask = nil
		if let touchDownRecognizer {
			touchDownRecognizer.touchDownHandler = nil
			touchDownRecognizer.view?.removeGestureRecognizer(touchDownRecognizer)
		}
		touchDownRecognizer = nil
	}
}

// MARK: - TouchDownRecognizer

/// Reports each touch that begins in its view and then fails, so it never takes a touch from
/// anything: the article still scrolls and the bar's buttons still work.
private final class TouchDownRecognizer: UIGestureRecognizer {

	var touchDownHandler: ((UITouch) -> Void)?

	override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
		super.touchesBegan(touches, with: event)
		let handler = touchDownHandler
		state = .failed
		if let touch = touches.first {
			handler?(touch)
		}
	}
}
