//
//  ReadabilityResult.swift
//  Wireloom
//
//  Wireloom: what Mozilla Readability returns for a page, and how it becomes
//  the `ExtractedArticle` the reader view renders.
//

import Foundation
import WebKit

/// Why the on-device reader view could not show an article.
enum ArticleExtractorError: Error, Equatable {

	/// The page answered with an HTTP status other than 2xx.
	case httpStatus(Int)

	/// The address leads to something other than a web page, such as a PDF or an image.
	case notAWebPage

	/// The page is larger than `ArticlePageDownloader.maximumPageSize`.
	case pageTooLarge

	/// Readability found no article in the page, or too little text to be one.
	/// This is also the result for pages that build their text with JavaScript.
	case noArticleFound

	/// Downloading or reading the page took longer than `ReaderViewExtraction.timeLimit`.
	case timedOut

	/// The bundled scripts or the web view's blocking rules could not be loaded.
	case unavailable

	/// Maps an error from the download or the web view to the error reported to the delegate.
	static func mapping(_ error: Error) -> Error {
		if error is ArticleExtractorError {
			return error
		}
		if let urlError = error as? URLError, urlError.code == .timedOut {
			return ArticleExtractorError.timedOut
		}
		if let webKitError = error as? WKError, webKitError.code == .javaScriptExceptionOccurred || webKitError.code == .javaScriptResultTypeIsUnsupported {
			return ArticleExtractorError.noArticleFound
		}
		if error is DecodingError {
			return ArticleExtractorError.noArticleFound
		}
		return error
	}
}

/// The fields of Readability's `parse()` result that Wireloom uses, as `ReaderViewExtraction.js` returns them.
struct ReadabilityResult: Decodable, Equatable {

	let title: String?
	let byline: String?
	let dir: String?
	let lang: String?
	let content: String?
	let textContent: String?
	let excerpt: String?
	let siteName: String?
	let publishedTime: String?

	/// Pages with less text than this, not counting white space, are not treated as articles.
	/// It catches pages that only say JavaScript is needed, or ask for a sign-in, and still
	/// allows a short article in a language written without spaces.
	static let minimumTextLength = 140

	/// Decodes the script's JSON. The script returns `null` when Readability finds no article.
	static func decoded(fromJSON json: String) throws -> ReadabilityResult? {
		guard json != "null" else {
			return nil
		}
		return try JSONDecoder().decode(ReadabilityResult.self, from: Data(json.utf8))
	}

	/// The article for the reader view, or nil when there is no usable article.
	/// `pageURL` is the page's final address, after any redirects.
	func extractedArticle(pageURL: URL) -> ExtractedArticle? {
		guard let articleHTML = Self.nonEmpty(content) else {
			return nil
		}
		let text = textContent ?? ""
		guard Self.lengthIgnoringWhitespace(text) >= Self.minimumTextLength else {
			return nil
		}

		let direction = Self.validDirection(dir)
		let language = Self.validLanguage(lang)

		return ExtractedArticle(
			title: Self.nonEmpty(title),
			author: Self.nonEmpty(byline),
			datePublished: Self.nonEmpty(publishedTime),
			dek: nil,
			leadImageURL: nil,
			content: Self.wrappedContent(articleHTML, language: language, direction: direction),
			nextPageURL: nil,
			url: pageURL.absoluteString,
			domain: pageURL.host(),
			excerpt: Self.nonEmpty(excerpt),
			wordCount: Self.wordCount(text),
			direction: direction,
			totalPages: 1,
			renderedPages: 1,
			textContent: text
		)
	}
}

extension ReadabilityResult {

	/// The article's HTML, in a `<div>` carrying the page's language and text direction when they are known,
	/// so right-to-left articles read correctly in every theme. The renderer reads only the content and the URL.
	static func wrappedContent(_ content: String, language: String?, direction: String?) -> String {
		var attributes = ""
		if let language {
			attributes += " lang=\"\(language)\""
		}
		if let direction {
			attributes += " dir=\"\(direction)\""
		}
		guard !attributes.isEmpty else {
			return content
		}
		return "<div\(attributes)>\(content)</div>"
	}

	static func validDirection(_ dir: String?) -> String? {
		guard let normalized = dir?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
			return nil
		}
		return ["ltr", "rtl", "auto"].contains(normalized) ? normalized : nil
	}

	/// A BCP 47 language tag such as `en`, `pt-BR` or `zh-Hant-TW`; anything else is dropped.
	static func validLanguage(_ lang: String?) -> String? {
		guard let tag = lang?.trimmingCharacters(in: .whitespacesAndNewlines), !tag.isEmpty, tag.count <= 35 else {
			return nil
		}
		let subtags = tag.split(separator: "-", omittingEmptySubsequences: false)
		let isValid = subtags.allSatisfy { subtag in
			(1...8).contains(subtag.count) && subtag.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
		}
		guard isValid, let first = subtags.first, first.allSatisfy(\.isLetter) else {
			return nil
		}
		return tag
	}

	static func wordCount(_ text: String) -> Int {
		text.split(whereSeparator: { $0.isWhitespace }).count
	}

	static func lengthIgnoringWhitespace(_ text: String) -> Int {
		text.reduce(0) { count, character in
			character.isWhitespace ? count : count + 1
		}
	}

	static func nonEmpty(_ string: String?) -> String? {
		guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
			return nil
		}
		return trimmed
	}
}
