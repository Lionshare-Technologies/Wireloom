//
//  NaturalLanguageEntityExtractor.swift
//  Wireloom
//
//  Names for Words and Names (Technotes/CoverageGapsDesign.md 9.2): people,
//  places and organisations from NaturalLanguage's name tagger where it
//  supports the language, otherwise StoryKit's heuristic extractor.
//  Entities are single words normalized as StoryKit counts them.
//

import Foundation
import NaturalLanguage
import StoryKit

struct NaturalLanguageEntityExtractor: EntityExtractor {

	func entities(title: String, leadText: String, language: String?) -> Set<String> {
		guard let language, Self.supportsNames(language: language) else {
			return HeuristicEntityExtractor().entities(title: title, leadText: leadText, language: language)
		}
		var found = Self.names(in: title, language: language)
		found.formUnion(Self.names(in: leadText, language: language))
		return found
	}

	static func supportsNames(language: String) -> Bool {
		let schemes = NLTagger.availableTagSchemes(for: .word, language: NLLanguage(rawValue: language))
		return schemes.contains(.nameType)
	}

	static func names(in text: String, language: String) -> Set<String> {
		guard !text.isEmpty else {
			return []
		}
		let tagger = NLTagger(tagSchemes: [.nameType])
		tagger.string = text
		tagger.setLanguage(NLLanguage(rawValue: language), range: text.startIndex..<text.endIndex)
		let nameTags: Set<NLTag> = [.personalName, .placeName, .organizationName]
		var found = Set<String>()
		let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace, .omitOther]
		tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: options) { tag, range in
			if let tag, nameTags.contains(tag), let term = StoryTextNormalizer.term(for: String(text[range])) {
				found.insert(term)
			}
			return true
		}
		return found
	}
}
