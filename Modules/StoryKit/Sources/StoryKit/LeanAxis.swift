//
//  LeanAxis.swift
//  StoryKit
//

import Foundation

/// Which side of an axis a position belongs to. Coverage gap rules work on sides,
/// so an axis whose positions have no side never produces coverage gaps.
public enum LeanSide: String, Sendable, Hashable, Codable, CaseIterable {
	case left
	case center
	case right
}

/// One position on a lean axis, such as Lean Left.
///
/// `id` is what gets stored. `name` is an English fallback; the app should
/// localize built-in positions by `id`.
public struct LeanPosition: Sendable, Hashable, Codable, Identifiable {

	public let id: String
	public let name: String
	public let side: LeanSide?

	public init(id: String, name: String, side: LeanSide?) {
		self.id = id
		self.name = name
		self.side = side
	}
}

/// An ordered scale of positions. Labels are stored as an axis ID plus a
/// position ID (see `LeanLabel`), so custom axes can be added later without
/// changing what is stored.
public struct LeanAxis: Sendable, Hashable, Codable, Identifiable {

	public let id: String
	public let name: String
	/// Ordered from one end of the axis to the other.
	public let positions: [LeanPosition]

	public init(id: String, name: String, positions: [LeanPosition]) {
		self.id = id
		self.name = name
		self.positions = positions
	}

	public func position(withID positionID: String) -> LeanPosition? {
		positions.first { $0.id == positionID }
	}

	public func index(ofPositionWithID positionID: String) -> Int? {
		positions.firstIndex { $0.id == positionID }
	}

	public func contains(_ label: LeanLabel) -> Bool {
		label.axisID == id && position(withID: label.positionID) != nil
	}
}

// MARK: - Built-in Axes

public extension LeanPosition {

	static let left = LeanPosition(id: "left", name: "Left", side: .left)
	static let leanLeft = LeanPosition(id: "lean-left", name: "Lean Left", side: .left)
	static let center = LeanPosition(id: "center", name: "Center", side: .center)
	static let leanRight = LeanPosition(id: "lean-right", name: "Lean Right", side: .right)
	static let right = LeanPosition(id: "right", name: "Right", side: .right)
}

public extension LeanAxis {

	static let political5ID = "political-5"

	/// The built-in five-point political axis: Left, Lean Left, Center, Lean Right, Right.
	static let political5 = LeanAxis(
		id: political5ID,
		name: "Political",
		positions: [.left, .leanLeft, .center, .leanRight, .right]
	)

	static let builtInAxes: [LeanAxis] = [political5]

	static func builtInAxis(withID axisID: String) -> LeanAxis? {
		builtInAxes.first { $0.id == axisID }
	}
}
