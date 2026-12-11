//
//  TextTokenizer.swift
//  StoryKit
//

import Foundation

/// Foundation-only word splitting shared by the TF-IDF embedder and the
/// heuristic entity extractor.
enum TextTokenizer {

	struct Word: Equatable {
		/// The word as written, with its original case.
		let text: String
		/// True when the word starts the text or follows `.`, `!`, `?` or `:`.
		let startsSentence: Bool
	}

	/// Splits text into runs of letters and digits. A `.` or `,` between two
	/// digits stays inside the word, so "6.8" and "4,000" are single words.
	static func words(in text: String) -> [Word] {
		let characters = Array(text)
		var words = [Word]()
		var current = [Character]()
		var nextWordStartsSentence = true

		for (index, character) in characters.enumerated() {
			if isWordCharacter(character) {
				current.append(character)
				continue
			}
			if character == "." || character == "," {
				let followedByDigit = index + 1 < characters.count && characters[index + 1].isNumber
				if let last = current.last, last.isNumber, followedByDigit {
					current.append(character)
					continue
				}
			}
			if !current.isEmpty {
				words.append(Word(text: String(current), startsSentence: nextWordStartsSentence))
				current.removeAll()
				nextWordStartsSentence = false
			}
			if sentenceEndings.contains(character) {
				nextWordStartsSentence = true
			}
		}
		if !current.isEmpty {
			words.append(Word(text: String(current), startsSentence: nextWordStartsSentence))
		}
		return words
	}

	/// Lowercased, stemmed words with stopwords and one-character words removed.
	static func terms(in text: String) -> [String] {
		var terms = [String]()
		for word in words(in: text) {
			let normalized = normalize(word.text)
			guard normalized.count >= 2, !stopwords.contains(normalized) else {
				continue
			}
			terms.append(stem(normalized))
		}
		return terms
	}

	/// Lowercases and removes digit-group commas.
	static func normalize(_ word: String) -> String {
		word.lowercased().filter { $0 != "," }
	}

	/// A deliberately light stemmer: drops a plural "s" from words longer
	/// than three characters, except after "s" or a digit.
	static func stem(_ word: String) -> String {
		let characters = Array(word)
		guard characters.count > 3, characters[characters.count - 1] == "s" else {
			return word
		}
		let previous = characters[characters.count - 2]
		guard previous != "s", !previous.isNumber else {
			return word
		}
		return String(characters.dropLast())
	}

	static func isStopword(_ normalizedWord: String) -> Bool {
		stopwords.contains(normalizedWord)
	}
}

private extension TextTokenizer {

	static let sentenceEndings: Set<Character> = [".", "!", "?", ":"]

	static func isWordCharacter(_ character: Character) -> Bool {
		character.isLetter || character.isNumber
	}

	/// Common English words plus a few French and Spanish ones, and words that
	/// appear in news copy regardless of the event (weekdays, "said").
	static let stopwords: Set<String> = {
		let list = """
		a an the and or but if of to in on at by for with from as into onto over under after before about against between through during
		without within is are was were be been being has have had do does did will would shall should can could may might must not no nor so than
		too very this that these those it its he she they them his her their our we you your i me my us who whom which what when where why how
		all any both each few more most other some such only own same just also up down out off again further then once here there s t
		said says say according told new one two three four five six seven eight nine ten first second last week year years day days
		monday tuesday wednesday thursday friday saturday sunday morning evening night today yesterday tomorrow
		le la les de des du un une et en au aux par pour sur dans est sont avec son sa ses ce cette qui que tout
		el los las del al por para con una uno su sus se lo como mas tras según segun ha han ya
		"""
		return Set(list.split(whereSeparator: \.isWhitespace).map(String.init))
	}()
}

/// How StoryKit normalizes a word, for code outside StoryKit that finds
/// words of its own, such as an entity extractor built on NaturalLanguage.
public enum StoryTextNormalizer {

	/// The form StoryKit counts `word` under: lowercased, digit-group commas
	/// removed and lightly stemmed. Nil for stopwords and one-character words.
	public static func term(for word: String) -> String? {
		let normalized = TextTokenizer.normalize(word)
		guard normalized.count >= 2, !TextTokenizer.isStopword(normalized) else {
			return nil
		}
		return TextTokenizer.stem(normalized)
	}
}
