//
//  AppleSentenceEmbedder.swift
//  Wireloom
//
//  NaturalLanguage sentence embeddings behind StoryKit's TextEmbedder, with
//  TF-IDF for languages that have no sentence model. On device only: the
//  built-in sentence models need no download.
//

import Foundation
import NaturalLanguage
import StoryKit

/// A fixed (not corpus-fitted) dense embedder for languages NaturalLanguage
/// has a sentence model for, falling back to StoryKit's TF-IDF otherwise.
///
/// Not the default. StoryKit's thresholds were tuned for TF-IDF, whose
/// cosine for unrelated headlines is close to 0; sentence embeddings give
/// unrelated news text a much higher cosine, so the thresholds in
/// `ClusteringConfiguration.sentenceEmbedding` would need measuring against
/// the fixtures on a Mac before this could be the default. Articles that fall
/// back to TF-IDF have sparse vectors, whose cosine with dense ones is 0, so
/// they only join stories through entity overlap.
struct AppleSentenceEmbedder: TextEmbedder {

	let identifier = "nl-sentence-1+tfidf-1"

	private var fallback = TFIDFEmbedder()
	private let models = SentenceEmbeddingModels()

	func vector(title: String, leadText: String, language: String?) -> TextVector? {
		let text = leadText.isEmpty ? title : "\(title). \(leadText)"
		if let values = models.vector(for: text, language: language), !values.isEmpty {
			return .dense(values)
		}
		return fallback.vector(title: title, leadText: leadText, language: language)
	}

	mutating func addToCorpus(_ vector: TextVector) {
		// TF-IDF ignores dense vectors.
		fallback.addToCorpus(vector)
	}

	mutating func removeFromCorpus(_ vector: TextVector) {
		fallback.removeFromCorpus(vector)
	}

	func comparableVector(for vector: TextVector) -> TextVector {
		// TF-IDF weights sparse vectors and scales dense ones to unit length.
		fallback.comparableVector(for: vector)
	}
}

extension ClusteringConfiguration {

	/// Untuned starting point for `AppleSentenceEmbedder`, not measured
	/// against the fixtures. Higher thresholds than the TF-IDF defaults,
	/// because in a sentence embedding even unrelated texts have a cosine well
	/// above 0, and more weight on shared names, which are precise.
	static let sentenceEmbedding = ClusteringConfiguration(joinThreshold: 0.65, mergeThreshold: 0.6, embeddingWeight: 0.8)
}

/// Loads each language's sentence model once and serializes calls into it.
/// NLEmbedding is not documented as thread-safe.
private final class SentenceEmbeddingModels: @unchecked Sendable {

	private let lock = NSLock()
	private var modelsByLanguage = [String: NLEmbedding]()
	private var languagesWithoutModel = Set<String>()

	/// The sentence vector for `text`, or nil when there is no model for its
	/// language. An unknown language is detected from the text.
	func vector(for text: String, language: String?) -> [Double]? {
		guard let languageCode = language ?? dominantLanguage(of: text) else {
			return nil
		}
		return lock.withLock {
			guard let embedding = model(for: languageCode) else {
				return nil
			}
			return embedding.vector(for: text)
		}
	}

	/// Call with the lock held.
	private func model(for languageCode: String) -> NLEmbedding? {
		if let model = modelsByLanguage[languageCode] {
			return model
		}
		guard !languagesWithoutModel.contains(languageCode) else {
			return nil
		}
		guard let model = NLEmbedding.sentenceEmbedding(for: NLLanguage(rawValue: languageCode)) else {
			languagesWithoutModel.insert(languageCode)
			return nil
		}
		modelsByLanguage[languageCode] = model
		return model
	}

	private func dominantLanguage(of text: String) -> String? {
		guard let language = NLLanguageRecognizer.dominantLanguage(for: text), language != .undetermined else {
			return nil
		}
		return language.rawValue
	}
}

/// Which embedder the story pipeline uses. TF-IDF unless the hidden default
/// `StoryEmbedder` is set to `sentence`. Changing it is safe: stored features
/// from the other embedder are recomputed on the next launch.
enum StoryEmbedderChoice: String {
	case tfidf
	case sentence

	static let userDefaultsKey = "StoryEmbedder"

	static var current: StoryEmbedderChoice {
		UserDefaults.standard.string(forKey: userDefaultsKey).flatMap(StoryEmbedderChoice.init(rawValue:)) ?? .tfidf
	}

	var configuration: ClusteringConfiguration {
		switch self {
		case .tfidf:
			return .standard
		case .sentence:
			return .sentenceEmbedding
		}
	}

	func makeEmbedder() -> any TextEmbedder {
		switch self {
		case .tfidf:
			return TFIDFEmbedder()
		case .sentence:
			return AppleSentenceEmbedder()
		}
	}
}
