//
//  TopicMatcher.swift
//  StoryKit
//

import Foundation

/// Finds which topics an article belongs to, from its title and text.
///
/// Every keyword of every topic is indexed by its first word once, in
/// `init`, so matching reads an article's words once whatever the number of
/// topics. A topic matches when enough of its distinct keywords are found;
/// a keyword found in the title counts twice. Technotes/Topics.md has the rules.
public struct TopicMatcher: Sendable {

	/// One keyword form, shared by every topic that has it.
	fileprivate struct Phrase: Sendable {
		/// Folded words. Only the last may be a plural in the text.
		let words: [String]
		/// For an all-capitals keyword such as "US": the form the text must have.
		let caseSensitiveForm: String?
		/// The keyword slots (one per topic that has this keyword) it counts for.
		var slots: [Int]
	}

	/// A keyword in a script written without spaces, matched as a substring.
	fileprivate struct SubstringKeyword: Sendable {
		let folded: String
		var slots: [Int]
	}

	public let topics: [Topic]
	/// Changes whenever the set of topics or any definition changes.
	public let fingerprint: String

	private let phrases: [Phrase]
	private let phraseIndexesByFirstWord: [String: [Int]]
	private let substringKeywords: [SubstringKeyword]
	/// The topic index of each keyword slot.
	private let topicIndexBySlot: [Int]
	/// Each keyword slot's keyword, as the topic has it.
	private let keywordBySlot: [String]
	private let minimumScoreByTopic: [Int]

	/// Bumped when the matching rules change, so stored assignments are redone.
	static let rulesVersion = 1

	public init(topics: [Topic]) {
		self.topics = topics
		self.fingerprint = TopicMatcher.fingerprint(of: topics)

		var phrases = [Phrase]()
		var phraseIndexesByKey = [String: Int]()
		var substringKeywords = [SubstringKeyword]()
		var substringIndexesByKey = [String: Int]()
		var topicIndexBySlot = [Int]()
		var keywordBySlot = [String]()
		var minimumScoreByTopic = [Int]()

		for (topicIndex, topic) in topics.enumerated() {
			// Keywords that read the same ("interest-rate" and "interest
			// rate") are one keyword of the topic, and so is a plural of
			// another keyword ("scientists" with "scientist"), whose matches
			// the singular already finds.
			var slotsByKey = [String: Int]()
			let parsedKeywords = topic.keywords.compactMap { keyword in
				TopicMatcher.parse(keyword).map { (keyword: keyword, parsed: $0) }
			}
			for (keyword, parsed) in parsedKeywords {
				guard slotsByKey[parsed.key] == nil, !parsedKeywords.contains(where: { TopicMatcher.isPlural(parsed, of: $0.parsed) }) else {
					continue
				}
				let slot = topicIndexBySlot.count
				topicIndexBySlot.append(topicIndex)
				keywordBySlot.append(keyword)
				slotsByKey[parsed.key] = slot

				switch parsed.form {
				case .substring(let folded):
					if let index = substringIndexesByKey[parsed.key] {
						substringKeywords[index].slots.append(slot)
					} else {
						substringIndexesByKey[parsed.key] = substringKeywords.count
						substringKeywords.append(SubstringKeyword(folded: folded, slots: [slot]))
					}
				case .words(let words, let caseSensitiveForm):
					if let index = phraseIndexesByKey[parsed.key] {
						phrases[index].slots.append(slot)
					} else {
						phraseIndexesByKey[parsed.key] = phrases.count
						phrases.append(Phrase(words: words, caseSensitiveForm: caseSensitiveForm, slots: [slot]))
					}
				}
			}
			let keywordCount = slotsByKey.count
			minimumScoreByTopic.append(keywordCount == 0 ? Int.max : max(1, min(topic.minimumMatches, keywordCount)))
		}

		var phraseIndexesByFirstWord = [String: [Int]]()
		for (index, phrase) in phrases.enumerated() {
			if let firstWord = phrase.words.first {
				phraseIndexesByFirstWord[firstWord, default: []].append(index)
			}
		}

		self.phrases = phrases
		self.phraseIndexesByFirstWord = phraseIndexesByFirstWord
		self.substringKeywords = substringKeywords
		self.topicIndexBySlot = topicIndexBySlot
		self.keywordBySlot = keywordBySlot
		self.minimumScoreByTopic = minimumScoreByTopic
	}

	/// True when no topic has a keyword that can match.
	public var isEmpty: Bool {
		topicIndexBySlot.isEmpty
	}

	/// The IDs of the topics whose keywords `title` and `text` contain.
	public func topicIDs(title: String, text: String) -> Set<String> {
		guard !isEmpty else {
			return []
		}
		// Each slot found, with whether it was found in the title.
		var foundSlots = [Int: Bool]()
		collectSlots(in: title, isTitle: true, into: &foundSlots)
		collectSlots(in: text, isTitle: false, into: &foundSlots)
		guard !foundSlots.isEmpty else {
			return []
		}

		var scoreByTopic = [Int: Int]()
		for (slot, isInTitle) in foundSlots {
			scoreByTopic[topicIndexBySlot[slot], default: 0] += isInTitle ? 2 : 1
		}
		var topicIDs = Set<String>()
		for (topicIndex, score) in scoreByTopic where score >= minimumScoreByTopic[topicIndex] {
			topicIDs.insert(topics[topicIndex].id)
		}
		return topicIDs
	}

