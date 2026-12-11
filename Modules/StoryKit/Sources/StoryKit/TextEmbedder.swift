//
//  TextEmbedder.swift
//  StoryKit
//

import Foundation

/// Turns an article's text into a vector the clustering engine can compare.
///
/// The protocol fits two kinds of model:
///
/// - A corpus-fitted model, such as TF-IDF, whose weighting depends on the
///   documents currently being clustered. `vector(title:leadText:language:)`
///   returns raw features (term counts); the engine reports each document
///   entering and leaving the corpus; `comparableVector(for:)` applies the
///   current corpus weighting.
/// - A fixed model, such as a sentence embedding, which ignores the corpus
///   calls and returns its vectors unchanged from `comparableVector(for:)`.
///
/// The engine compares comparable vectors with cosine similarity.
public protocol TextEmbedder: Sendable {

	/// Names the model and its version. Stored vectors are only reused when
	/// this matches, so change it whenever the output of `vector` changes.
	var identifier: String { get }

	/// Raw vector for one article, or nil when the text has nothing to embed.
	/// Must be deterministic: the same input always gives the same vector.
	func vector(title: String, leadText: String, language: String?) -> TextVector?

	/// A document's raw vector entered the corpus.
	mutating func addToCorpus(_ vector: TextVector)

	/// A document's raw vector left the corpus.
	mutating func removeFromCorpus(_ vector: TextVector)

	/// The vector to compare, given the corpus as it is now.
	func comparableVector(for vector: TextVector) -> TextVector
}
