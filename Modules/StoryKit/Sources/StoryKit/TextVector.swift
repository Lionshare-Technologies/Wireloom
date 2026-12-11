//
//  TextVector.swift
//  StoryKit
//

import Foundation

/// A vector produced by a `TextEmbedder`: sparse (term to weight, as TF-IDF
/// produces) or dense (a fixed-length array, as sentence embeddings produce).
///
/// Codable, so vectors can be stored and reused after relaunch. A stored
/// vector is only comparable with vectors from the same embedder identifier.
public enum TextVector: Sendable, Hashable, Codable {
	case sparse(SparseVector)
	case dense([Double])

	/// Cosine similarity. Vectors of different kinds or dimensions, and zero
	/// vectors, have similarity 0.
	public func cosineSimilarity(to other: TextVector) -> Double {
		let dot = dotProduct(with: other)
		let norms = norm * other.norm
		guard norms > 0 else {
			return 0
		}
		return dot / norms
	}

	/// The same vector scaled to unit length (unchanged if it is a zero vector).
	public func normalized() -> TextVector {
		let length = norm
		guard length > 0 else {
			return self
		}
		switch self {
		case .sparse(let vector):
			return .sparse(SparseVector(sortedTerms: vector.terms, weights: vector.weights.map { $0 / length }))
		case .dense(let values):
			return .dense(values.map { $0 / length })
		}
	}

	public var norm: Double {
		switch self {
		case .sparse(let vector):
			return Self.squareRootOfSumOfSquares(vector.weights)
		case .dense(let values):
			return Self.squareRootOfSumOfSquares(values)
		}
	}

	public func dotProduct(with other: TextVector) -> Double {
		switch (self, other) {
		case (.sparse(let lhs), .sparse(let rhs)):
			return lhs.dotProduct(with: rhs)
		case (.dense(let lhs), .dense(let rhs)):
			guard lhs.count == rhs.count else {
				return 0
			}
			var sum = 0.0
			for index in lhs.indices {
				sum += lhs[index] * rhs[index]
			}
			return sum
		default:
			return 0
		}
	}
}

/// Terms in ascending order with one weight each. Sorted storage keeps every
/// sum in the same order, so results are identical from run to run.
public struct SparseVector: Sendable, Hashable, Codable {

	public let terms: [String]
	public let weights: [Double]

	public init(weights weightsByTerm: [String: Double]) {
		let sortedTerms = weightsByTerm.keys.sorted()
		self.terms = sortedTerms
		self.weights = sortedTerms.map { weightsByTerm[$0] ?? 0 }
	}

	/// `sortedTerms` must be ascending and unique, with one weight per term.
	init(sortedTerms: [String], weights: [Double]) {
		precondition(sortedTerms.count == weights.count)
		self.terms = sortedTerms
		self.weights = weights
	}

	public var isEmpty: Bool {
		terms.isEmpty
	}

	public func dotProduct(with other: SparseVector) -> Double {
		var sum = 0.0
		var lhsIndex = 0
		var rhsIndex = 0
		while lhsIndex < terms.count && rhsIndex < other.terms.count {
			let lhsTerm = terms[lhsIndex]
			let rhsTerm = other.terms[rhsIndex]
			if lhsTerm == rhsTerm {
				sum += weights[lhsIndex] * other.weights[rhsIndex]
				lhsIndex += 1
				rhsIndex += 1
			} else if lhsTerm < rhsTerm {
				lhsIndex += 1
			} else {
				rhsIndex += 1
			}
		}
		return sum
	}
}

private extension TextVector {

	static func squareRootOfSumOfSquares(_ values: [Double]) -> Double {
		var sum = 0.0
		for value in values {
			sum += value * value
		}
		return sum.squareRoot()
	}
}
