//
//  FeedLeanPickerView.swift
//  Wireloom
//
//  The lean picker in the feed inspector: a segmented control with the five
//  positions. A label the user set shows as the selected segment. A
//  suggestion that is not confirmed yet shows as a dashed outline around its
//  segment, with nothing selected. Below are a line that says which it is,
//  and buttons to confirm a suggestion or clear the label.
//

import AppKit
import Account

final class FeedLeanPickerView: NSView {

	var feed: Feed? {
		didSet {
			updateUI()
		}
	}

	private let titleLabel = NSTextField(labelWithString: NSLocalizedString("Lean", comment: "Title of the lean picker in the feed inspector"))
	private let segmentedControl = NSSegmentedControl()
	private let suggestionOutlineView = LeanSuggestionOutlineView()
	private let statusLabel = NSTextField(labelWithString: "")
	private let confirmButton = NSButton(title: NSLocalizedString("Confirm", comment: "Button that confirms a suggested lean label"), target: nil, action: nil)
	private let clearButton = NSButton(title: NSLocalizedString("Clear", comment: "Button that removes a feed’s lean label"), target: nil, action: nil)

	private static let segmentPadding: CGFloat = 12.0
	private static let verticalSpacing: CGFloat = 6.0

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	// MARK: - Actions

	@objc func segmentChanged(_ sender: Any?) {
		let positions = LeanScalePosition.allCases
		let selectedSegment = segmentedControl.selectedSegment
		guard positions.indices.contains(selectedSegment) else {
			return
		}
		feed?.chooseLean(positions[selectedSegment])
		updateUI()
	}

	@objc func confirmSuggestion(_ sender: Any?) {
		feed?.confirmSuggestedLean()
		updateUI()
	}

	@objc func clearLabel(_ sender: Any?) {
		feed?.clearLean()
		updateUI()
	}

	// MARK: - Notifications

	@objc func feedSettingDidChange(_ notification: Notification) {
		guard let changedFeed = notification.object as? Feed, changedFeed === feed else {
			return
		}
		updateUI()
	}
}

private extension FeedLeanPickerView {

