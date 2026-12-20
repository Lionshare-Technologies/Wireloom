//
//  ClusteringConfiguration.swift
//  StoryKit
//

import Foundation

/// Every tunable value of the clustering engine.
///
/// The defaults were tuned against the bundled headline fixtures (see
/// `Technotes/StoryLinking.md`), for the TF-IDF embedder and the heuristic
/// entity extractor. They are a measured starting point, not an optimum for
/// real feeds.
public struct ClusteringConfiguration: Sendable, Hashable {

	/// Two articles are only compared when their dates are at most this far apart.
	public var window: TimeInterval

	/// A new article joins the most similar story when its best similarity to
	/// any eligible member of that story is at least this (single linkage),
	/// and its average similarity to the story's eligible members is at least
	/// `minimumAverageJoinSimilarity`.
	public var joinThreshold: Double

	/// Two stories merge when the mean similarity over all eligible pairs of
	/// their members is at least this (average linkage).
	public var mergeThreshold: Double

	/// Weight of embedding cosine similarity, from 0 to 1. The rest of the
	/// weight goes to named-entity overlap.
	public var embeddingWeight: Double

	/// Guards against chaining: an article that matches one member of a story
	/// well but the rest of it poorly does not join it.
	public var minimumAverageJoinSimilarity: Double

	/// Added to a pair's similarity, times the rarity (0 to 1) of the rarest
	/// name the two share. A name almost no other article mentions is strong
	/// evidence of the same event.
	public var rareEntityBonus: Double

	/// Similarity is kept in full for articles up to this far apart, then
	/// scaled down linearly to `similarityFactorAfterDecay` at
	/// `timeDecayEnd`, and kept there. Later articles about the same subject
	/// are more often about a new event.
	public var timeDecayStart: TimeInterval
	public var timeDecayEnd: TimeInterval
	public var similarityFactorAfterDecay: Double

	/// Scales the similarity of any pair with a digest article (a morning
	/// briefing, "What we're watching today", "Monday's top stories"), which
	/// mentions several events in passing.
	public var digestFactor: Double

	public init(window: TimeInterval = 72 * 60 * 60, joinThreshold: Double = 0.23, mergeThreshold: Double = 0.14, embeddingWeight: Double = 0.9, minimumAverageJoinSimilarity: Double = 0.08, rareEntityBonus: Double = 0.05, timeDecayStart: TimeInterval = 12 * 60 * 60, timeDecayEnd: TimeInterval = 72 * 60 * 60, similarityFactorAfterDecay: Double = 0.3, digestFactor: Double = 0.35) {
		self.window = window
		self.joinThreshold = joinThreshold
		self.mergeThreshold = mergeThreshold
		self.embeddingWeight = embeddingWeight
		self.minimumAverageJoinSimilarity = minimumAverageJoinSimilarity
		self.rareEntityBonus = rareEntityBonus
		self.timeDecayStart = timeDecayStart
		self.timeDecayEnd = timeDecayEnd
		self.similarityFactorAfterDecay = similarityFactorAfterDecay
		self.digestFactor = digestFactor
	}

	public static let standard = ClusteringConfiguration()

	var clampedEmbeddingWeight: Double {
		min(1, max(0, embeddingWeight))
	}

	/// The factor, from 0 to 1, that scales the similarity of two articles
	/// `interval` apart.
	func timeFactor(for interval: TimeInterval) -> Double {
		let gap = abs(interval)
		let floor = min(1, max(0, similarityFactorAfterDecay))
		guard gap > timeDecayStart else {
			return 1
		}
		guard timeDecayEnd > timeDecayStart, gap < timeDecayEnd else {
			return floor
		}
		let progress = (gap - timeDecayStart) / (timeDecayEnd - timeDecayStart)
		return 1 - (1 - floor) * progress
	}
}