	/// Found keywords for each topic, for explaining a match: topic ID to
	/// the keywords as the topic has them.
	public func matchedKeywords(title: String, text: String) -> [String: [String]] {
		var foundSlots = [Int: Bool]()
		collectSlots(in: title, isTitle: true, into: &foundSlots)
		collectSlots(in: text, isTitle: false, into: &foundSlots)

		var result = [String: [String]]()
		for foundSlot in foundSlots.keys.sorted() {
			result[topics[topicIndexBySlot[foundSlot]].id, default: []].append(keywordBySlot[foundSlot])
		}
		return result
	}
}

// MARK: - Private

private extension TopicMatcher {

	enum KeywordForm {
		case words([String], caseSensitiveForm: String?)
		case substring(String)
	}

	struct ParsedKeyword {
		/// Equal for keywords that match the same text.
		let key: String
		let form: KeywordForm
	}

	static func parse(_ keyword: String) -> ParsedKeyword? {
		let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else {
			return nil
		}
		if TopicText.containsUnspacedScript(trimmed) {
			// Spaces and punctuation are dropped, since such text may or may not have them.
			let folded = String(TopicText.fold(trimmed).filter { $0.isLetter || $0.isNumber })
			guard !folded.isEmpty else {
				return nil
			}
			return ParsedKeyword(key: "s\u{1F}" + folded, form: .substring(folded))
		}
		let tokens = TopicText.tokens(in: trimmed)
		guard !tokens.isEmpty else {
			return nil
		}
		let words = tokens.map(\.folded)
		if tokens.count == 1, TopicText.isCaseSensitiveKeyword(tokens[0].original) {
			return ParsedKeyword(key: "c\u{1F}" + tokens[0].original, form: .words(words, caseSensitiveForm: tokens[0].original))
		}
		return ParsedKeyword(key: "w\u{1F}" + words.joined(separator: " "), form: .words(words, caseSensitiveForm: nil))
	}

	/// True when `keyword` is a plural of `other`: the same words but the
	/// last, which is a plural of `other`'s last word.
	static func isPlural(_ keyword: ParsedKeyword, of other: ParsedKeyword) -> Bool {
		guard case .words(let words, nil) = keyword.form, case .words(let otherWords, nil) = other.form,
			  words.count == otherWords.count, let last = words.last, let otherLast = otherWords.last, last != otherLast else {
			return false
		}
		return words.dropLast() == otherWords.dropLast() && TopicText.isSameOrPlural(last, of: otherLast)
	}

	func collectSlots(in text: String, isTitle: Bool, into foundSlots: inout [Int: Bool]) {
		guard !text.isEmpty else {
			return
		}
		let tokens = TopicText.tokens(in: text)
		for index in tokens.indices {
			let word = tokens[index].folded
			if let phraseIndexes = phraseIndexesByFirstWord[word] {
				for phraseIndex in phraseIndexes where matches(phrases[phraseIndex], at: index, in: tokens) {
					record(phrases[phraseIndex].slots, isTitle: isTitle, into: &foundSlots)
				}
			}
			// A plural of a one-word keyword.
			for singular in TopicText.singularCandidates(of: word) {
				guard let phraseIndexes = phraseIndexesByFirstWord[singular] else {
					continue
				}
				for phraseIndex in phraseIndexes {
					let phrase = phrases[phraseIndex]
					if phrase.words.count == 1, matches(phrase, at: index, in: tokens) {
						record(phrase.slots, isTitle: isTitle, into: &foundSlots)
					}
				}
			}
		}

		if !substringKeywords.isEmpty, TopicText.containsUnspacedScript(text) {
			let foldedText = String(TopicText.fold(text).filter { $0.isLetter || $0.isNumber })
			for keyword in substringKeywords where foldedText.contains(keyword.folded) {
				record(keyword.slots, isTitle: isTitle, into: &foundSlots)
			}
		}
	}

	func matches(_ phrase: Phrase, at start: Int, in tokens: [TopicText.Token]) -> Bool {
		let words = phrase.words
		guard start + words.count <= tokens.count else {
			return false
		}
		if let caseSensitiveForm = phrase.caseSensitiveForm {
			let original = tokens[start].original
			return original == caseSensitiveForm || original == caseSensitiveForm + "s"
		}
		let lastOffset = words.count - 1
		for offset in 0..<lastOffset where tokens[start + offset].folded != words[offset] {
			return false
		}
		return TopicText.isSameOrPlural(tokens[start + lastOffset].folded, of: words[lastOffset])
	}

	func record(_ slots: [Int], isTitle: Bool, into foundSlots: inout [Int: Bool]) {
		for slot in slots {
			if isTitle {
				foundSlots[slot] = true
			} else if foundSlots[slot] == nil {
				foundSlots[slot] = false
			}
		}
	}

	/// A stable hash of every definition, as hexadecimal. Not `Hasher`, which
	/// changes between launches.
	static func fingerprint(of topics: [Topic]) -> String {
		var hash: UInt64 = 0xcbf29ce484222325
		func add(_ string: String) {
			for byte in string.utf8 {
				hash ^= UInt64(byte)
				hash = hash &* 0x100000001b3
			}
			hash ^= 0x1F
			hash = hash &* 0x100000001b3
		}
		add("rules\(rulesVersion)")
		for topic in topics.sorted(by: { $0.id < $1.id }) {
			add(topic.id)
			add(topic.name)
			add(String(topic.minimumMatches))
			add(topic.isBuiltIn ? "b" : "c")
			for keyword in topic.keywords {
				add(keyword)
			}
			add("\u{1E}")
		}
		return String(hash, radix: 16)
	}
}
