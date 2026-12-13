//
//  ArticleExtractorTests.swift
//  ArticleExtractorTests
//
//  Created by Brent Simmons on 12/3/26.
//
//  Wireloom: the reader view now extracts articles on the device with Mozilla Readability.
//  These tests cover everything except the web view: the link check, the download limits,
//  character encodings, Readability's result and error mapping.
//

import Foundation
import Testing
import WebKit

@testable import ArticleExtractor

// MARK: - Article links

@Suite struct ArticlePageURLTests {

	@Test func acceptsHTTPAndHTTPS() throws {
		let https = try #require(ArticlePageDownloader.pageURL(for: "https://example.com/story?id=1#top"))
		#expect(https.absoluteString == "https://example.com/story?id=1#top")
		#expect(ArticlePageDownloader.pageURL(for: "http://example.com/story") != nil)
		#expect(ArticlePageDownloader.pageURL(for: "HTTPS://Example.com/Story") != nil)
	}

	@Test func trimsWhitespace() {
		#expect(ArticlePageDownloader.pageURL(for: "  https://example.com/story\n")?.absoluteString == "https://example.com/story")
	}

	@Test func rejectsOtherLinks() {
		#expect(ArticlePageDownloader.pageURL(for: "") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "example.com/story") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "/story/1") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "ftp://example.com/file") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "mailto:someone@example.com") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "file:///etc/hosts") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "javascript:alert(1)") == nil)
		#expect(ArticlePageDownloader.pageURL(for: "https://") == nil)
	}
}

// MARK: - Responses and limits

@Suite struct ArticlePageResponseTests {

	private func response(status: Int, headers: [String: String]) throws -> HTTPURLResponse {
		let pageURL = try #require(URL(string: "https://example.com/story"))
		return try #require(HTTPURLResponse(url: pageURL, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers))
	}

	@Test func acceptsHTMLPages() throws {
		try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "text/html; charset=utf-8"]))
		try ArticlePageDownloader.validate(response(status: 203, headers: ["Content-Type": "application/xhtml+xml"]))
		try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "TEXT/HTML"]))
	}

	@Test func rejectsHTTPErrors() throws {
		#expect(throws: ArticleExtractorError.httpStatus(404)) {
			try ArticlePageDownloader.validate(response(status: 404, headers: ["Content-Type": "text/html"]))
		}
		#expect(throws: ArticleExtractorError.httpStatus(403)) {
			try ArticlePageDownloader.validate(response(status: 403, headers: ["Content-Type": "text/html"]))
		}
	}

	@Test func rejectsOtherContent() throws {
		#expect(throws: ArticleExtractorError.notAWebPage) {
			try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "application/pdf"]))
		}
		#expect(throws: ArticleExtractorError.notAWebPage) {
			try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "image/jpeg"]))
		}
	}

	@Test func rejectsDeclaredOversizePages() throws {
		let tooLarge = String(ArticlePageDownloader.maximumPageSize + 1)
		#expect(throws: ArticleExtractorError.pageTooLarge) {
			try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "text/html", "Content-Length": tooLarge]))
		}
		let atLimit = String(ArticlePageDownloader.maximumPageSize)
		try ArticlePageDownloader.validate(response(status: 200, headers: ["Content-Type": "text/html", "Content-Length": atLimit]))
	}

	@Test func collectsUpToTheLimit() async throws {
		let data = try await ArticlePageDownloader.collect(Self.byteStream(count: 10), limit: 10)
		#expect(data.count == 10)
	}

	@Test func stopsPastTheLimit() async {
		await #expect(throws: ArticleExtractorError.pageTooLarge) {
			_ = try await ArticlePageDownloader.collect(Self.byteStream(count: 11), limit: 10)
		}
	}

	private static func byteStream(count: Int) -> AsyncStream<UInt8> {
		AsyncStream { continuation in
			for index in 0..<count {
				continuation.yield(UInt8(index % 256))
			}
			continuation.finish()
		}
	}
}

// MARK: - Character encodings

@Suite struct ArticlePageDecoderTests {

	@Test func usesTheServersCharset() throws {
		let data = try #require("<p>café</p>".data(using: .isoLatin1))
		#expect(ArticlePageDecoder.string(from: data, textEncodingName: "iso-8859-1") == "<p>café</p>")
	}

	@Test func usesTheMetaCharset() throws {
		let html = "<html><head><meta charset=\"windows-1252\"><title>x</title></head><body>déjà vu</body></html>"
		let data = try #require(html.data(using: .windowsCP1252))
		#expect(ArticlePageDecoder.string(from: data, textEncodingName: nil) == html)
	}

