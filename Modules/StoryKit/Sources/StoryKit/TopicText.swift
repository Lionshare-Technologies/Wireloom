//
//  TopicText.swift
//  StoryKit
//

import Foundation

/// How topic matching reads text: tokens, folding and the plural rule.
/// Keywords and article text go through the same functions, so a keyword
/// matches whatever reads the same way. Technotes/Topics.md describes the rules.
enum TopicText {

	struct Token: Equatable {
		/// Lowercased, without diacritics: what most matching compares.
		let folded: String
		/// As written, for keywords that match case-sensitively.
		let original: String
	}

	/// Splits text into runs of letters and digits. Everything else separates
	/// tokens, so "interest-rate" and "interest rate" give the same tokens.
	///
	/// - An apostrophe between letters joins them ("don't" is "dont"), except
	///   a possessive "'s" at the end of a word, which is dropped ("Fed's" is "Fed").
	/// - Single letters joined by periods are one token: "U.S." is "US",
	///   "U.S.A." is "USA".
	static func tokens(in text: String) -> [Token] {
		var tokens = [Token]()
		var current = String.UnicodeScalarView()
		var currentLetterCount = 0
		var isCurrentASCII = true
		var isDottedAcronym = false
		var scalars = text.unicodeScalars.makeIterator()
		// Two scalars of lookahead, for the apostrophe and period rules.
		var next = scalars.next()
		var afterNext = scalars.next()

		func advance() {
			next = afterNext
			afterNext = scalars.next()
		}

		func finishToken() {
			if !current.isEmpty {
				let original = String(current)
				tokens.append(Token(folded: isCurrentASCII ? original.lowercased() : fold(original), original: original))
				current = String.UnicodeScalarView()
			}
			currentLetterCount = 0
			isCurrentASCII = true
			isDottedAcronym = false
		}

		while let scalar = next {
			advance()

			if isWordScalar(scalar) {
				current.append(scalar)
				if !scalar.isASCII {
					isCurrentASCII = false
				}
				currentLetterCount += 1
				continue
			}
			if !current.isEmpty, isApostrophe(scalar), let following = next, isWordScalar(following) {
				let isPossessive = (following == "s" || following == "S") && !(afterNext.map(isWordScalar) ?? false)
				if isPossessive {
					advance()
					finishToken()
				}
				continue
			}
			if scalar == ".", let last = current.last, isLetter(last), currentLetterCount == 1 || isDottedAcronym,
			   let following = next, isLetter(following), !(afterNext.map(isWordScalar) ?? false) {
				isDottedAcronym = true
				continue
			}
			finishToken()
		}
		finishToken()
		return tokens
	}

	/// Lowercased and without diacritics: "Élection" is "election".
	static func fold(_ string: String) -> String {
		let lowercased = string.lowercased()
		if lowercased.utf8.allSatisfy({ $0 < 0x80 }) {
			return lowercased
		}
		return lowercased.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
	}

	/// True when `textToken` is `keywordToken` or a regular plural of it:
	/// "election" matches "elections", "tax" matches "taxes", "policy"
	/// matches "policies". Only a keyword's last word is treated this way,
	/// and only a keyword that ends in a letter.
	static func isSameOrPlural(_ textToken: String, of keywordToken: String) -> Bool {
		if textToken == keywordToken {
			return true
		}
		guard let lastCharacter = keywordToken.last, lastCharacter.isLetter, textToken.count > keywordToken.count, textToken.hasPrefix(keywordToken) else {
			return endsInConsonantY(keywordToken) && textToken == keywordToken.dropLast() + "ies"
		}
		let suffix = textToken.dropFirst(keywordToken.count)
		return suffix == "s" || suffix == "es"
	}

	/// The words `textToken` could be the plural of, for looking keywords up.
	static func singularCandidates(of textToken: String) -> [String] {
		guard textToken.count > 2, textToken.hasSuffix("s") else {
			return []
		}
		var candidates = [String(textToken.dropLast())]
		if textToken.hasSuffix("es") {
			candidates.append(String(textToken.dropLast(2)))
		}
		if textToken.hasSuffix("ies") {
			candidates.append(String(textToken.dropLast(3)) + "y")
		}
		return candidates
	}

	/// True for a keyword written entirely in capitals, 2 to 5 letters and
	/// digits with at least one letter, such as "AI", "US", "EU" or "F1".
	/// Such keywords match only text written the same way.
	static func isCaseSensitiveKeyword(_ original: String) -> Bool {
		let count = original.count
		guard count >= 2, count <= 5 else {
			return false
		}
		var hasLetter = false
		for character in original {
			if character.isLetter {
				guard character.isUppercase else {
					return false
				}
				hasLetter = true
			} else if !character.isNumber {
				return false
			}
		}
		return hasLetter
	}

	/// True when the text contains characters from a script written without
	/// spaces between words (Chinese, Japanese, Thai, Lao, Khmer, Myanmar).
	/// Keywords in those scripts are matched as substrings.
	static func containsUnspacedScript(_ string: String) -> Bool {
		string.unicodeScalars.contains { scalar in
			switch scalar.value {
			case 0x0E00...0x0EFF, // Thai, Lao
				 0x1000...0x109F, // Myanmar
				 0x1780...0x17FF, // Khmer
				 0x3040...0x30FF, // Hiragana, Katakana
				 0x3400...0x4DBF, // CJK Extension A
				 0x4E00...0x9FFF, // CJK Unified Ideographs
				 0xF900...0xFAFF, // CJK Compatibility Ideographs
				 0x20000...0x2FFFF: // CJK Extensions B and later
				true
			default:
				false
			}
		}
	}

	/// Letters, digits and combining marks.
	private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
		if scalar.isASCII {
			let value = scalar.value
			return (value >= 0x61 && value <= 0x7A) || (value >= 0x41 && value <= 0x5A) || (value >= 0x30 && value <= 0x39)
		}
		let properties = scalar.properties
		if properties.isAlphabetic || properties.numericType != nil {
			return true
		}
		switch properties.generalCategory {
		case .nonspacingMark, .spacingMark, .enclosingMark:
			return true
		default:
			return false
		}
	}

	private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
		if scalar.isASCII {
			let value = scalar.value
			return (value >= 0x61 && value <= 0x7A) || (value >= 0x41 && value <= 0x5A)
		}
		return scalar.properties.isAlphabetic
	}

	private static func isApostrophe(_ scalar: Unicode.Scalar) -> Bool {
		scalar == "'" || scalar == "\u{2019}" || scalar == "\u{02BC}"
	}

	private static func endsInConsonantY(_ word: String) -> Bool {
		guard word.count >= 3, word.hasSuffix("y"), let beforeY = word.dropLast().last else {
			return false
		}
		return !"aeiou".contains(beforeY)
	}
}
