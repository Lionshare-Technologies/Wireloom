//
//  OnDeviceStoryFit.swift
//  StorySummarizer
//
//  Fitting a story's notes into the on-device model's context window
//  (Technotes/CoverageGapsDesign.md 9.4): when the final session's prompt is
//  too large even after condensing, the notes are shortened evenly, and then
//  sources are dropped from the side with the most sources first, never
//  below one per side.
//

import Foundation
import StoryKit

public enum OnDeviceStoryFit {

	/// Notes are not shortened below this many characters; sources are
	/// dropped instead.
	public static let minimumNoteLength = 120

	/// The characters the instructions and the message may take together:
	/// the context window less the reply, at the dense end of characters
	/// per token.
	public static var characterBudget: Int {
		(SummaryLimits.onDeviceContextSize - SummaryLimits.onDevice.maximumOutputTokens) * SummaryLimits.charactersPerToken
	}

	/// The sources and notes that fit.
	public struct Fitted: Sendable, Hashable {
		public let sources: [SummaryArticle]
		/// One per source, in the same order.
		public let notes: [String]
		/// Sources left out to fit, in their original order.
		public let omittedSources: [SummaryArticle]
		/// True when a note was shortened.
		public let wasShortened: Bool
	}

	/// `sources` and `notes` (one per source), made to fit `budget`
	/// characters of instructions and message together.
	public static func fitted(sources: [SummaryArticle], notes: [String], instructions: String, budget: Int, headlineLength: Int) -> Fitted {
		var keptSources = sources
		var keptNotes = notes
		var omitted = [SummaryArticle]()

		if size(sources: keptSources, notes: keptNotes, instructions: instructions, headlineLength: headlineLength) <= budget {
			return Fitted(sources: keptSources, notes: keptNotes, omittedSources: [], wasShortened: false)
		}

		while true {
			let noteLength = availableNoteLength(sources: keptSources, instructions: instructions, budget: budget, headlineLength: headlineLength)
			if noteLength >= minimumNoteLength {
				let shortened = shortenedNotes(keptNotes, toLength: noteLength)
				return Fitted(sources: keptSources, notes: shortened.notes, omittedSources: omitted, wasShortened: shortened.wasShortened)
			}
			guard let dropIndex = indexToDrop(from: keptSources) else {
				let shortened = shortenedNotes(keptNotes, toLength: max(0, noteLength))
				return Fitted(sources: keptSources, notes: shortened.notes, omittedSources: omitted, wasShortened: shortened.wasShortened)
			}
			omitted.append(keptSources.remove(at: dropIndex))
			keptNotes.remove(at: dropIndex)
		}
	}

	/// The characters of the instructions and the message.
	public static func size(sources: [SummaryArticle], notes: [String], instructions: String, headlineLength: Int) -> Int {
		let message = SummaryPrompt.storyMessage(for: sources, texts: notes, headlineLength: headlineLength, areNotes: true)
		return instructions.count + message.count
	}
}

private extension OnDeviceStoryFit {

	/// The length each note may have so that everything fits.
	static func availableNoteLength(sources: [SummaryArticle], instructions: String, budget: Int, headlineLength: Int) -> Int {
		guard !sources.isEmpty else {
			return 0
		}
		let emptyNotes = [String](repeating: "", count: sources.count)
		let overhead = size(sources: sources, notes: emptyNotes, instructions: instructions, headlineLength: headlineLength)
		return (budget - overhead) / sources.count
	}

	static func shortenedNotes(_ notes: [String], toLength length: Int) -> (notes: [String], wasShortened: Bool) {
		var result = [String]()
		var wasShortened = false
		for note in notes {
			let cut = SummaryText.cut(note, toLength: length)
			result.append(cut.text)
			wasShortened = wasShortened || cut.wasCut
		}
		return (result, wasShortened)
	}

	/// The latest source of the side (or the unlabelled group) with the most
	/// sources, when that side has more than one; nil when every side is
	/// down to one source.
	static func indexToDrop(from sources: [SummaryArticle]) -> Int? {
		var countsByGroup = [String: Int]()
		for source in sources {
			countsByGroup[groupKey(for: source), default: 0] += 1
		}
		let groupOrder = ["left", "center", "right", ""]
		var largestGroup: String?
		var largestCount = 1
		for group in groupOrder {
			let count = countsByGroup[group] ?? 0
			if count > largestCount {
				largestCount = count
				largestGroup = group
			}
		}
		guard let largestGroup else {
			return nil
		}
		return sources.lastIndex { groupKey(for: $0) == largestGroup }
	}

	static func groupKey(for source: SummaryArticle) -> String {
		source.side?.rawValue ?? ""
	}
}