	@Test func findsCharsetInHTTPEquiv() {
		let html = "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=Shift_JIS\">"
		#expect(ArticlePageDecoder.metaCharset(in: Data(html.utf8)) == "Shift_JIS")
		#expect(ArticlePageDecoder.metaCharset(in: Data("<META CHARSET=utf-8>".utf8)) == "utf-8")
		#expect(ArticlePageDecoder.metaCharset(in: Data("<p>charset=utf-8</p>".utf8)) == nil)
	}

	@Test func defaultsToUTF8() {
		#expect(ArticlePageDecoder.string(from: Data("<p>日本語</p>".utf8), textEncodingName: nil) == "<p>日本語</p>")
	}

	@Test func fallsBackWhenTheDeclaredCharsetIsWrong() throws {
		let data = try #require("<p>naïve</p>".data(using: .isoLatin1))
		#expect(ArticlePageDecoder.string(from: data, textEncodingName: "utf-8") == "<p>naïve</p>")
	}

	@Test func mapsCharsetNamesAsBrowsersDo() {
		#expect(ArticlePageDecoder.encoding(forCharsetName: "UTF-8") == .utf8)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "\"utf-8\"") == .utf8)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "ISO-8859-1") == .windowsCP1252)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "us-ascii") == .windowsCP1252)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "windows-1251") == .windowsCP1251)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "utf-16", isFromMetaTag: true) == .utf8)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "no-such-charset") == nil)
		#expect(ArticlePageDecoder.encoding(forCharsetName: "") == nil)
	}

	@Test func readsByteOrderMarks() {
		#expect(ArticlePageDecoder.encoding(forByteOrderMarkIn: Data([0xEF, 0xBB, 0xBF, 0x3C])) == .utf8)
		#expect(ArticlePageDecoder.encoding(forByteOrderMarkIn: Data([0xFE, 0xFF, 0x00, 0x3C])) == .utf16BigEndian)
		#expect(ArticlePageDecoder.encoding(forByteOrderMarkIn: Data([0xFF, 0xFE, 0x3C, 0x00])) == .utf16LittleEndian)
		#expect(ArticlePageDecoder.encoding(forByteOrderMarkIn: Data("<html>".utf8)) == nil)
	}
}

// MARK: - Readability's result

@Suite struct ReadabilityResultTests {

	private let pageURL = URL(string: "https://www.example.com/2026/12/story.html")

	private static let longText = String(repeating: "Wireloom reads this article on the device. ", count: 10)

	private func result(content: String? = "<div id=\"readability-page-1\" class=\"page\"><p>Text</p></div>", textContent: String? = Self.longText, dir: String? = nil, lang: String? = nil) -> ReadabilityResult {
		ReadabilityResult(title: "  A Headline ", byline: "By A. Writer", dir: dir, lang: lang, content: content, textContent: textContent, excerpt: "The first lines.", siteName: "Example News", publishedTime: "2026-12-05T10:00:00Z")
	}

	@Test func mapsEveryField() throws {
		let url = try #require(pageURL)
		let article = try #require(result().extractedArticle(pageURL: url))
		#expect(article.title == "A Headline")
		#expect(article.author == "By A. Writer")
		#expect(article.datePublished == "2026-12-05T10:00:00Z")
		#expect(article.content == "<div id=\"readability-page-1\" class=\"page\"><p>Text</p></div>")
		#expect(article.url == "https://www.example.com/2026/12/story.html")
		#expect(article.domain == "www.example.com")
		#expect(article.excerpt == "The first lines.")
		#expect(article.wordCount == 70)
		#expect(article.direction == nil)
		#expect(article.dek == nil)
		#expect(article.leadImageURL == nil)
		#expect(article.nextPageURL == nil)
		#expect(article.totalPages == 1)
		#expect(article.renderedPages == 1)
	}

	@Test func decodesTheScriptsJSON() throws {
		let json = """
		{"title":"T","byline":null,"dir":"rtl","lang":"ar","content":"<p>x</p>","textContent":"\(Self.longText)","excerpt":null,"siteName":null,"publishedTime":null}
		"""
		let decodedResult = try #require(try ReadabilityResult.decoded(fromJSON: json))
		#expect(decodedResult.title == "T")
		#expect(decodedResult.byline == nil)
		#expect(decodedResult.dir == "rtl")
		#expect(decodedResult.lang == "ar")
		#expect(decodedResult.content == "<p>x</p>")
	}

	@Test func noArticleIsNil() throws {
		#expect(try ReadabilityResult.decoded(fromJSON: "null") == nil)
	}

