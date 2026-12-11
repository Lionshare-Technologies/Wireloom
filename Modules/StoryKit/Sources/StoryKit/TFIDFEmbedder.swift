//
//  TFIDFEmbedder.swift
//  StoryKit
//

import Foundation

/// A pure-Swift TF-IDF model fitted to the documents currently in the corpus.
///
/// `vector` returns term counts (title terms count twice). `comparableVector`
/// weights each term by `(1 + ln(count)) * idf` and scales to unit length,
/// with `idf = ln((1 + documents) / (1 + documentsWithTerm)) + 1`.
public struct TFIDFEmbedder: TextEmbedder {

	public let identifier = "tfidf-1"

	public private(set) var documentCount = 0
	private var frequencies = [String: Int]()

	/// Title terms are counted this many times, since headlines carry most of
	/// the signal in a short RSS excerpt.
	private static let titleRepeatCount = 2

	public init() {}

	public func vector(title: String, leadText: String, language: String?) -> TextVector? {
		var counts = [String: Double]()
		let titleTerms = TextTokenizer.terms(in: title)
		for _ in 0..<Self.titleRepeatCount {
			for term in titleTerms {
				counts[term, default: 0] += 1
			}
		}
		for term in TextTokenizer.terms(in: leadText) {
			counts[term, default: 0] += 1
		}
		guard !counts.isEmpty else {
			return nil
		}
		return .sparse(SparseVector(weights: counts))
	}

	public mutating func addToCorpus(_ vector: TextVector) {
		guard case .sparse(let sparse) = vector else {
			return
		}
		documentCount += 1
		for term in sparse.terms {
			frequencies[term, default: 0] += 1
		}
	}

	public mutating func removeFromCorpus(_ vector: TextVector) {
		guard case .sparse(let sparse) = vector else {
			return
		}
		documentCount = max(0, documentCount - 1)
		for term in sparse.terms {
			let frequency = (frequencies[term] ?? 0) - 1
			frequencies[term] = frequency > 0 ? frequency : nil
		}
	}

	public func comparableVector(for vector: TextVector) -> TextVector {
		guard case .sparse(let sparse) = vector else {
			return vector.normalized()
		}
		var weights = [Double]()
		weights.reserveCapacity(sparse.terms.count)
		for (term, count) in zip(sparse.terms, sparse.weights) {
			let termFrequency = count > 0 ? 1 + log(count) : 0
			weights.append(termFrequency * inverseDocumentFrequency(of: term))
		}
		return TextVector.sparse(SparseVector(sortedTerms: sparse.terms, weights: weights)).normalized()
	}

	/// The number of corpus documents containing `term`.
	public func documentFrequency(of term: String) -> Int {
		frequencies[term] ?? 0
	}

	func inverseDocumentFrequency(of term: String) -> Double {
		let documents = Double(documentCount)
		let documentsWithTerm = Double(documentFrequency(of: term))
		return log((1 + documents) / (1 + documentsWithTerm)) + 1
	}
}
