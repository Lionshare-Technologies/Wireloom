//
//  LeanModelTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

@Suite struct LeanModelTests {

	@Test func political5AxisHasFivePositionsInOrder() {
		let axis = LeanAxis.political5
		#expect(axis.id == "political-5")
		#expect(axis.positions.map(\.id) == ["left", "lean-left", "center", "lean-right", "right"])
		#expect(axis.positions.map(\.name) == ["Left", "Lean Left", "Center", "Lean Right", "Right"])
		#expect(axis.positions.map(\.side) == [.left, .left, .center, .right, .right])
	}

	@Test func builtInAxisLookup() {
		#expect(LeanAxis.builtInAxis(withID: "political-5") == LeanAxis.political5)
		#expect(LeanAxis.builtInAxis(withID: "unknown") == nil)
		#expect(LeanAxis.builtInAxes == [LeanAxis.political5])
	}

	@Test func positionLookup() {
		let axis = LeanAxis.political5
		#expect(axis.position(withID: "lean-right") == LeanPosition.leanRight)
		#expect(axis.position(withID: "far-right") == nil)
		#expect(axis.index(ofPositionWithID: "center") == 2)
		#expect(axis.index(ofPositionWithID: "nope") == nil)
	}

	@Test func labelStoresAxisAndPositionIDs() throws {
		let label = LeanLabel(axis: .political5, position: .leanLeft)
		#expect(label.axisID == "political-5")
		#expect(label.positionID == "lean-left")
		#expect(label == LeanLabel(axisID: "political-5", positionID: "lean-left"))

		let data = try JSONEncoder().encode(label)
		let decoded = try JSONDecoder().decode(LeanLabel.self, from: data)
		#expect(decoded == label)
	}

	@Test func axisContainsOnlyItsOwnValidLabels() {
		let axis = LeanAxis.political5
		#expect(axis.contains(LeanLabel(axisID: "political-5", positionID: "right")))
		#expect(!axis.contains(LeanLabel(axisID: "political-5", positionID: "far-right")))
		#expect(!axis.contains(LeanLabel(axisID: "other-axis", positionID: "right")))
	}

	@Test func customAxisWorksWithoutChangingTheStorageFormat() {
		let axis = LeanAxis(
			id: "economic-3",
			name: "Economic",
			positions: [
				LeanPosition(id: "market", name: "Market", side: .right),
				LeanPosition(id: "mixed", name: "Mixed", side: .center),
				LeanPosition(id: "state", name: "State", side: .left)
			]
		)
		let label = LeanLabel(axisID: "economic-3", positionID: "state")
		#expect(axis.contains(label))
		#expect(axis.position(withID: label.positionID)?.side == .left)
		#expect(!LeanAxis.political5.contains(label))
	}
}