	func commonInit() {
		titleLabel.textColor = NSColor.secondaryLabelColor

		let positions = LeanScalePosition.allCases
		let segmentFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
		segmentedControl.controlSize = .small
		segmentedControl.font = segmentFont
		segmentedControl.segmentCount = positions.count
		segmentedControl.trackingMode = .selectOne
		segmentedControl.target = self
		segmentedControl.action = #selector(segmentChanged(_:))
		segmentedControl.setAccessibilityLabel(NSLocalizedString("Lean", comment: "Title of the lean picker in the feed inspector"))
		var segmentWidths = [CGFloat]()
		for position in positions {
			let labelWidth = ceil((position.name as NSString).size(withAttributes: [.font: segmentFont]).width)
			let segmentWidth = labelWidth + Self.segmentPadding
			segmentedControl.setLabel(position.name, forSegment: position.index)
			segmentedControl.setWidth(segmentWidth, forSegment: position.index)
			segmentWidths.append(segmentWidth)
		}
		suggestionOutlineView.segmentWidths = segmentWidths
		// The inspector widens to fit the control, rather than the control being squeezed.
		segmentedControl.setContentCompressionResistancePriority(.required, for: .horizontal)

		statusLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
		statusLabel.textColor = NSColor.secondaryLabelColor
		statusLabel.lineBreakMode = .byTruncatingTail

		for button in [confirmButton, clearButton] {
			button.controlSize = .small
			button.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
			button.target = self
		}
		confirmButton.action = #selector(confirmSuggestion(_:))
		clearButton.action = #selector(clearLabel(_:))

		let buttonStackView = NSStackView(views: [confirmButton, clearButton])
		buttonStackView.orientation = .horizontal
		buttonStackView.spacing = 8.0

		let stackView = NSStackView(views: [titleLabel, segmentedControl, statusLabel, buttonStackView])
		stackView.orientation = .vertical
		stackView.alignment = .leading
		stackView.spacing = Self.verticalSpacing
		stackView.translatesAutoresizingMaskIntoConstraints = false
		addSubview(stackView)

		suggestionOutlineView.translatesAutoresizingMaskIntoConstraints = false
		addSubview(suggestionOutlineView)

		NSLayoutConstraint.activate([
			stackView.topAnchor.constraint(equalTo: topAnchor),
			stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
			stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
			stackView.bottomAnchor.constraint(equalTo: bottomAnchor),
			suggestionOutlineView.topAnchor.constraint(equalTo: segmentedControl.topAnchor),
			suggestionOutlineView.leadingAnchor.constraint(equalTo: segmentedControl.leadingAnchor),
			suggestionOutlineView.trailingAnchor.constraint(equalTo: segmentedControl.trailingAnchor),
			suggestionOutlineView.bottomAnchor.constraint(equalTo: segmentedControl.bottomAnchor)
		])

		NotificationCenter.default.addObserver(self, selector: #selector(feedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		updateUI()
	}

	func updateUI() {
		let state = feed?.leanState ?? FeedLeanState.none
		let hasFeed = feed != nil

		switch state {
		case .none:
			segmentedControl.selectedSegment = -1
			suggestionOutlineView.suggestedSegment = nil
		case .suggested(let position):
			segmentedControl.selectedSegment = -1
			suggestionOutlineView.suggestedSegment = position.index
		case .chosen(let position):
			segmentedControl.selectedSegment = position.index
			suggestionOutlineView.suggestedSegment = nil
		}

		segmentedControl.isEnabled = hasFeed
		statusLabel.stringValue = hasFeed ? state.statusText : ""
		confirmButton.isEnabled = hasFeed && state.isSuggested
		clearButton.isEnabled = hasFeed && state.position != nil
		segmentedControl.setAccessibilityValueDescription(hasFeed ? state.summaryText : nil)
	}
}

// MARK: - LeanSuggestionOutlineView

/// Draws a dashed outline around one segment of the segmented control it
/// covers. Clicks pass through to the control.
private final class LeanSuggestionOutlineView: NSView {

	/// The width given to each segment of the control.
	var segmentWidths = [CGFloat]()

	var suggestedSegment: Int? {
		didSet {
			if suggestedSegment != oldValue {
				needsDisplay = true
			}
		}
	}

	private static let outlineInset: CGFloat = 2.5
	private static let cornerRadius: CGFloat = 4.0
	private static let lineWidth: CGFloat = 1.0
	private static let dashPattern: [CGFloat] = [3.0, 2.0]

	override func hitTest(_ point: NSPoint) -> NSView? {
		nil
	}

	override func draw(_ dirtyRect: NSRect) {
		guard let suggestedSegment, segmentWidths.indices.contains(suggestedSegment) else {
			return
		}
		let totalWidth = segmentWidths.reduce(0.0, +)
		guard totalWidth > 0.0 else {
			return
		}

		// The control is a little wider than its segments, so the segments are placed by proportion.
		let widthBefore = segmentWidths[..<suggestedSegment].reduce(0.0, +)
		let originX = bounds.minX + bounds.width * (widthBefore / totalWidth)
		let width = bounds.width * (segmentWidths[suggestedSegment] / totalWidth)
		let segmentRect = NSRect(x: originX, y: bounds.minY, width: width, height: bounds.height)
		let outlineRect = segmentRect.insetBy(dx: Self.outlineInset, dy: Self.outlineInset)
		guard outlineRect.width > 0.0, outlineRect.height > 0.0 else {
			return
		}

		let path = NSBezierPath(roundedRect: outlineRect, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius)
		path.lineWidth = Self.lineWidth
		path.setLineDash(Self.dashPattern, count: Self.dashPattern.count, phase: 0.0)
		NSColor.labelColor.setStroke()
		path.stroke()
	}
}
