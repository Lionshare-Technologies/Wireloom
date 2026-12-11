//
//  TextProcessingTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

@Suite struct TextTokenizerTests {

	@Test func wordsKeepDecimalAndThousandsSeparators() {
		let words = TextTokenizer.words(in: "Magnitude 6.8 quake. Cuts 4,000 jobs")
		#expect(words.map(\.text) == ["Magnitude", "6.8", "quake", "Cuts", "4,000", "jobs"])
		#expect(words.map(\.startsSentence) == [true, false, false, true, false, false])
	}

	@Test func punctuationAfterANumberEndsTheWord() {
		let words = TextTokenizer.words(in: "Prices rose 6. Then fell")
		#expect(words.map(\.text) == ["Prices", "rose", "6", "Then", "fell"])
		#expect(words[3].startsSentence)
	}

	@Test func apostrophesSplitWords() {
		#expect(TextTokenizer.words(in: "Turkey's quake").map(\.text) == ["Turkey", "s", "quake"])
	}

	@Test func termsDropStopwordsAndShortWordsAndStemPlurals() {
		#expect(TextTokenizer.terms(in: "The ECB cuts rates by 0.25 percent") == ["ecb", "cut", "rate", "0.25", "percent"])
		// The stemmer is crude: "Orbis" loses its "s" too, consistently everywhere.
		#expect(TextTokenizer.terms(in: "Orbis cut 4,000 jobs") == ["orbi", "cut", "4000", "job"])
		#expect(TextTokenizer.terms(in: "a I of the said Monday").isEmpty)
	}

	@Test func stemmer() {
		#expect(TextTokenizer.stem("talks") == "talk")
		#expect(TextTokenizer.stem("class") == "class")
		#expect(TextTokenizer.stem("bus") == "bus")
		#expect(TextTokenizer.stem("1990s") == "1990s")
		#expect(TextTokenizer.stem("rate") == "rate")
	}

	@Test func nonLatinLettersAreWordCharacters() {
		#expect(TextTokenizer.terms(in: "Élections au Portugal") == ["élection", "portugal"])
	}
}

@Suite struct HeuristicEntityExtractorTests {

	let extractor = HeuristicEntityExtractor()

	@Test func findsNamesAcronymsAndSentenceStartNames() {
		let entities = extractor.entities(
			title: "Prime Minister Elena Varga visits flood-hit towns",
			leadText: "The ECB said Christine Lagarde agreed.",
			language: "en"
		)
		#expect(entities == ["prime", "minister", "elena", "varga", "ecb", "christine", "lagarde"])
	}

	@Test func ignoresSingleCapitalizedWordAtSentenceStart() {
		#expect(extractor.entities(title: "Orbis unveils a phone", leadText: "Analysts were impressed.", language: "en").isEmpty)
	}

	@Test func possessivesAndPluralsAreNormalized() {
		let entities = extractor.entities(title: "", leadText: "Shares in Turkey's Malatya province fell, said the Democrats.", language: "en")
		#expect(entities == ["turkey", "malatya", "democrat"])
	}

	@Test func emptyText() {
		#expect(extractor.entities(title: "", leadText: "", language: nil).isEmpty)
	}
}
