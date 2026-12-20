//
//  StoryNames.swift
//  StoryKit
//

import Foundation

/// Name handling the clusterer adds around any `EntityExtractor`.
/// Acronyms and the initials of capitalized names are added as entities,
/// so "WHO" matches "World Health Organization" and "IMF" matches
/// "International Monetary Fund". Acronyms are kept even when they spell a
/// common word ("WHO", "US").
enum StoryNames {

	/// Lowercased acronyms ("WHO" gives "who") and initials of runs of two or
	/// more capitalized words ("International Monetary Fund" gives "imf"),
	/// where "of", "and", "for", "the" and "de" may appear inside a run.
	/// Punctuation ends a run, so "Budapest, Varga" is two names.
	static func acronymsAndInitials(in text: String) -> Set<String> {
		var collector = Collector()
		let segments = text.split { !($0.isLetter || $0.isNumber || $0.isWhitespace) }
		for segment in segments {
			collector.endRun()
			for word in TextTokenizer.words(in: String(segment)) {
				collector.add(word.text)
			}
		}
		collector.endRun()
		return collector.found
	}
}

private extension StoryNames {

	struct Collector {

		static let connectors: Set<String> = ["of", "and", "for", "the", "de"]
		static let minimumInitialsLength = 2

		var found = Set<String>()
		var initials = ""

		mutating func add(_ word: String) {
			if StoryNames.isAcronym(word) {
				endRun()
				found.insert(word.lowercased())
				return
			}
			guard let first = word.first, first.isLetter else {
				endRun()
				return
			}
			let lowercased = word.lowercased()
			// "The" and other small words never start a run; "of", "and",
			// "for", "the" and "de" may sit inside one.
			if Self.connectors.contains(lowercased) || TextTokenizer.isStopword(lowercased) {
				if initials.isEmpty || !Self.connectors.contains(lowercased) {
					endRun()
				}
				return
			}
			if first.isUppercase {
				initials += String(first).lowercased()
				return
			}
			endRun()
		}

		mutating func endRun() {
			if initials.count >= Self.minimumInitialsLength {
				found.insert(initials)
			}
			initials = ""
		}
	}

	static func isAcronym(_ word: String) -> Bool {
		let letters = word.filter(\.isLetter)
		return letters.count >= 2 && letters.count <= 6 && letters.allSatisfy(\.isUppercase)
	}
}
