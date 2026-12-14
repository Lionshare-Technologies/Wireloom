//
//  SummarySourceReader.swift
//  Wireloom
//
//  Gathers the text an AI summary is written from (design 9.1; decisions 1
//  and 10). Unless the user has turned on Use Reader View Text, no page is
//  loaded and only the feed's text is used (PrePublishPlan B). When it is
//  on, each page is read on the device with the reader view's own
//  extraction (`ReaderViewExtraction`), which contacts only the article's
//  own site; four pages load at once. The fallback rules are in
//  `SummarySourceGatherer` (StorySummarizer), so they can be tested. This is
//  the only place AI features load a page.
//

import Foundation
import RSCore
import RSWeb
import Articles
import Account
import ArticleExtractor
import StoryKit
import StorySummarizer

/// Reads sources for summaries. One per app.
@MainActor final class SummarySourceReader {

	static let shared = SummarySourceReader()

	private let gatherer = SummarySourceGatherer(reader: ReaderViewPageReader())

	/// Whether pages may be loaded now: only when Use Reader View Text is on
	/// and Low Data Mode is off.
	var pageLoading: SummaryPageLoading {
		SummaryPageLoading.current(usesReaderViewText: StorySummarySettings.usesReaderViewText, isLowDataMode: NetworkMonitor.shared.isConstrained)
	}

	/// What to read for each article: its page, and its feed text for the fallback.
	func requests(for articles: [Article]) async -> [SummarySourceRequest] {
		ReaderViewOutcomeRecorder.shared.noteArticles(articles)
		return await SummaryFeedText.requests(for: articles)
	}

	/// The text of each source, in order. Throws `CancellationError` when
	/// the task is cancelled; stop reading by cancelling the task.
	///
	/// - Parameters:
	///   - requests: The sources to read.
	///   - pageLoading: Unless `.allowed`, no page is loaded. It is checked
	///     against the setting again here, so no caller can load a page while
	///     Use Reader View Text is off.
	///   - onProgress: Called on the main actor each time a source's state changes.
	func read(_ requests: [SummarySourceRequest], pageLoading: SummaryPageLoading, onProgress: (ArticleKey, SummarySourceProgressState) -> Void) async throws -> [SummarySourceReading] {
		try Task.checkCancellation()
		let allowedPageLoading = StorySummarySettings.usesReaderViewText ? pageLoading : .feedTextOnly
		return try await gatherer.gather(requests, pageLoading: allowedPageLoading, onProgress: onProgress)
	}

	/// The articles for story members, fetched from their accounts, keyed
	/// by article key. Members whose article is gone are missing.
	func articles(for articleKeys: [ArticleKey]) async -> [ArticleKey: Article] {
		var articleIDsByAccountID = [String: Set<String>]()
		for articleKey in articleKeys {
			articleIDsByAccountID[articleKey.accountID, default: []].insert(articleKey.articleID)
		}
		var articlesByKey = [ArticleKey: Article]()
		for (accountID, articleIDs) in articleIDsByAccountID {
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				continue
			}
			let fetchedArticles = await account.fetchArticlesAsync(.articleIDs(articleIDs))
			for article in fetchedArticles {
				articlesByKey[ArticleKey(accountID: article.accountID, articleID: article.articleID)] = article
			}
		}
		return articlesByKey
	}
}

/// The feed's own text for the fallback, made plain off the main actor.
private enum SummaryFeedText {

	/// Feed text longer than this is cut before it is used: more than any
	/// limit reads, and enough to bound the work of stripping HTML.
	static let maximumFeedTextLength = 100_000

	@concurrent static func requests(for articles: [Article]) async -> [SummarySourceRequest] {
		articles.map { article in
			let articleKey = ArticleKey(accountID: article.accountID, articleID: article.articleID)
			let feedText = StoryMemberFactory.plainText(article.contentHTML ?? article.contentText ?? article.summary, maximumLength: maximumFeedTextLength)
			return SummarySourceRequest(id: articleKey, pageLink: article.preferredLink, feedText: feedText)
		}
	}
}

/// Reads one page with Reader View, on the device.
@MainActor final class ReaderViewPageReader: SummaryPageReader {

	func readerText(atLink link: String) async throws -> String {
		try Task.checkCancellation()
		guard let url = ArticleExtractor.pageURL(forArticleLink: link) else {
			throw SummaryPageReadFailure.unreadable
		}
		guard NetworkMonitor.shared.isConnected else {
			throw SummaryPageReadFailure.offline
		}
		let pageRead = PageRead(url: url)
		return try await withTaskCancellationHandler {
			try await pageRead.run()
		} onCancel: {
			Task { @MainActor in
				pageRead.cancel()
			}
		}
	}
}

/// One extraction, as an async call that can be cancelled.
@MainActor private final class PageRead {

	private let url: URL
	private var extraction: ReaderViewExtraction?
	private var continuation: CheckedContinuation<String, any Error>?
	private var isCancelled = false

	init(url: URL) {
		self.url = url
	}

	func run() async throws -> String {
		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, any Error>) in
			guard !isCancelled else {
				continuation.resume(throwing: CancellationError())
				return
			}
			self.continuation = continuation
			let readerViewExtraction = ReaderViewExtraction(url: url) { [weak self] result in
				self?.finish(result)
			}
			extraction = readerViewExtraction
			readerViewExtraction.start()
		}
	}

	/// Stops the extraction; `run()` throws `CancellationError`.
	func cancel() {
		isCancelled = true
		extraction?.cancel()
		extraction = nil
		resume(with: .failure(CancellationError()))
	}

	func finish(_ result: Result<ExtractedArticle, any Error>) {
		extraction = nil
		switch result {
		case .success(let extractedArticle):
			resume(with: .success(extractedArticle.textContent ?? ""))
		case .failure(let error):
			resume(with: .failure(Self.readFailure(for: error)))
		}
	}

	func resume(with result: Result<String, any Error>) {
		guard let continuation else {
			return
		}
		self.continuation = nil
		continuation.resume(with: result)
	}

	/// No connection, or a page that could not be read.
	static func readFailure(for error: any Error) -> any Error {
		if error is CancellationError {
			return error
		}
		if let urlError = error as? URLError {
			let offlineCodes: Set<URLError.Code> = [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff]
			if offlineCodes.contains(urlError.code) {
				return SummaryPageReadFailure.offline
			}
		}
		return SummaryPageReadFailure.unreadable
	}
}
