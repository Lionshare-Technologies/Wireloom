//
//  ClusteringConfiguration.swift
//  StoryKit
//

import Foundation

/// Every tunable value of the clustering engine.
///
/// The defaults were chosen against the bundled headline fixtures (see the
/// tests) and are a starting point, not a measured optimum for real feeds.
public struct ClusteringConfiguration: Sendable, Hashable {

	/// Two articles are only compared when their dates are at most this far apart.
	public var window: TimeInterval

	/// A new article joins the most similar story when its best similarity to
	/// any eligible member of that story is at least this (single linkage).
	public var joinThreshold: Double

	/// Two stories merge when the mean similarity over all eligible pairs of
	/// their members is at least this (average linkage).
	public var mergeThreshold: Double

	/// Weight of embedding cosine similarity, from 0 to 1. The rest of the
	/// weight goes to named-entity overlap.
	public var embeddingWeight: Double

	public init(window: TimeInterval = 72 * 60 * 60, joinThreshold: Double = 0.25, mergeThreshold: Double = 0.20, embeddingWeight: Double = 0.9) {
		self.window = window
		self.joinThreshold = joinThreshold
		self.mergeThreshold = mergeThreshold
		self.embeddingWeight = embeddingWeight
	}

	public static let standard = ClusteringConfiguration()

	var clampedEmbeddingWeight: Double {
		min(1, max(0, embeddingWeight))
	}
}
