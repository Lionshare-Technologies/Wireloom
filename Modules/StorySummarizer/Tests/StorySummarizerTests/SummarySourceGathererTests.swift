//
//  SummarySourceGathererTests.swift
//  StorySummarizerTests
//
//  The reader fallback logic, with a fake page reader. Nothing here loads a page.
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

/// Answers each link as it is told to, and records how many pages were
/// loading at once.
@MainActor private final class FakePageReader: SummaryPageReader {

	enum Answer {
		case text(String)
		case failure(SummaryPageReadFailure)
	}

	private let answers: [String: Answer]
	private(set) var requestedLinks = [String]()
	private(set) var largestConcurrentCount = 0
	private var concurrentCount = 0

	init(answers: [String: Answer]) {
		self.answers = answers
	}

	func readerText(atLink link: String) async throws -> String {
		requestedLinks.append(link)
		concurrentCount += 1
		largestConcurrentCount = max(largestConcurrentCount, concurrentCount)
		defer {
			concurrentCount -= 1
		}
		// Let the other reads start before this one finishes.
		await Task.yield()
		await Task.yield()
		try Task.checkCancellation()
		switch answers[link] ?? .failure(.unreadable) {
		case .text(let text):
			return text
		case .failure(let failure):
			throw failure
		}
	}
}

private let fullText = String(repeating: "This is the article's full text. ", count: 30)
private let teaser = "Subscribe to keep reading."

@MainActor @Suite struct SummarySourceGathererTests {

	@Test func pagesWithEnoughTextAreRead() async throws {
		let reader = FakePageReader(answers: ["https://a.example/1": .text(fullText)])
		let gatherer = SummarySourceGatherer(reader: reader)
		let request = SummarySourceRequest(id: key("1"), pageLink: "https://a.example/1", feedText: "Feed text.")

		let readings = try await gatherer.gather([request], pageLoading: .allowed) { _, _ in }

		#expect(readings.first?.status == .read)
		#expect(readings.first?.text == SummaryText.normalized(fullText))
		#expect(readings.first?.pageFailure == nil)
	}

	/// Decision 1: an unreadable page falls back to the feed's text, and
	/// without it the source is not read.
	@Test func unreadablePagesFallBackToTheFeedText() async throws {
		let reader = FakePageReader(answers: [
			"https://a.example/teaser": .text(teaser),
			"https://a.example/fails": .failure(.unreadable),
			"https://a.example/offline": .failure(.offline)
		])
		let gatherer = SummarySourceGatherer(reader: reader)
		let requests = [
			SummarySourceRequest(id: key("teaser"), pageLink: "https://a.example/teaser", feedText: "The feed's excerpt."),
			SummarySourceRequest(id: key("fails"), pageLink: "https://a.example/fails", feedText: "  "),
			SummarySourceRequest(id: key("offline"), pageLink: "https://a.example/offline", feedText: ""),
			SummarySourceRequest(id: key("nolink"), pageLink: nil, feedText: "Only the feed.")
		]

		let readings = try await gatherer.gather(requests, pageLoading: .allowed) { _, _ in }

		#expect(readings.map(\.status) == [.excerptOnly, .notRead, .notRead, .excerptOnly])
		#expect(readings[0].text == "The feed's excerpt.")
		#expect(readings[0].pageFailure == .unreadable)
		#expect(readings[2].pageFailure == .offline)
		#expect(readings[3].text == "Only the feed.")
		#expect(!reader.requestedLinks.contains(""))
	}

	/// Decision 10: in Low Data Mode no page is loaded.
	@Test func lowDataModeLoadsNoPages() async throws {
		let reader = FakePageReader(answers: ["https://a.example/1": .text(fullText)])
		let gatherer = SummarySourceGatherer(reader: reader)
		let requests = [
			SummarySourceRequest(id: key("1"), pageLink: "https://a.example/1", feedText: "Feed text."),
			SummarySourceRequest(id: key("2"), pageLink: "https://a.example/2", feedText: "")
		]

		let readings = try await gatherer.gather(requests, pageLoading: .lowDataMode) { _, _ in }

		#expect(reader.requestedLinks.isEmpty)
		#expect(readings.map(\.status) == [.excerptOnly, .notRead])
	}

	/// Use Reader View Text off (the default): no page is loaded, whatever
	/// the links, and every source is read from its feed text.
	@Test func feedTextOnlyLoadsNoPages() async throws {
		let reader = FakePageReader(answers: [
			"https://a.example/1": .text(fullText),
			"https://a.example/2": .text(fullText)
		])
		let gatherer = SummarySourceGatherer(reader: reader)
		let requests = [
			SummarySourceRequest(id: key("1"), pageLink: "https://a.example/1", feedText: "Feed text."),
			SummarySourceRequest(id: key("2"), pageLink: "https://a.example/2", feedText: ""),
			SummarySourceRequest(id: key("3"), pageLink: nil, feedText: fullText)
		]
		var states = [SummarySourceProgressState]()

		let readings = try await gatherer.gather(requests, pageLoading: .feedTextOnly) { _, state in
			states.append(state)
		}

		#expect(reader.requestedLinks.isEmpty)
		#expect(readings.map(\.status) == [.excerptOnly, .notRead, .excerptOnly])
		#expect(readings[0].text == "Feed text.")
		#expect(readings[2].text == SummaryText.normalized(fullText))
		#expect(!states.contains(.reading))
	}

