//
//  ReaderViewOutcomeRecorder.swift
//  Wireloom
//
//  Records, per feed, what Reader View found the last time it ran for one of
//  the feed's articles (Technotes/SubscriptionsHealth.md). Every extraction,
//  the user's Reader View on either platform and the summaries' page reads,
//  goes through `ReaderViewExtraction`, which posts
//  `.readerViewExtractionDidFinish` with the page it read. That page is
//  matched to a feed through the articles noted here before Reader View
//  runs for them. Nothing is ever loaded to test a feed.
//

import Foundation
import Articles
import ArticleExtractor
import StoryKit
import StoriesDatabase

extension Notification.Name {
	/// Posted on the main actor after a feed's Reader View outcome is saved.
	static let readerViewOutcomeDidChange = Notification.Name("ReaderViewOutcomeDidChange")
}

@MainActor final class ReaderViewOutcomeRecorder {

	static let shared = ReaderViewOutcomeRecorder()

	/// Pages noted most recently, oldest first, so the oldest can be forgotten.
	private var notedPageURLs = [String]()
	private var feedKeysByPageURL = [String: FeedKey]()

	/// How many article pages are remembered. Reader View runs for the
	/// article on screen, or for the few sources of one summary.
	private static let maximumNotedPageCount = 500

	private init() {
		NotificationCenter.default.addObserver(self, selector: #selector(readerViewExtractionDidFinish(_:)), name: .readerViewExtractionDidFinish, object: nil)
	}

	// MARK: - Noting articles

	/// Call before Reader View may run for `article`: it is how the page
	/// Reader View reads is matched to the article's feed. Cheap.
	func noteArticle(_ article: Article) {
		guard let link = article.preferredLink, let pageURL = ArticleExtractor.pageURL(forArticleLink: link) else {
			return
		}
		let key = pageURL.absoluteString
		let feedKey = FeedKey(accountID: article.accountID, feedID: article.feedID)
		if feedKeysByPageURL.updateValue(feedKey, forKey: key) == nil {
			notedPageURLs.append(key)
			forgetOldestIfNeeded()
		}
	}

	func noteArticles(_ articles: [Article]) {
		for article in articles {
			noteArticle(article)
		}
	}

	// MARK: - Outcomes

	/// The outcome to record for an extraction's report, or nil to record nothing.
	nonisolated static func outcome(for reportOutcome: ReaderViewExtractionReport.Outcome) -> ReaderViewOutcome? {
		switch reportOutcome {
		case .extracted(let text):
			FeedHealthRules.readerViewOutcome(extractedCharacterCount: FeedHealthRules.normalizedCharacterCount(text))
		case .httpStatus(let statusCode):
			FeedHealthRules.readerViewOutcome(httpStatusCode: statusCode)
		}
	}

	// MARK: - Notifications

	@objc func readerViewExtractionDidFinish(_ notification: Notification) {
		guard let report = notification.userInfo?[ReaderViewExtractionReport.userInfoKey] as? ReaderViewExtractionReport,
			  let feedKey = feedKeysByPageURL[report.pageURL.absoluteString],
			  let outcome = Self.outcome(for: report.outcome),
			  let database = StoryCoordinator.shared.storiesDatabase else {
			return
		}
		let record = ReaderViewOutcomeRecord(feedKey: feedKey, outcome: outcome, date: Date())
		Task { @MainActor in
			await database.saveReaderViewOutcome(record)
			NotificationCenter.default.post(name: .readerViewOutcomeDidChange, object: nil)
		}
	}
}

private extension ReaderViewOutcomeRecorder {

	func forgetOldestIfNeeded() {
		let excess = notedPageURLs.count - Self.maximumNotedPageCount
		guard excess > 0 else {
			return
		}
		for key in notedPageURLs.prefix(excess) {
			feedKeysByPageURL[key] = nil
		}
		notedPageURLs.removeFirst(excess)
	}
}
