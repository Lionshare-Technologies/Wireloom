//
//  ArticlePageDownloader.swift
//  Wireloom
//
//  Wireloom: downloads an article's web page for the on-device reader view.
//

import Foundation
import RSWeb

/// An article's web page as text, with the address it was finally served from.
struct ArticlePage: Sendable, Equatable {
	let html: String
	let url: URL
}

/// Downloads the HTML of one article page, and nothing else.
///
/// Only the page's own address is requested, plus any redirects the server sends.
/// The page's images, stylesheets, scripts and other resources are never requested:
/// the HTML is handed to Readability as text (see `ReadabilityRunner`).
///
/// `Downloader.shared` is not used because it has no size limit and keeps responses in a cache;
/// this session follows the same conventions otherwise: ephemeral, no cookies, no cache,
/// and the browser-style user agent that `Downloader` uses for web pages.
enum ArticlePageDownloader {

	/// Pages larger than this are not read. Article pages are rarely over 2 MB.
	static let maximumPageSize = 8 * 1024 * 1024

	/// How long the server may take to answer, or to send the next part of the page.
	static let requestTimeout: TimeInterval = 30

	static let acceptedMIMETypes: Set<String> = ["text/html", "application/xhtml+xml"]

	private static let session: URLSession = {
		let configuration = URLSessionConfiguration.ephemeral
		configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
		configuration.urlCache = nil
		configuration.httpShouldSetCookies = false
		configuration.httpCookieAcceptPolicy = .never
		configuration.httpCookieStorage = nil
		configuration.timeoutIntervalForRequest = requestTimeout
		return URLSession(configuration: configuration)
	}()

	/// The address to download for an article link: http and https links only.
	static func pageURL(for link: String) -> URL? {
		let trimmedLink = link.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let url = URL(string: trimmedLink), url.isHTTPOrHTTPSURL(), let host = url.host(), !host.isEmpty else {
			return nil
		}
		return url
	}

	static func download(_ url: URL, userAgent: String) async throws -> ArticlePage {
		var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeout)
		request.setValue(userAgent, forHTTPHeaderField: HTTPRequestHeader.userAgent)
		request.setValue("text/html,application/xhtml+xml;q=0.9,*/*;q=0.5", forHTTPHeaderField: "Accept")

		let (bytes, response) = try await session.bytes(for: request)
		let data: Data
		do {
			try validate(response)
			data = try await collect(bytes, limit: maximumPageSize)
		} catch {
			bytes.task.cancel()
			throw error
		}

		let html = ArticlePageDecoder.string(from: data, textEncodingName: response.textEncodingName)
		return ArticlePage(html: html, url: response.url ?? url)
	}

	/// Throws for an HTTP error, for something other than a web page, and for a page declared too large.
	static func validate(_ response: URLResponse) throws {
		if let httpResponse = response as? HTTPURLResponse, !(200..<300).contains(httpResponse.statusCode) {
			throw ArticleExtractorError.httpStatus(httpResponse.statusCode)
		}
		if let mimeType = response.mimeType?.lowercased(), !acceptedMIMETypes.contains(mimeType) {
			throw ArticleExtractorError.notAWebPage
		}
		if response.expectedContentLength > Int64(maximumPageSize) {
			throw ArticleExtractorError.pageTooLarge
		}
	}

	/// Reads bytes until the sequence ends, and throws once there are more than `limit`.
	static func collect<Bytes: AsyncSequence>(_ bytes: Bytes, limit: Int) async throws -> Data where Bytes.Element == UInt8 {
		var data = Data()
		for try await byte in bytes {
			guard data.count < limit else {
				throw ArticleExtractorError.pageTooLarge
			}
			data.append(byte)
		}
		return data
	}
}

/// Turns a page's bytes into text, using the character encoding the server or the page declares.
enum ArticlePageDecoder {

	/// How far into the page to look for `<meta charset>`, as browsers do.
	static let metaCharsetScanLength = 1024

	static func string(from data: Data, textEncodingName: String?) -> String {
		var candidates = [String.Encoding]()
		if let byteOrderMarkEncoding = encoding(forByteOrderMarkIn: data) {
			candidates.append(byteOrderMarkEncoding)
		}
		if let textEncodingName, let declaredEncoding = encoding(forCharsetName: textEncodingName) {
			candidates.append(declaredEncoding)
		}
		if let declaredMetaCharset = metaCharset(in: data), let metaEncoding = encoding(forCharsetName: declaredMetaCharset, isFromMetaTag: true) {
			candidates.append(metaEncoding)
		}
		candidates += [.utf8, .windowsCP1252]

		for candidate in candidates {
			if let decodedString = String(data: data, encoding: candidate) {
				return decodedString
			}
		}
		return String(decoding: data, as: UTF8.self)
	}

	/// The encoding for an IANA character set name, following browsers:
	/// ISO-8859-1 and US-ASCII are read as Windows-1252, and a page cannot declare UTF-16 in a `<meta>`.
	static func encoding(forCharsetName name: String, isFromMetaTag: Bool = false) -> String.Encoding? {
		let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
		guard !trimmedName.isEmpty else {
			return nil
		}
		let cfEncoding = CFStringConvertIANACharSetNameToEncoding(trimmedName as CFString)
		guard cfEncoding != kCFStringEncodingInvalidId else {
			return nil
		}
		let stringEncoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
		switch stringEncoding {
		case .isoLatin1, .ascii:
			return .windowsCP1252
		case .utf16, .utf16BigEndian, .utf16LittleEndian:
			return isFromMetaTag ? .utf8 : stringEncoding
		default:
			return stringEncoding
		}
	}

	static func encoding(forByteOrderMarkIn data: Data) -> String.Encoding? {
		let prefix = [UInt8](data.prefix(3))
		if prefix.starts(with: [0xEF, 0xBB, 0xBF]) {
			return .utf8
		}
		if prefix.starts(with: [0xFE, 0xFF]) {
			return .utf16BigEndian
		}
		if prefix.starts(with: [0xFF, 0xFE]) {
			return .utf16LittleEndian
		}
		return nil
	}

	/// The charset named by `<meta charset="…">` or `<meta http-equiv="Content-Type" content="…; charset=…">`
	/// near the start of the page.
	static func metaCharset(in data: Data) -> String? {
		guard let head = String(data: data.prefix(metaCharsetScanLength), encoding: .isoLatin1) else {
			return nil
		}
		let pattern = #"<meta\b[^>]*?charset\s*=\s*["']?\s*([A-Za-z0-9._:\-]+)"#
		guard let regularExpression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
			return nil
		}
		let range = NSRange(head.startIndex..., in: head)
		guard let match = regularExpression.firstMatch(in: head, options: [], range: range),
			  let charsetRange = Range(match.range(at: 1), in: head) else {
			return nil
		}
		return String(head[charsetRange])
	}
}
