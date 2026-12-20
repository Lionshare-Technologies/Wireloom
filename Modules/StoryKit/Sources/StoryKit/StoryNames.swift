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
	static func acronymsAndInitials(in text: String) -> Set<String> {
		var found = Set<String>()
		var initials = ""

		func endRun() {
			if initials.count >= 2 {
				found.insert(initials)
			}
			initials = ""
		}

		for word in TextTokenizer.words(in: text) {
			let text = word.text
			if word.startsSentence {
				endRun()
			}
			if isAcronym(text) {
				endRun()
				found.insert(text.lowercased())
				continue
			}
			guard let first = text.first, first.isLetter else {
				endRun()
				continue
			}
			let lowercased = text.lowercased()
			// "The" and other small words never start a run; "of", "and",
			// "for", "the" and "de" may sit inside one.
			if connectors.contains(lowercased) || TextTokenizer.isStopword(lowercased) {
				if initials.isEmpty || !connectors.contains(lowercased) {
					endRun()
				}
				continue
			}
			if first.isUppercase {
				initials += String(first).lowercased()
				continue
			}
			endRun()
		}
		endRun()
		return found
	}
}

private extension StoryNames {

	static let connectors: Set<String> = ["of", "and", "for", "the", "de"]

	static func isAcronym(_ word: String) -> Bool {
		let letters = word.filter(\.isLetter)
		return letters.count >= 2 && letters.count <= 6 && letters.allSatisfy(\.isUppercase)
	}
}
