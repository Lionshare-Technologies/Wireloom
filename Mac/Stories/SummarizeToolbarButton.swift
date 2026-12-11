//
//  SummarizeToolbarButton.swift
//  Wireloom
//
//  The Summarize toolbar item's button (design 3.1): the Summarize symbol,
//  which animates while a summary is being made and takes the accent colour
//  when one exists for the article or its story. The symbol is drawn by an
//  image view inside the button, since symbol effects need one.
//

import AppKit
import Symbols

/// What the Summarize button shows.
enum SummarizeButtonState {
	/// No summary.
	case plain
	/// A summary of the article or its story is being made.
	case working
	/// A summary exists for the article or its story.
	case summaryAvailable
}

final class SummarizeToolbarButton: NSButton {

	private let symbolView: NSImageView = {
		let imageView = NSImageView()
		imageView.imageScaling = .scaleProportionallyDown
		imageView.translatesAutoresizingMaskIntoConstraints = false
		return imageView
	}()

	var summaryState: SummarizeButtonState = .plain {
		didSet {
			if summaryState != oldValue {
				updateSymbol()
			}
		}
	}

	/// What a click does here: "Summarize Article" or "Summarize Story".
	var commandTitle = StorySummaryStrings.summarizeArticleTitle

	override var isEnabled: Bool {
		didSet {
			symbolView.isEnabled = isEnabled
		}
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	/// Clicks on the symbol are the button's.
	override func hitTest(_ point: NSPoint) -> NSView? {
		super.hitTest(point) == nil ? nil : self
	}

	override func accessibilityLabel() -> String? {
		commandTitle
	}

	override func accessibilityValue() -> Any? {
		switch summaryState {
		case .plain:
			return nil
		case .working:
			return StorySummaryStrings.summarizingAccessibilityValue
		case .summaryAvailable:
			return StorySummaryStrings.summaryAvailableAccessibilityValue
		}
	}

	/// Bounces the symbol once: a summary was finished while the panel was closed.
	func bounce() {
		guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
			return
		}
		symbolView.addSymbolEffect(.bounce)
	}
}

private extension SummarizeToolbarButton {

	func commonInit() {
		wantsLayer = true
		bezelStyle = .texturedRounded
		title = ""
		image = nil
		widthAnchor.constraint(equalTo: heightAnchor).isActive = true

		symbolView.image = NSImage(systemSymbolName: SummarySymbol.summarize, accessibilityDescription: nil)
		addSubview(symbolView)
		NSLayoutConstraint.activate([
			symbolView.centerXAnchor.constraint(equalTo: centerXAnchor),
			symbolView.centerYAnchor.constraint(equalTo: centerYAnchor)
		])
		updateSymbol()
	}

	func updateSymbol() {
		symbolView.removeAllSymbolEffects()
		switch summaryState {
		case .plain:
			symbolView.contentTintColor = nil
		case .working:
			symbolView.contentTintColor = nil
			if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
				symbolView.addSymbolEffect(.variableColor.iterative)
			}
		case .summaryAvailable:
			symbolView.contentTintColor = NSColor.controlAccentColor
		}
	}
}
