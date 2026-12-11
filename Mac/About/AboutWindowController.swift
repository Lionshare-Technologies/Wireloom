//
//  AboutWindowController.swift
//  NetNewsWire
//
//  Created by Stuart Breckenridge on 26/06/2025.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import AppKit

final class AboutWindowController: NSWindowController {
	@IBOutlet var appIconImageView: NSImageView!
	@IBOutlet var appTitleLabel: NSTextField!
	@IBOutlet var versionLabel: NSTextField!
	@IBOutlet var copyrightLabel: LinksTextView!
	@IBOutlet var websiteLabel: LinkLabel!
	@IBOutlet var creditsTextView: LinksTextView!

	override func windowDidLoad() {
		super.windowDidLoad()
		configureWindow()
		updateUI()
	}
}

private extension AboutWindowController {
	func configureWindow() {
		window?.isOpaque = false
		window?.backgroundColor = .clear
		window?.titlebarAppearsTransparent = true
		window?.titleVisibility = .hidden
		window?.styleMask.insert(.fullSizeContentView)
		if #available(macOS 26.0, *) {
			if let contentView = window?.contentView {
				let visualEffectView = NSGlassEffectView(frame: contentView.bounds)
				visualEffectView.tintColor = .clear
				visualEffectView.autoresizingMask = [.width, .height]
				contentView.addSubview(visualEffectView, positioned: .below, relativeTo: nil)
			}
		} else {
			if let contentView = window?.contentView {
				let visualEffectView = NSVisualEffectView(frame: contentView.bounds)
				visualEffectView.blendingMode = .behindWindow
				visualEffectView.material = .underWindowBackground
				visualEffectView.state = .active
				visualEffectView.autoresizingMask = [.width, .height]
				contentView.addSubview(visualEffectView, positioned: .below, relativeTo: nil)
			}
		}
	}

	func updateUI() {
		// App Icon
		appIconImageView.image = NSApp.applicationIconImage

		// Version
		let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
		let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
		let versionString = "Version \(version) (Build \(build))"
		versionLabel.stringValue = versionString

		// Copyright
		copyrightLabel.textStorage?.setAttributedString(copyrightAttributedString())

		// Credits
		creditsTextView.textStorage?.setAttributedString(creditsAttributedString())

		// URL
		let attributedString = NSMutableAttributedString(string: WireloomAbout.repositoryTitle)
		if let url = URL(string: WireloomAbout.repositoryURLString) {
			attributedString.addAttribute(.link, value: url, range: NSRange(location: 0, length: attributedString.length))
		}
		attributedString.addAttribute(.foregroundColor, value: NSColor.systemBlue, range: NSRange(location: 0, length: attributedString.length))
		attributedString.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: attributedString.length))
		websiteLabel.attributedStringValue = attributedString
	}
}

// MARK: - Wireloom

private extension AboutWindowController {

	/// The left column of a credit row ends here, and the right column starts.
	static let creditColumnLocation: CGFloat = 84

	static var creditsFont: NSFont {
		NSFont.systemFont(ofSize: NSFont.smallSystemFontSize + 1)
	}

	static var creditsBoldFont: NSFont {
		NSFont.boldSystemFont(ofSize: NSFont.smallSystemFontSize + 1)
	}

