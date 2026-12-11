//
//  EntityExtractor.swift
//  StoryKit
//

import Foundation

/// Finds named entities (people, places, organisations) in an article.
///
/// The app can supply a better extractor (for example one built on
/// NaturalLanguage) behind this protocol.
public protocol EntityExtractor: Sendable {

	/// Normalized entity strings (lowercased). Must be deterministic.
	func entities(title: String, leadText: String, language: String?) -> Set<String>
}

/// A Foundation-only heuristic: capitalized words that do not start a
/// sentence, words at the start of a sentence when the next word is also
/// capitalized (as in "Elena Varga said"), and acronyms such as "ECB".
///
/// Entities are single words, so "Elena Varga" and "Varga" overlap. It works
/// for languages that capitalize names, and finds little in others.
public struct HeuristicEntityExtractor: EntityExtractor {

	public init() {}

	public func entities(title: String, leadText: String, language: String?) -> Set<String> {
		var entities = entitiesInText(title)
		entities.formUnion(entitiesInText(leadText))
		return entities
	}
}

private extension HeuristicEntityExtractor {

	func entitiesInText(_ text: String) -> Set<String> {
		let words = TextTokenizer.words(in: text)
		var entities = Set<String>()

		for (index, word) in words.enumerated() {
			let normalized = TextTokenizer.normalize(word.text)
			guard normalized.count >= 2, !TextTokenizer.isStopword(normalized) else {
				continue
			}
			guard let first = word.text.first, first.isLetter else {
				continue
			}
			if isAcronym(word.text) {
				entities.insert(normalized)
				continue
			}
			guard first.isUppercase else {
				continue
			}
			if word.startsSentence {
				let nextIndex = index + 1
				guard nextIndex < words.count else {
					continue
				}
				let next = words[nextIndex]
				if let nextFirst = next.text.first, nextFirst.isUppercase, !next.startsSentence {
					entities.insert(TextTokenizer.stem(normalized))
				}
				continue
			}
			entities.insert(TextTokenizer.stem(normalized))
		}

		return entities
	}

	func isAcronym(_ word: String) -> Bool {
		let letters = word.filter(\.isLetter)
		return letters.count >= 2 && letters.allSatisfy(\.isUppercase)
	}
}