	@Test func malformedJSONThrows() {
		#expect(throws: DecodingError.self) {
			_ = try ReadabilityResult.decoded(fromJSON: "{\"title\": ")
		}
	}

	@Test func emptyContentIsNoArticle() throws {
		let url = try #require(pageURL)
		#expect(result(content: nil).extractedArticle(pageURL: url) == nil)
		#expect(result(content: "  \n ").extractedArticle(pageURL: url) == nil)
	}

	@Test func tooLittleTextIsNoArticle() throws {
		let url = try #require(pageURL)
		#expect(result(textContent: "You need to enable JavaScript to run this app.").extractedArticle(pageURL: url) == nil)
		#expect(result(textContent: nil).extractedArticle(pageURL: url) == nil)
		let justEnough = String(repeating: "a", count: ReadabilityResult.minimumTextLength)
		#expect(result(textContent: justEnough).extractedArticle(pageURL: url) != nil)
	}

	@Test func shortArticleWithoutSpacesIsKept() throws {
		let url = try #require(pageURL)
		let chinese = String(repeating: "维罗姆在设备上阅读文章。", count: 13)
		#expect(result(textContent: chinese).extractedArticle(pageURL: url) != nil)
	}

	@Test func keepsLanguageAndDirection() throws {
		let url = try #require(pageURL)
		let article = try #require(result(content: "<p>مرحبا</p>", dir: "RTL", lang: "ar-EG").extractedArticle(pageURL: url))
		#expect(article.content == "<div lang=\"ar-EG\" dir=\"rtl\"><p>مرحبا</p></div>")
		#expect(article.direction == "rtl")
	}

	@Test func dropsUnsafeLanguageAndDirection() {
		#expect(ReadabilityResult.validLanguage("en\" onload=\"x") == nil)
		#expect(ReadabilityResult.validLanguage("") == nil)
		#expect(ReadabilityResult.validLanguage("123") == nil)
		#expect(ReadabilityResult.validLanguage("zh-Hant-TW") == "zh-Hant-TW")
		#expect(ReadabilityResult.validDirection("sideways") == nil)
		#expect(ReadabilityResult.validDirection(" ltr ") == "ltr")
		#expect(ReadabilityResult.wrappedContent("<p>x</p>", language: nil, direction: nil) == "<p>x</p>")
	}

	@Test func usesTheFinalAddressForRelativeLinks() throws {
		// Readability makes links absolute in the page; the renderer also uses the article's URL as the base URL.
		let redirectedURL = try #require(URL(string: "https://news.example.org/a/b/story"))
		let article = try #require(result().extractedArticle(pageURL: redirectedURL))
		#expect(article.url == "https://news.example.org/a/b/story")
		#expect(article.domain == "news.example.org")
	}
}

// MARK: - Errors

@Suite struct ArticleExtractorErrorTests {

	@Test func timeoutBecomesTimedOut() {
		let mappedError = ArticleExtractorError.mapping(URLError(.timedOut))
		#expect(mappedError as? ArticleExtractorError == .timedOut)
	}

	@Test func scriptErrorsBecomeNoArticleFound() {
		#expect(ArticleExtractorError.mapping(WKError(.javaScriptExceptionOccurred)) as? ArticleExtractorError == .noArticleFound)
		#expect(ArticleExtractorError.mapping(WKError(.javaScriptResultTypeIsUnsupported)) as? ArticleExtractorError == .noArticleFound)
	}

	@Test func decodingErrorsBecomeNoArticleFound() {
		let decodingError = DecodingError.dataCorrupted(DecodingError.Context(codingPath: [], debugDescription: "test"))
		#expect(ArticleExtractorError.mapping(decodingError) as? ArticleExtractorError == .noArticleFound)
	}

	@Test func otherErrorsPassThrough() {
		let offline = ArticleExtractorError.mapping(URLError(.notConnectedToInternet))
		#expect((offline as? URLError)?.code == .notConnectedToInternet)
		#expect(ArticleExtractorError.mapping(ArticleExtractorError.pageTooLarge) as? ArticleExtractorError == .pageTooLarge)
	}
}

// MARK: - The extractor

@MainActor @Suite struct ArticleExtractorTests {

	private final class Delegate: ArticleExtractorDelegate {
		func articleExtractionDidFail(with: Error) {}
		func articleExtractionDidComplete(extractedArticle: ExtractedArticle) {}
	}

	@Test func needsAWebLink() {
		#expect(ArticleExtractor("https://example.com/story", delegate: Delegate()) != nil)
		#expect(ArticleExtractor("mailto:someone@example.com", delegate: Delegate()) == nil)
		#expect(ArticleExtractor("not a link", delegate: Delegate()) == nil)
	}

	@Test func keepsTheOriginalLink() throws {
		// Naver Blog links are read from the mobile site, but the extractor still reports the article's own link.
		let extractor = try #require(ArticleExtractor("https://blog.naver.com/someone/123?x=1", delegate: Delegate()))
		#expect(extractor.articleLink == "https://blog.naver.com/someone/123?x=1")
		#expect(extractor.state == .ready)
	}

	@Test func cancelBeforeStartingIsSafe() throws {
		let extractor = try #require(ArticleExtractor("https://example.com/story", delegate: Delegate()))
		extractor.cancel()
		#expect(extractor.state == .cancelled)
		#expect(extractor.article == nil)
	}
}