	@Test func theSettingDecidesBeforeLowDataMode() {
		#expect(SummaryPageLoading.current(usesReaderViewText: false, isLowDataMode: false) == .feedTextOnly)
		#expect(SummaryPageLoading.current(usesReaderViewText: false, isLowDataMode: true) == .feedTextOnly)
		#expect(SummaryPageLoading.current(usesReaderViewText: true, isLowDataMode: true) == .lowDataMode)
		#expect(SummaryPageLoading.current(usesReaderViewText: true, isLowDataMode: false) == .allowed)
		#expect(SummaryPageLoading.allowed.loadsPages)
		#expect(!SummaryPageLoading.lowDataMode.loadsPages)
		#expect(!SummaryPageLoading.feedTextOnly.loadsPages)
	}

	@Test func shortFeedTextIsCounted() {
		let almost = String(repeating: "a", count: SummarySourceGatherer.minimumFeedTextLength - 1)
		let enough = String(repeating: "a", count: SummarySourceGatherer.minimumFeedTextLength)
		// White space is collapsed before counting, so padding does not help.
		let padded = almost + "   \n\n   "

		#expect(SummarySourceGatherer.minimumFeedTextLength == 600)
		#expect(counts([]) == [0, 0])
		#expect(counts([enough]) == [0, 1])
		#expect(counts([almost]) == [1, 1])
		#expect(counts(["", enough, padded, fullText]) == [2, 4])
		#expect(SummarySourceGatherer.isShortFeedText(length: 0))
		#expect(!SummarySourceGatherer.isShortFeedText(length: 600))
	}

	/// Short and total counts, as an array so they compare simply.
	private func counts(_ feedTexts: [String]) -> [Int] {
		let result = SummarySourceGatherer.shortFeedTextCount(feedTexts: feedTexts)
		return [result.shortCount, result.totalCount]
	}

	@Test func atMostFourPagesLoadAtOnceAndProgressIsReported() async throws {
		var answers = [String: FakePageReader.Answer]()
		var requests = [SummarySourceRequest]()
		for index in 0..<9 {
			let link = "https://a.example/\(index)"
			answers[link] = .text(fullText)
			requests.append(SummarySourceRequest(id: key("\(index)"), pageLink: link, feedText: ""))
		}
		let reader = FakePageReader(answers: answers)
		let gatherer = SummarySourceGatherer(reader: reader)
		var finishedCount = 0
		var readingCount = 0

		let readings = try await gatherer.gather(requests, pageLoading: .allowed) { _, state in
			switch state {
			case .reading:
				readingCount += 1
			case .finished:
				finishedCount += 1
			case .waiting:
				break
			}
		}

		#expect(readings.count == 9)
		#expect(readings.allSatisfy { $0.status == .read })
		#expect(reader.requestedLinks.count == 9)
		#expect(reader.largestConcurrentCount <= SummarySourceGatherer.maximumConcurrentReads)
		#expect(readingCount == 9)
		#expect(finishedCount == 9)
	}

	@Test func cancellationStopsTheReading() async {
		let reader = FakePageReader(answers: ["https://a.example/1": .text(fullText)])
		let gatherer = SummarySourceGatherer(reader: reader)
		let request = SummarySourceRequest(id: key("1"), pageLink: "https://a.example/1", feedText: "")

		let task = Task { @MainActor in
			try await gatherer.gather([request], pageLoading: .allowed) { _, _ in }
		}
		task.cancel()
		let result = await task.result

		#expect(throws: CancellationError.self) {
			try result.get()
		}
	}

	@Test func errorsSayWhatCouldNotBeRead() {
		let unreadable = SummarySourceReading(id: key("1"), status: .notRead, text: "", pageFailure: .unreadable)
		let offline = SummarySourceReading(id: key("2"), status: .notRead, text: "", pageFailure: .offline)
		let excerpt = SummarySourceReading(id: key("3"), status: .excerptOnly, text: "Text", pageFailure: .unreadable)
		let read = SummarySourceReading(id: key("4"), status: .read, text: "Text", pageFailure: nil)

		#expect(SummarySourceGatherer.articleError(for: unreadable) == .pageUnreadable)
		#expect(SummarySourceGatherer.articleError(for: offline) == .pageNotLoaded)
		#expect(SummarySourceGatherer.articleError(for: excerpt) == nil)
		// With only feed text allowed, an article without any says so rather
		// than blaming Reader View.
		#expect(SummarySourceGatherer.articleError(for: unreadable, pageLoading: .feedTextOnly) == .noFeedText)
		#expect(SummarySourceGatherer.articleError(for: unreadable, pageLoading: .lowDataMode) == .pageUnreadable)
		#expect(SummarySourceGatherer.articleError(for: excerpt, pageLoading: .feedTextOnly) == nil)

		#expect(SummarySourceGatherer.storyError(for: [read, excerpt, unreadable]) == nil)
		#expect(SummarySourceGatherer.storyError(for: [read, unreadable, offline]) == .notEnoughSourcesRead(readCount: 1, totalCount: 3))
	}

	@Test func shortReaderTextCountsAsUnreadable() {
		let request = SummarySourceRequest(id: key("1"), pageLink: "https://a.example/1", feedText: "")
		let almost = String(repeating: "a", count: SummarySourceGatherer.minimumReaderTextLength - 1)
		let enough = String(repeating: "a", count: SummarySourceGatherer.minimumReaderTextLength)

		#expect(SummarySourceGatherer.reading(for: request, readerText: almost, failure: nil).status == .notRead)
		#expect(SummarySourceGatherer.reading(for: request, readerText: enough, failure: nil).status == .read)
	}
}
