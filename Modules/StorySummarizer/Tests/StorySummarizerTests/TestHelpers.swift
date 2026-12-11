//
//  TestHelpers.swift
//  StorySummarizerTests
//

import Foundation
import Synchronization
import Testing
import StoryKit
@testable import StorySummarizer

/// A fixed "now", so tests never depend on the clock.
let referenceDate = Date(timeIntervalSinceReferenceDate: 800_000_000)

func hoursBefore(_ hours: Double, _ date: Date = referenceDate) -> Date {
	date.addingTimeInterval(-hours * 60 * 60)
}

func makeMember(_ articleID: String, feedID: String, title: String = "Headline", leadText: String = "", date: Date = hoursBefore(1), accountID: String = "account-1") -> StoryMember {
	StoryMember(accountID: accountID, articleID: articleID, feedID: feedID, title: title, leadText: leadText, language: "en", date: date)
}

/// An article with text read for it (`.read`), unless told otherwise.
func makeArticle(_ sourceName: String, positionID: String? = nil, headline: String = "Headline", leadText: String = "Lead text.", bodyText: String = "The body text of the article.", readStatus: SummarySourceReadStatus = .read, date: Date = hoursBefore(1)) -> SummaryArticle {
	let label = positionID.map { LeanLabel(axisID: LeanAxis.political5ID, positionID: $0) }
	return SummaryArticle(sourceName: sourceName, leanLabel: label, headline: headline, leadText: leadText, date: date, bodyText: bodyText, readStatus: readStatus)
}

func label(_ positionID: String) -> LeanLabel {
	LeanLabel(axisID: LeanAxis.political5ID, positionID: positionID)
}

func key(_ articleID: String) -> ArticleKey {
	ArticleKey(accountID: "account-1", articleID: articleID)
}

/// A reply in the line-tagged format.
let articleReply = "LEAD: The bank raised rates.\nPOINT: Rates rose by half a point.\nPOINT: Inflation is high."
let storyReply = "LEAD: The bank raised rates.\nAGREE: Rates rose.\nLEFT: Left sources stress jobs.\nRIGHT: Right sources stress prices."

/// A client that records what it is asked and answers with a fixed result,
/// or with one result after another (the last one again when they run out).
/// It cannot stream, so it uses the protocol's one-piece stream.
final class FakeSummaryClient: StorySummaryClient {

	struct Call: Sendable {
		let request: SummaryRequest
		let apiKey: String
	}

	private let results: [Result<String, StorySummaryError>]
	private let recordedCalls = Mutex<[Call]>([])

	init(result: Result<String, StorySummaryError>) {
		self.results = [result]
	}

	init(results: [Result<String, StorySummaryError>]) {
		self.results = results
	}

	var calls: [Call] {
		recordedCalls.withLock { $0 }
	}

	func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		let callIndex = recordedCalls.withLock { calls in
			calls.append(Call(request: request, apiKey: apiKey))
			return calls.count - 1
		}
		guard let result = callIndex < results.count ? results[callIndex] : results.last else {
			throw StorySummaryError.emptyResponse
		}
		return try result.get()
	}
}

/// A client that streams a reply in pieces, or fails its stream with an
/// error, and answers one-piece requests with `wholeReply`.
final class FakeStreamingClient: StorySummaryClient {

	private let pieces: [String]
	private let streamError: StorySummaryError?
	private let wholeReply: String
	private let counts = Mutex<(streamed: Int, whole: Int)>((0, 0))

	init(pieces: [String], streamError: StorySummaryError? = nil, wholeReply: String = articleReply) {
		self.pieces = pieces
		self.streamError = streamError
		self.wholeReply = wholeReply
	}

	var streamedCallCount: Int {
		counts.withLock { $0.streamed }
	}

	var wholeCallCount: Int {
		counts.withLock { $0.whole }
	}

	func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		counts.withLock { $0.whole += 1 }
		return wholeReply
	}

	func streamedSummary(for request: SummaryRequest, apiKey: String) -> AsyncThrowingStream<String, any Error> {
		counts.withLock { $0.streamed += 1 }
		let pieces = self.pieces
		let streamError = self.streamError
		return AsyncThrowingStream<String, any Error> { continuation in
			var textSoFar = ""
			for piece in pieces {
				textSoFar += piece
				continuation.yield(textSoFar)
			}
			if let streamError {
				continuation.finish(throwing: streamError)
			} else {
				continuation.finish()
			}
		}
	}
}

/// Collects the events a summarizer reports.
@MainActor final class EventRecorder {

	private(set) var events = [SummaryGenerationEvent]()

	var handler: SummaryEventHandler {
		{ [weak self] event in
			self?.events.append(event)
		}
	}

	var writtenTexts: [String] {
		events.compactMap { event in
			if case .writing(let text) = event {
				return text
			}
			return nil
		}
	}

	var condensingEvents: [SummaryGenerationEvent] {
		events.filter { event in
			if case .condensing = event {
				return true
			}
			return false
		}
	}
}

/// The JSON object a request's body holds.
func jsonObject(_ data: Data?) throws -> [String: Any] {
	let bodyData = try #require(data)
	let object = try JSONSerialization.jsonObject(with: bodyData)
	return try #require(object as? [String: Any])
}
