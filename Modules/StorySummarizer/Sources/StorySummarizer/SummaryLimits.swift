//
//  SummaryLimits.swift
//  StorySummarizer
//
//  How much text a summary request may hold (design 9.2 and 10.3).
//

import Foundation

/// The three Reading Limits in Settings. They apply to Claude and Private
/// Cloud Compute, not to Local. Values are stored in characters.
public struct SummaryReadingLimits: Sendable, Hashable, Codable {

	/// At most this many sources (one article each) go into a story summary.
	public var sourcesPerStory: Int
	/// Each source's text is cut to this many characters.
	public var textPerSource: Int
	/// An article summary reads at most this many characters of the article.
	public var articleLength: Int

	public init(sourcesPerStory: Int, textPerSource: Int, articleLength: Int) {
		self.sourcesPerStory = sourcesPerStory
		self.textPerSource = textPerSource
		self.articleLength = articleLength
	}

	/// Sources per Story: a stepper from 2 to 20, step 1.
	public static let sourcesPerStoryRange: ClosedRange<Int> = 2...20
	/// Text per Source: about 500, 1,000, 2,000 and 4,000 words.
	public static let textPerSourceOptions: [Int] = [3_000, 6_000, 12_000, 24_000]
	/// Article Length: about 2,000, 4,000, 6,500 and 13,000 words.
	public static let articleLengthOptions: [Int] = [12_000, 24_000, 40_000, 80_000]

	/// 12 sources, about 1,000 words per source, about 6,500 words per article.
	public static let defaults = SummaryReadingLimits(sourcesPerStory: 12, textPerSource: 6_000, articleLength: 40_000)

	public var isDefault: Bool {
		self == Self.defaults
	}

	/// These limits with every value moved to an allowed one: the number of
	/// sources is clamped to its range, and a character count that is not
	/// one of the menu's values becomes the default.
	public var normalized: SummaryReadingLimits {
		let range = Self.sourcesPerStoryRange
		let sources = min(max(sourcesPerStory, range.lowerBound), range.upperBound)
		let text = Self.textPerSourceOptions.contains(textPerSource) ? textPerSource : Self.defaults.textPerSource
		let article = Self.articleLengthOptions.contains(articleLength) ? articleLength : Self.defaults.articleLength
		return SummaryReadingLimits(sourcesPerStory: sources, textPerSource: text, articleLength: article)
	}

	/// The "about N words" a Text per Source value stands for, as the menu
	/// names it. Nil for a value that is not one of the options.
	public static func approximateWords(forTextPerSource characters: Int) -> Int? {
		let words = [500, 1_000, 2_000, 4_000]
		guard let index = textPerSourceOptions.firstIndex(of: characters) else {
			return nil
		}
		return words[index]
	}

	/// The "about N words" an Article Length value stands for, as the menu
	/// names it. Nil for a value that is not one of the options.
	public static func approximateWords(forArticleLength characters: Int) -> Int? {
		let words = [2_000, 4_000, 6_500, 13_000]
		guard let index = articleLengthOptions.firstIndex(of: characters) else {
			return nil
		}
		return words[index]
	}
}

/// Caps on one summary request, built for a provider.
public struct SummaryLimits: Sendable, Hashable {

	/// At most this many sources (one article each) go into a story summary.
	public let maximumSources: Int
	/// Each source's text in a story summary is cut to this many characters.
	public let maximumTextPerSource: Int
	/// An article summary reads at most this many characters of the article.
	public let maximumArticleLength: Int
	/// Longer headlines are cut to this many characters.
	public let maximumHeadlineLength: Int
	/// The most the model may write.
	public let maximumOutputTokens: Int

	public init(maximumSources: Int, maximumTextPerSource: Int, maximumArticleLength: Int, maximumHeadlineLength: Int, maximumOutputTokens: Int) {
		self.maximumSources = maximumSources
		self.maximumTextPerSource = maximumTextPerSource
		self.maximumArticleLength = maximumArticleLength
		self.maximumHeadlineLength = maximumHeadlineLength
		self.maximumOutputTokens = maximumOutputTokens
	}

	/// Output for Claude and Private Cloud Compute: 1,500 tokens.
	public static let cloudOutputTokens = 1_500
	static let cloudHeadlineLength = 300

	/// For Claude: the Reading Limits as set.
	public static func claude(_ readingLimits: SummaryReadingLimits) -> SummaryLimits {
		let limits = readingLimits.normalized
		return SummaryLimits(maximumSources: limits.sourcesPerStory, maximumTextPerSource: limits.textPerSource, maximumArticleLength: limits.articleLength, maximumHeadlineLength: cloudHeadlineLength, maximumOutputTokens: cloudOutputTokens)
	}

	/// Private Cloud Compute's share of its context window for article text.
	public static let privateCloudTextShare = 0.6
	/// Characters per token assumed when fitting text to a context window:
	/// the dense end of the usual three to four for languages like English.
	public static let charactersPerToken = 3

