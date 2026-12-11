//
//  ArticleExtractor.swift
//  NetNewsWire
//
//  Created by Maurice Parker on 9/18/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import Foundation

public enum ArticleExtractorState: Sendable {
    case ready
    case processing
    case failedToParse
    case complete
	case cancelled
}

@MainActor protocol ArticleExtractorDelegate {
	func articleExtractionDidFail(with: Error)
	func articleExtractionDidComplete(extractedArticle: ExtractedArticle)
}

/// Wireloom: the reader view extracts articles on the device with Mozilla Readability
/// (see `ReaderViewExtraction`), instead of sending article links to Feedbin's parser.
@MainActor final class ArticleExtractor {
	let articleLink: String
	let delegate: ArticleExtractorDelegate
	var article: ExtractedArticle?

	var state = ArticleExtractorState.ready
    private let url: URL
	private var extraction: ReaderViewExtraction?

	public init?(_ articleLink: String, delegate: ArticleExtractorDelegate) {
		guard let pageURL = ArticleExtractor.pageURL(forArticleLink: articleLink) else {
			return nil
		}
		self.articleLink = articleLink
		self.delegate = delegate
		self.url = pageURL
    }

	public func process() {

        state = .processing

		let readerViewExtraction = ReaderViewExtraction(url: url) { [weak self] result in
			self?.extractionDidFinish(result)
		}
		extraction = readerViewExtraction
		readerViewExtraction.start()
    }

	public func cancel() {
		state = .cancelled
		extraction?.cancel()
		extraction = nil
	}

	/// The page the reader view downloads for an article link, with the
	/// site-specific adjustments applied. Nil for a link that is not http or https.
	static func pageURL(forArticleLink articleLink: String) -> URL? {
		let articleLinkToUse = specialCaseExtractionLink(for: articleLink) ?? articleLink
		return ArticlePageDownloader.pageURL(for: articleLinkToUse)
	}
}

private extension ArticleExtractor {

	func extractionDidFinish(_ result: Result<ExtractedArticle, any Error>) {
		extraction = nil
		guard state == .processing else {
			return
		}
		switch result {
		case .success(let extractedArticle):
			article = extractedArticle
			state = .complete
			delegate.articleExtractionDidComplete(extractedArticle: extractedArticle)
		case .failure(let error):
			state = .failedToParse
			delegate.articleExtractionDidFail(with: error)
		}
	}

	/// Returns a URL string optimized for extraction, applying site-specific transformations where needed.
	static func specialCaseExtractionLink(for articleLink: String) -> String? {
		guard let url = URL(string: articleLink),
			  let host = url.host()?.lowercased() else {
			return nil
		}

		// Naver Blog desktop URLs use a JavaScript-heavy SPA that extractors can't parse.
		// The mobile site (m.blog.naver.com) renders as static HTML and works correctly.
		if host == "blog.naver.com" {
			var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
			components?.host = "m.blog.naver.com"
			components?.query = nil
			if let mobileURL = components?.url {
				return mobileURL.absoluteString
			}
		}

		return nil
	}
}
