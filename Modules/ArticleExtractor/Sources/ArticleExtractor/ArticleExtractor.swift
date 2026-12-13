//
//  ArticleExtractor.swift
//  ArticleExtractor
//
//  Created by Maurice Parker on 9/18/19.
//  Copyright © 2019 Ranchero Software. All rights reserved.
//

import Foundation
import ActivityLog
import ErrorLog

public enum ArticleExtractorState: Sendable {
	case ready
	case processing
	case failedToParse
	case complete
	case cancelled
}

@MainActor public protocol ArticleExtractorDelegate {
	func articleExtractionDidFail(with: Error)
	func articleExtractionDidComplete(extractedArticle: ExtractedArticle)
}

/// Wireloom: the reader view extracts articles on the device with Mozilla Readability
/// (see `ReaderViewExtraction`), instead of sending article links to Feedbin's parser.
@MainActor public final class ArticleExtractor {
	public let articleLink: String
	public private(set) var article: ExtractedArticle?
	public private(set) var state = ArticleExtractorState.ready

	private let delegate: ArticleExtractorDelegate
	private let url: URL
	private var extraction: ReaderViewExtraction?
	private var activityID: Int?

	private static let errorLogSourceID = 103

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

		let activityID = ActivityLog.shared.createActivity(owner: .articleExtractor, kind: .extractArticle(articleURL: articleLink))
		ActivityLog.shared.didStart(id: activityID)
		self.activityID = activityID

		let readerViewExtraction = ReaderViewExtraction(url: url) { [weak self] result in
			self?.extractionDidFinish(result)
		}
		extraction = readerViewExtraction
		readerViewExtraction.start()
	}

	public func cancel() {
		if state == .processing, let activityID {
			ActivityLog.shared.didFail(id: activityID, error: CocoaError(.userCancelled))
		}
		state = .cancelled
		extraction?.cancel()
		extraction = nil
	}

	/// The page the reader view downloads for an article link, with the
	/// site-specific adjustments applied. Nil for a link that is not http or https.
	public static func pageURL(forArticleLink articleLink: String) -> URL? {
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
			if let activityID {
				ActivityLog.shared.didComplete(id: activityID)
			}
			delegate.articleExtractionDidComplete(extractedArticle: extractedArticle)
		case .failure(let error):
			state = .failedToParse
			if let activityID {
				ActivityLog.shared.didFail(id: activityID, error: error)
			}
			postErrorLogNotification(error)
			delegate.articleExtractionDidFail(with: error)
		}
	}

	func postErrorLogNotification(_ error: Error, fileName: String = #fileID, functionName: String = #function, lineNumber: Int = #line) {
		// Wireloom: the on-device errors read better by name (httpStatus(404), pageTooLarge) than as NSError text.
		let errorMessage = error is ArticleExtractorError ? String(describing: error) : error.localizedDescription
		let userInfo = ErrorLogUserInfoKey.userInfo(sourceName: "Reader View", sourceID: Self.errorLogSourceID, operation: "Extracting article: \(articleLink)", errorMessage: errorMessage, fileName: fileName, functionName: functionName, lineNumber: lineNumber)
		NotificationCenter.default.post(name: .appDidEncounterError, object: self, userInfo: userInfo)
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
