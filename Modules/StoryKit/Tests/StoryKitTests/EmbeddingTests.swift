//
//  EmbeddingTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

private func isClose(_ lhs: Double, _ rhs: Double) -> Bool {
	abs(lhs - rhs) < 1e-9
}

@Suite struct TextVectorTests {

	@Test func sparseVectorSortsTerms() {
		let vector = SparseVector(weights: ["b": 2, "a": 1, "c": 3])
		#expect(vector.terms == ["a", "b", "c"])
		#expect(vector.weights == [1, 2, 3])
		#expect(!vector.isEmpty)
		#expect(SparseVector(weights: [:]).isEmpty)
	}

	@Test func sparseDotProductUsesSharedTermsOnly() {
		let lhs = TextVector.sparse(SparseVector(weights: ["x": 1, "y": 2]))
		let rhs = TextVector.sparse(SparseVector(weights: ["y": 3, "z": 4]))
		#expect(isClose(lhs.dotProduct(with: rhs), 6))
	}

	@Test func cosineSimilarity() {
		let sparse = TextVector.sparse(SparseVector(weights: ["x": 1, "y": 2]))
		#expect(isClose(sparse.cosineSimilarity(to: sparse), 1))

		let disjoint = TextVector.sparse(SparseVector(weights: ["z": 5]))
		#expect(isClose(sparse.cosineSimilarity(to: disjoint), 0))

		#expect(isClose(TextVector.dense([1, 2]).cosineSimilarity(to: .dense([2, 4])), 1))
		#expect(isClose(TextVector.dense([1, 0]).cosineSimilarity(to: .dense([0, 1])), 0))
	}

	@Test func incomparableVectorsHaveZeroSimilarity() {
		let sparse = TextVector.sparse(SparseVector(weights: ["x": 1]))
		#expect(sparse.cosineSimilarity(to: .dense([1])) == 0)
		#expect(TextVector.dense([1, 2]).cosineSimilarity(to: .dense([1, 2, 3])) == 0)
		#expect(TextVector.dense([0, 0]).cosineSimilarity(to: .dense([1, 1])) == 0)
	}

	@Test func normalizedHasUnitLength() {
		#expect(isClose(TextVector.dense([3, 4]).normalized().norm, 1))
		#expect(isClose(TextVector.sparse(SparseVector(weights: ["a": 3, "b": 4])).normalized().norm, 1))
		#expect(TextVector.dense([0, 0]).normalized() == .dense([0, 0]))
	}

	@Test func vectorsRoundTripThroughCodable() throws {
		let vectors: [TextVector] = [.sparse(SparseVector(weights: ["a": 1.5, "b": 2])), .dense([0.25, -1])]
		let data = try JSONEncoder().encode(vectors)
		let decoded = try JSONDecoder().decode([TextVector].self, from: data)
		#expect(decoded == vectors)
	}
}

@Suite struct TFIDFEmbedderTests {

	@Test func vectorCountsTermsWithTitleCountedTwice() throws {
		let embedder = TFIDFEmbedder()
		let vector = try #require(embedder.vector(title: "Orbis cuts jobs", leadText: "Orbis Systems cuts staff", language: "en"))
		let expected = TextVector.sparse(SparseVector(weights: ["orbi": 3, "cut": 3, "job": 2, "system": 1, "staff": 1]))
		#expect(vector == expected)
	}

	@Test func vectorIsNilWhenNothingRemains() {
		#expect(TFIDFEmbedder().vector(title: "The", leadText: "and of a", language: "en") == nil)
	}

	@Test func corpusTracksDocumentFrequency() throws {
		var embedder = TFIDFEmbedder()
		let first = try #require(embedder.vector(title: "Rates rise", leadText: "", language: "en"))
		let second = try #require(embedder.vector(title: "Rates fall", leadText: "", language: "en"))
		let third = try #require(embedder.vector(title: "Lagarde speaks on rates", leadText: "", language: "en"))
		for vector in [first, second, third] {
			embedder.addToCorpus(vector)
		}
		#expect(embedder.documentCount == 3)
		#expect(embedder.documentFrequency(of: "rate") == 3)
		#expect(embedder.documentFrequency(of: "lagarde") == 1)
		#expect(isClose(embedder.inverseDocumentFrequency(of: "rate"), 1))
		#expect(isClose(embedder.inverseDocumentFrequency(of: "lagarde"), log(2) + 1))

		embedder.removeFromCorpus(third)
		#expect(embedder.documentCount == 2)
		#expect(embedder.documentFrequency(of: "rate") == 2)
		#expect(embedder.documentFrequency(of: "lagarde") == 0)
	}

	@Test func comparableVectorWeightsRareTermsHigher() throws {
		var embedder = TFIDFEmbedder()
		let vectors = [
			try #require(embedder.vector(title: "Rates rise", leadText: "", language: "en")),
			try #require(embedder.vector(title: "Rates fall", leadText: "", language: "en")),
			try #require(embedder.vector(title: "Lagarde rates", leadText: "", language: "en"))
		]
		for vector in vectors {
			embedder.addToCorpus(vector)
		}
		let comparable = embedder.comparableVector(for: vectors[2])
		#expect(isClose(comparable.norm, 1))
		guard case .sparse(let sparse) = comparable else {
			Issue.record("Expected a sparse vector")
			return
		}
		#expect(sparse.terms == ["lagarde", "rate"])
		#expect(sparse.weights[0] > sparse.weights[1])
	}

	@Test func sharedRareTermsMakeDocumentsSimilar() throws {
		var embedder = TFIDFEmbedder()
		let texts = [
			("Volcano erupts near Grindavik", "Lava fountains rose near Grindavik in Iceland."),
			("Grindavik volcano eruption sends lava skyward", "The eruption near Grindavik forced evacuations in Iceland."),
			("Central bank holds rates", "Policymakers kept borrowing costs unchanged.")
		]
		var vectors = [TextVector]()
		for (title, lead) in texts {
			let vector = try #require(embedder.vector(title: title, leadText: lead, language: "en"))
			vectors.append(vector)
			embedder.addToCorpus(vector)
		}
		let comparable = vectors.map { embedder.comparableVector(for: $0) }
		let related = comparable[0].cosineSimilarity(to: comparable[1])
		let unrelated = comparable[0].cosineSimilarity(to: comparable[2])
		#expect(related > 0.3)
		#expect(unrelated < 0.05)
	}

	@Test func denseVectorsPassThroughNormalized() {
		let embedder = TFIDFEmbedder()
		#expect(isClose(embedder.comparableVector(for: .dense([3, 4])).norm, 1))
	}
}
