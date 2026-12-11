//
//  StoryMemberFactory.swift
//  Wireloom
//
//  Turns articles into StoryKit members: plain-text title and lead, the
//  language where it can be told with confidence, and a date.
//

import Foundation
import NaturalLanguage
import Articles
import RSCore
import RSParser
import StoryKit

/// An article to cluster, with its source ID, which is looked up on the main
/// actor because it needs the article's `Feed`.
struct StoryArticleInput: Sendable {
	let article: Article
	let sourceID: String
}

struct StoryMemberFactory {

	/// Lead text is cut to this many characters. RSS excerpts are short, and
	/// the opening of a longer article carries most of what identifies the story.
	static let maximumLeadTextLength = 400
	static let maximumTitleLength = 300

	/// Language detection needs this much text to be worth trusting.
	static let minimumTextLengthForLanguageDetection = 40
	/// A detected language is used only above this confidence; otherwise the
	/// language is left unknown, and StoryKit compares the article with every language.
	static let minimumLanguageConfidence = 0.9

	/// Converts articles off the main actor. Articles with neither a title nor
	/// any text are dropped.
	@concurrent static func members(for inputs: [StoryArticleInput], now: Date) async -> [StoryMember] {
		inputs.compactMap { member(for: $0, now: now) }
	}

	static func member(for input: StoryArticleInput, now: Date) -> StoryMember? {
		let article = input.article
		let title = plainText(article.title, maximumLength: maximumTitleLength)
		let leadText = plainText(article.contentHTML ?? article.contentText ?? article.summary, maximumLength: maximumLeadTextLength)
		guard !title.isEmpty || !leadText.isEmpty else {
			return nil
		}

		// A date in the future would keep a story open until then.
		let articleDate = article.datePublished ?? article.dateModified ?? article.status.dateArrived
		let date = min(articleDate, now)

		let language = detectedLanguage(title: title, leadText: leadText)
		return StoryMember(accountID: article.accountID, articleID: article.articleID, feedID: input.sourceID, title: title, leadText: leadText, language: language, date: date)
	}

	static func plainText(_ html: String?, maximumLength: Int) -> String {
		guard let html, !html.isEmpty else {
			return ""
		}
		// Strip first, then decode, as ArticleStringFormatter does: stripping
		// bounds the work, and entity-encoded tags stay text.
		let stripped = html.strippingHTML(maxCharacters: maximumLength)
		return stripped.decodingHTMLEntities().trimmingCharacters(in: .whitespacesAndNewlines)
	}

	/// The article's language as a BCP 47 tag, or nil when the text is too
	/// short or the recognizer is not confident.
	static func detectedLanguage(title: String, leadText: String) -> String? {
		let text = leadText.isEmpty ? title : "\(title)\n\(leadText)"
		guard text.count >= minimumTextLengthForLanguageDetection else {
			return nil
		}
		let recognizer = NLLanguageRecognizer()
		recognizer.processString(text)
		guard let hypothesis = recognizer.languageHypotheses(withMaximum: 1).first,
			  hypothesis.key != .undetermined,
			  hypothesis.value >= minimumLanguageConfidence else {
			return nil
		}
		return hypothesis.key.rawValue
	}
}
