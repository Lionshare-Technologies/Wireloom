//
//  LeanLabel.swift
//  StoryKit
//

import Foundation

/// A source's lean: an axis ID and a position ID on that axis.
///
/// This pair is the storage format. It stays valid when new axes are added,
/// and a label whose position no longer exists on its axis is treated as
/// unlabelled rather than as an error.
public struct LeanLabel: Sendable, Hashable, Codable {

	public let axisID: String
	public let positionID: String

	public init(axisID: String, positionID: String) {
		self.axisID = axisID
		self.positionID = positionID
	}

	public init(axis: LeanAxis, position: LeanPosition) {
		self.axisID = axis.id
		self.positionID = position.id
	}
}
