//
//  LeanScalePosition.swift
//  Wireloom
//
//  The five positions of the built-in political axis as the interface sees
//  them: their order, names, sides and colours. The colours are defined here
//  once, for both apps and for the article view's CSS.
//

import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Left, center or right. Left pools Left and Lean Left; right pools Lean Right and Right.
enum CoverageSide: String, CaseIterable, Sendable, Hashable {
	case left
	case center
	case right

	/// "Left", "Center" or "Right".
	var name: String {
		switch self {
		case .left:
			NSLocalizedString("Left", comment: "Lean position, and the left side of the coverage columns")
		case .center:
			NSLocalizedString("Center", comment: "Lean position, and the center coverage column")
		case .right:
			NSLocalizedString("Right", comment: "Lean position, and the right side of the coverage columns")
		}
	}
}

/// A position on the built-in five-point political axis, in order from Left
/// to Right. The raw value is the position ID that StoryKit stores.
enum LeanScalePosition: String, CaseIterable, Sendable, Hashable {
	case left
	case leanLeft = "lean-left"
	case center
	case leanRight = "lean-right"
	case right

	/// The ID of the axis these positions are on (StoryKit's `LeanAxis.political5ID`).
	static let axisID = "political-5"

	init?(positionID: String) {
		self.init(rawValue: positionID)
	}

	var positionID: String {
		rawValue
	}

	/// The position's place in Left-to-Right order, from 0.
	var index: Int {
		switch self {
		case .left:
			0
		case .leanLeft:
			1
		case .center:
			2
		case .leanRight:
			3
		case .right:
			4
		}
	}

	var side: CoverageSide {
		switch self {
		case .left, .leanLeft:
			.left
		case .center:
			.center
		case .leanRight, .right:
			.right
		}
	}

	var name: String {
		switch self {
		case .left:
			CoverageSide.left.name
		case .leanLeft:
			NSLocalizedString("Lean Left", comment: "Lean position")
		case .center:
			CoverageSide.center.name
		case .leanRight:
			NSLocalizedString("Lean Right", comment: "Lean position")
		case .right:
			CoverageSide.right.name
		}
	}

	/// The approved colour for light backgrounds, as "#RRGGBB".
	var lightHex: String {
		switch self {
		case .left:
			"#1F4E9E"
		case .leanLeft:
			"#7FA3DB"
		case .center:
			"#A39F94"
		case .leanRight:
			"#E9A66B"
		case .right:
			"#B9560F"
		}
	}

	/// The approved colour for dark backgrounds, as "#RRGGBB".
	var darkHex: String {
		switch self {
		case .left:
			"#4F86E8"
		case .leanLeft:
			"#9DBDF0"
		case .center:
			"#B5B1A6"
		case .leanRight:
			"#F2B77E"
		case .right:
			"#E0762A"
		}
	}

	/// The name used for this position in CSS classes and variables, such as "lean-left".
	var cssName: String {
		rawValue
	}
}

/// Red, green and blue from 0 to 1.
struct LeanColorComponents: Sendable, Hashable {
	let red: Double
	let green: Double
	let blue: Double

	/// Parses "#RRGGBB" or "RRGGBB". Nil for anything else.
	init?(hex: String) {
		var digits = Substring(hex)
		if digits.hasPrefix("#") {
			digits = digits.dropFirst()
		}
		guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
			return nil
		}
		self.red = Double((value >> 16) & 0xFF) / 255.0
		self.green = Double((value >> 8) & 0xFF) / 255.0
		self.blue = Double(value & 0xFF) / 255.0
	}
}

extension LeanScalePosition {

	/// The position's colour, which follows light and dark mode.
	var color: RSColor {
		let lightComponents = LeanColorComponents(hex: lightHex)
		let darkComponents = LeanColorComponents(hex: darkHex)
		#if os(macOS)
		return NSColor(name: nil) { appearance in
			let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
			return Self.platformColor(isDark ? darkComponents : lightComponents)
		}
		#else
		return UIColor { traitCollection in
			let isDark = traitCollection.userInterfaceStyle == .dark
			return Self.platformColor(isDark ? darkComponents : lightComponents)
		}
		#endif
	}

	private static func platformColor(_ components: LeanColorComponents?) -> RSColor {
		guard let components else {
			return RSColor.gray
		}
		#if os(macOS)
		return NSColor(srgbRed: components.red, green: components.green, blue: components.blue, alpha: 1.0)
		#else
		return UIColor(red: components.red, green: components.green, blue: components.blue, alpha: 1.0)
		#endif
	}
}