	/// “Copyright © 2026 Lionshare Technologies LLC”, centered under the icon.
	func copyrightAttributedString() -> NSAttributedString {
		let paragraphStyle = NSMutableParagraphStyle()
		paragraphStyle.alignment = .center
		let attributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: paragraphStyle,
			.foregroundColor: NSColor.secondaryLabelColor,
			.font: NSFont.preferredFont(forTextStyle: .subheadline)
		]
		return NSAttributedString(string: WireloomAbout.copyrightLine(), attributes: attributes)
	}

	/// The credits, the dedication, NetNewsWire’s copyright notice and the Licenses link.
	func creditsAttributedString() -> NSAttributedString {
		let credits = NSMutableAttributedString()
		credits.append(headingLine(WireloomAbout.creditsTitle))
		credits.append(creditRow(label: WireloomAbout.forkedFromLabel, linkTitle: WireloomAbout.netNewsWireName, urlString: WireloomAbout.netNewsWireURLString, suffix: WireloomAbout.netNewsWireAuthorSuffix))
		credits.append(creditRow(label: WireloomAbout.readerViewLabel, linkTitle: WireloomAbout.readabilityName, urlString: WireloomAbout.readabilityURLString, suffix: WireloomAbout.readabilityAuthorSuffix))
		credits.append(textLine(""))
		credits.append(headingLine(WireloomAbout.dedicationTitle))
		credits.append(quoteLine(WireloomAbout.dedicationQuote))
		credits.append(textLine(WireloomAbout.dedicationQuoteAttribution, color: NSColor.secondaryLabelColor))
		credits.append(textLine(""))
		credits.append(textLine(WireloomAbout.dedicationText))
		credits.append(textLine(""))
		credits.append(textLine(WireloomAbout.portionsCopyrightLine, color: NSColor.secondaryLabelColor))
		credits.append(linkLine(WireloomAbout.licensesTitle, urlString: WireloomAbout.licensesURLString))
		return credits
	}

	func bodyParagraphStyle() -> NSMutableParagraphStyle {
		let paragraphStyle = NSMutableParagraphStyle()
		paragraphStyle.alignment = .left
		paragraphStyle.paragraphSpacing = 4
		return paragraphStyle
	}

	func textLine(_ text: String, color: NSColor = NSColor.labelColor) -> NSAttributedString {
		let attributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: bodyParagraphStyle(),
			.foregroundColor: color,
			.font: Self.creditsFont
		]
		return NSAttributedString(string: text + "\n", attributes: attributes)
	}

	func headingLine(_ text: String) -> NSAttributedString {
		let attributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: bodyParagraphStyle(),
			.foregroundColor: NSColor.secondaryLabelColor,
			.font: Self.creditsBoldFont
		]
		return NSAttributedString(string: text + "\n", attributes: attributes)
	}

	func quoteLine(_ text: String) -> NSAttributedString {
		let italicFont: NSFont = NSFontManager.shared.convert(Self.creditsFont, toHaveTrait: .italicFontMask)
		let attributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: bodyParagraphStyle(),
			.foregroundColor: NSColor.labelColor,
			.font: italicFont
		]
		return NSAttributedString(string: text + "\n", attributes: attributes)
	}

	func linkLine(_ title: String, urlString: String) -> NSAttributedString {
		let line = NSMutableAttributedString(attributedString: textLine(title))
		if let url = URL(string: urlString) {
			line.addAttribute(.link, value: url, range: NSRange(location: 0, length: (title as NSString).length))
		}
		return line
	}

	/// One credit: the label in the left column, then the link and its suffix in the right one.
	func creditRow(label: String, linkTitle: String, urlString: String, suffix: String) -> NSAttributedString {
		let paragraphStyle = bodyParagraphStyle()
		paragraphStyle.tabStops = [NSTextTab(textAlignment: .left, location: Self.creditColumnLocation)]
		paragraphStyle.headIndent = Self.creditColumnLocation

		let labelAttributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: paragraphStyle,
			.foregroundColor: NSColor.secondaryLabelColor,
			.font: Self.creditsFont
		]
		let valueAttributes: [NSAttributedString.Key: Any] = [
			.paragraphStyle: paragraphStyle,
			.foregroundColor: NSColor.labelColor,
			.font: Self.creditsFont
		]

		let row = NSMutableAttributedString(string: label + "\t", attributes: labelAttributes)
		let link = NSMutableAttributedString(string: linkTitle, attributes: valueAttributes)
		if let url = URL(string: urlString) {
			link.addAttribute(.link, value: url, range: NSRange(location: 0, length: link.length))
		}
		row.append(link)
		row.append(NSAttributedString(string: suffix + "\n", attributes: valueAttributes))
		return row
	}
}
