//
//  ReaderViewExtraction.swift
//  Wireloom
//
//  Wireloom: the reader view's extraction, done on the device.
//  Replaces NetNewsWire's call to Feedbin's hosted parser.
//

import Foundation
import os
import RSCore
import RSWeb

extension Notification.Name {
	/// Posted on the main actor when a reader view extraction gets text from a page,
	/// or the page answers with an HTTP error. Not posted for a cancelled extraction or
	/// any other failure. `userInfo[ReaderViewExtractionReport.userInfoKey]` is the report.
	/// The Subscriptions screen records from this which sites block Reader View.
	public static let readerViewExtractionDidFinish = Notification.Name("ReaderViewExtractionDidFinish")
}

/// What one reader view extraction found, as posted with `.readerViewExtractionDidFinish`.
public struct ReaderViewExtractionReport: Sendable, Hashable {

	public enum Outcome: Sendable, Hashable {
		/// Readability found an article: its plain text.
		case extracted(text: String)
		/// The page answered with this HTTP status, other than 2xx.
		case httpStatus(Int)
	}

	public static let userInfoKey = "report"

	/// The page that was requested: `ArticleExtractor.pageURL(forArticleLink:)` of the article's link.
	public let pageURL: URL
	public let outcome: Outcome
}

/// Downloads an article's page and runs Mozilla Readability over it, on the device.
///
/// 1. `ArticlePageDownloader` fetches the page's HTML from its own address (following redirects),
///    with a timeout and a size limit. Nothing else is downloaded.
/// 2. `ReadabilityRunner` runs Readability over that HTML in a hidden web view.
/// 3. `ReadabilityResult` turns Readability's result into an `ExtractedArticle`.
///
/// The whole extraction is limited to `timeLimit`. The completion is called once, on the main actor,
/// unless the extraction is cancelled first; the hidden web view is released either way.
@MainActor public final class ReaderViewExtraction {

	public typealias Completion = @MainActor (Result<ExtractedArticle, any Error>) -> Void

	static let timeLimit: Duration = .seconds(45)

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "ReaderViewExtraction")

	private let url: URL
	private var completion: Completion?
	private var extractionTask: Task<Void, Never>?
	private var timeLimitTask: Task<Void, Never>?
	private var runner: ReadabilityRunner?

	public init(url: URL, completion: @escaping Completion) {
		self.url = url
		self.completion = completion
	}

	public func start() {
		extractionTask = Task { [weak self] in
			await self?.extract()
		}
		timeLimitTask = Task { [weak self] in
			do {
				try await Task.sleep(for: Self.timeLimit)
			} catch {
				// Cancelled: the extraction ended first.
				return
			}
			self?.finish(.failure(ArticleExtractorError.timedOut))
		}
	}

	/// Stops the extraction without calling the completion.
	public func cancel() {
		completion = nil
		tearDown()
	}
}

private extension ReaderViewExtraction {

	func extract() async {
		do {
			let page = try await ArticlePageDownloader.download(url, userAgent: UserAgent.browserUserAgent)
			try Task.checkCancellation()

			let readabilityRunner = ReadabilityRunner()
			runner = readabilityRunner
			let json = try await readabilityRunner.extract(html: page.html, pageURL: page.url)

			guard let result = try ReadabilityResult.decoded(fromJSON: json), let article = result.extractedArticle(pageURL: page.url) else {
				throw ArticleExtractorError.noArticleFound
			}
			finish(.success(article))
		} catch {
			finish(.failure(ArticleExtractorError.mapping(error)))
		}
	}

	func finish(_ result: Result<ExtractedArticle, any Error>) {
		guard let completion else {
			return
		}
		self.completion = nil
		tearDown()

		if case .failure(let error) = result {
			Self.logger.info("ReaderViewExtraction: no reader view for \(self.url.absoluteString, privacy: .private): \(String(describing: error))")
		}
		postReport(for: result)
		completion(result)
	}

	func postReport(for result: Result<ExtractedArticle, any Error>) {
		let outcome: ReaderViewExtractionReport.Outcome
		switch result {
		case .success(let article):
			outcome = .extracted(text: article.textContent ?? "")
		case .failure(let error):
			// Network failures, time-outs and pages with no article say nothing about the site.
			guard let extractorError = error as? ArticleExtractorError, case .httpStatus(let statusCode) = extractorError else {
				return
			}
			outcome = .httpStatus(statusCode)
		}
		let report = ReaderViewExtractionReport(pageURL: url, outcome: outcome)
		NotificationCenter.default.post(name: .readerViewExtractionDidFinish, object: nil, userInfo: [ReaderViewExtractionReport.userInfoKey: report])
	}

	func tearDown() {
		extractionTask?.cancel()
		extractionTask = nil
		timeLimitTask?.cancel()
		timeLimitTask = nil
		runner?.tearDown()
		runner = nil
	}
}
