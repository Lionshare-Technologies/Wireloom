//
//  CoverageDistribution.swift
//  StoryKit
//

import Foundation

/// The number of sources covering a story at each position on one lean axis,
/// plus the number of sources with no label on that axis.
public struct CoverageDistribution: Sendable, Hashable {

	public let axisID: String
	/// Count per position ID. Every position on the axis is present, with 0 where no source has it.
	public let countsByPositionID: [String: Int]
	/// Count per side, for positions that have a side. Every side is present.
	public let countsBySide: [LeanSide: Int]
	/// Sources with no label, a label on another axis, or a position the axis does not have.
	public let unlabelledCount: Int

	/// `sourceLabels` has one entry per source (not per article).
	public init(axis: LeanAxis, sourceLabels: [LeanLabel?]) {
		var countsByPositionID = [String: Int]()
		for position in axis.positions {
			countsByPositionID[position.id] = 0
		}
		var countsBySide = [LeanSide: Int]()
		for side in LeanSide.allCases {
			countsBySide[side] = 0
		}
		var unlabelledCount = 0

		for label in sourceLabels {
			guard let label, label.axisID == axis.id, let position = axis.position(withID: label.positionID) else {
				unlabelledCount += 1
				continue
			}
			countsByPositionID[position.id, default: 0] += 1
			if let side = position.side {
				countsBySide[side, default: 0] += 1
			}
		}

		self.axisID = axis.id
		self.countsByPositionID = countsByPositionID
		self.countsBySide = countsBySide
		self.unlabelledCount = unlabelledCount
	}

	public func count(forPositionID positionID: String) -> Int {
		countsByPositionID[positionID] ?? 0
	}

	public func count(for side: LeanSide) -> Int {
		countsBySide[side] ?? 0
	}

	public var labelledCount: Int {
		countsByPositionID.values.reduce(0, +)
	}

	public var totalCount: Int {
		labelledCount + unlabelledCount
	}
}