	/// For Private Cloud Compute: the Reading Limits as set, then shortened
	/// so that the text takes at most 60% of `contextSize` tokens, shared
	/// evenly across `sourceCount` sources (design 9.2).
	public static func privateCloudCompute(_ readingLimits: SummaryReadingLimits, contextSize: Int, sourceCount: Int) -> SummaryLimits {
		let limits = readingLimits.normalized
		let textTokens = Int(Double(contextSize) * privateCloudTextShare)
		let textBudget = textTokens * charactersPerToken
		let sourcesSharing = max(1, min(sourceCount, limits.sourcesPerStory))
		let textPerSource = min(limits.textPerSource, textBudget / sourcesSharing)
		let articleLength = min(limits.articleLength, textBudget)
		return SummaryLimits(maximumSources: limits.sourcesPerStory, maximumTextPerSource: textPerSource, maximumArticleLength: articleLength, maximumHeadlineLength: cloudHeadlineLength, maximumOutputTokens: cloudOutputTokens)
	}

	/// The on-device model's context window, in tokens, for instructions,
	/// prompt and reply together (Apple's documentation). The 26.4 SDK can
	/// report it at run time, but the SDK Wireloom builds with cannot, so
	/// this constant is used.
	public static let onDeviceContextSize = 4_096
	/// On the device, an article longer than this is summarized in parts of
	/// this size, and each source of a story is condensed from at most this much.
	public static let onDevicePartLength = 6_000
	/// On the device, an article is read in at most this many parts.
	public static let onDeviceMaximumParts = 4

	/// For Apple's on-device model: fixed, whatever the Reading Limits say.
	/// Six sources is one for each of the five lean positions and one
	/// unlabelled. Text beyond the context window is condensed in stages
	/// (see `StorySummarizer.summarizeOnDevice(_:onEvent:)`).
	public static let onDevice = SummaryLimits(maximumSources: 6, maximumTextPerSource: onDevicePartLength, maximumArticleLength: onDevicePartLength * onDeviceMaximumParts, maximumHeadlineLength: 150, maximumOutputTokens: 500)
}

/// Cleaning and cutting article text.
public enum SummaryText {

	/// `text` with each line's white space collapsed and empty lines removed,
	/// so paragraphs are separated by a single newline.
	public static func normalized(_ text: String) -> String {
		var lines = [String]()
		for line in text.split(whereSeparator: { $0.isNewline }) {
			let words = line.split(whereSeparator: { $0.isWhitespace })
			if !words.isEmpty {
				lines.append(words.joined(separator: " "))
			}
		}
		return lines.joined(separator: "\n")
	}

	/// `text`, normalized and cut to at most `length` characters: at the last
	/// paragraph break that keeps at least half of it, otherwise at the last
	/// sentence end or word break. `wasCut` is true when text was left out.
	public static func cut(_ text: String, toLength length: Int) -> (text: String, wasCut: Bool) {
		let normalizedText = normalized(text)
		guard normalizedText.count > length else {
			return (normalizedText, false)
		}
		guard length > 0 else {
			return ("", true)
		}
		let prefix = normalizedText.prefix(length)
		let minimumKept = length / 2
		if let breakIndex = prefix.lastIndex(of: "\n"), prefix.distance(from: prefix.startIndex, to: breakIndex) >= minimumKept {
			return (String(prefix[..<breakIndex]), true)
		}
		if let sentenceEnd = lastSentenceEnd(in: prefix), prefix.distance(from: prefix.startIndex, to: sentenceEnd) >= minimumKept {
			return (String(prefix[...sentenceEnd]), true)
		}
		if let space = prefix.lastIndex(of: " "), prefix.distance(from: prefix.startIndex, to: space) >= minimumKept {
			return (String(prefix[..<space]), true)
		}
		return (String(prefix), true)
	}

	/// `text`, normalized, in consecutive parts of at most `partLength`
	/// characters each, cut at paragraph breaks where possible. At most
	/// `maximumParts`; `wasCut` is true when text was left over.
	public static func parts(of text: String, partLength: Int, maximumParts: Int) -> (parts: [String], wasCut: Bool) {
		var remaining = normalized(text)
		var parts = [String]()
		while !remaining.isEmpty && parts.count < maximumParts {
			let piece = cut(remaining, toLength: partLength)
			guard !piece.text.isEmpty else {
				break
			}
			parts.append(piece.text)
			let rest = remaining.dropFirst(piece.text.count)
			remaining = normalized(String(rest))
		}
		return (parts, !remaining.isEmpty)
	}

	/// `text` with its white space collapsed, cut at a word boundary to at
	/// most `length` characters plus an ellipsis. For headlines.
	public static func shortened(_ text: String, toLength length: Int) -> String {
		let collapsed = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
		guard collapsed.count > length else {
			return collapsed
		}
		let prefix = collapsed.prefix(length)
		// Cut at the last space, unless that would lose more than a fifth of the text.
		if let lastSpace = prefix.lastIndex(of: " "), prefix.distance(from: prefix.startIndex, to: lastSpace) >= length * 4 / 5 {
			return String(prefix[..<lastSpace]) + "…"
		}
		return String(prefix) + "…"
	}

	static func lastSentenceEnd(in text: Substring) -> Substring.Index? {
		let sentenceEnds: Set<Character> = [".", "!", "?", "。", "！", "？"]
		return text.lastIndex(where: { sentenceEnds.contains($0) })
	}
}
