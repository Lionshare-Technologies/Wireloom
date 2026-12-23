//
//  MemberFeatures.swift
//  StoryKit
//

import Foundation

/// What the engine derives from an article's text. Storing it avoids
/// recomputing it after relaunch; it is reused only when `embedderIdentifier`
/// matches the clusterer's `featuresIdentifier` (the embedder in use and
/// StoryKit's text preparation).
public struct MemberFeatures: Sendable, Hashable, Codable {

	public let embedderIdentifier: String
	/// Raw vector from `TextEmbedder.vector`, or nil when the text had nothing to embed.
	public let vector: TextVector?
	/// Sorted, normalized entities.
	public let entities: [String]

	public init(embedderIdentifier: String, vector: TextVector?, entities: [String]) {
		self.embedderIdentifier = embedderIdentifier
		self.vector = vector
		self.entities = entities.sorted()
	}
}
