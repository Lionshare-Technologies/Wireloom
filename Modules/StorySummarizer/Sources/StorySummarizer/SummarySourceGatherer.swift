//
//  SummarySourceGatherer.swift
//  StorySummarizer
//
//  Gathers the text a summary is written from (design 5.2, 6.2; decisions
//  1 and 10): each page is read with Reader View, four at a time. A page
//  that cannot be read, or gives fewer than 600 characters, falls back to
//  the feed's own text ("Excerpt only"), and without feed text the source
//  is left out ("Not read"). With Low Data Mode on, no page is loaded.
//
//  The page reading itself is the app's (`SummaryPageReader`); this is the
//  logic around it, so it can be tested with a fake reader.
//

import Foundation
import StoryKit

/// How a source's text was obtained.
public enum SummarySourceReadStatus: String, Sendable, Hashable, Codable, CaseIterable {

	/// Its page was read in Reader View.
	case read
	/// Its page could not be read, so the feed's text was used.
	case excerptOnly
	/// Neither the page nor the feed had text; the source was left out.
	case notRead

	/// Whether the source has text a summary can use.
	public var isUsable: Bool {
		self != .notRead
	}
}

/// Why a page gave no reader text.
public enum SummaryPageReadFailure: Error, Sendable, Hashable {
	/// Reader View found no article, or the page could not be fetched.
	case unreadable
	/// There is no connection.
	case offline
}

/// Reads one article page with Reader View, on the device.
@MainActor public protocol SummaryPageReader: Sendable {

	/// The reader text of the page at `link`. Throws `SummaryPageReadFailure`,
	/// or `CancellationError` when the task is cancelled.
	func readerText(atLink link: String) async throws -> String
}

/// One source to read.
public struct SummarySourceRequest: Sendable, Hashable, Identifiable {

	public let id: ArticleKey
	/// The article's page. Nil when it has no web link.
	public let pageLink: String?
	/// The feed's own text for the article, as plain text, for the fallback.
	public let feedText: String

	public init(id: ArticleKey, pageLink: String?, feedText: String) {
		self.id = id
		self.pageLink = pageLink
		self.feedText = feedText
	}
}

/// The text gathered for one source.
public struct SummarySourceReading: Sendable, Hashable {

	public let id: ArticleKey
	public let status: SummarySourceReadStatus
	/// Normalized text; empty when `status` is `.notRead`.
	public let text: String
	/// Why the page gave no reader text, when it was asked for one and did not.
	public let pageFailure: SummaryPageReadFailure?

	public init(id: ArticleKey, status: SummarySourceReadStatus, text: String, pageFailure: SummaryPageReadFailure?) {
		self.id = id
		self.status = status
		self.text = text
		self.pageFailure = pageFailure
	}
}

/// Where one source is while the sources are read.
public enum SummarySourceProgressState: Sendable, Hashable {
	/// Waiting for a free slot.
	case waiting
	/// Its page is loading.
	case reading
	/// Finished.
	case finished(SummarySourceReadStatus)
}

/// Reads sources' pages and applies the fallback.
@MainActor public struct SummarySourceGatherer {

	/// Reader text shorter than this is treated as unreadable, which is
	/// typical of a paywall teaser (design 6.2).
	nonisolated public static let minimumReaderTextLength = 600
	/// Pages loaded at once.
	nonisolated public static let maximumConcurrentReads = 4

	private let reader: any SummaryPageReader

	public init(reader: any SummaryPageReader) {
		self.reader = reader
	}

	/// The text for each request, in the same order.
	///
	/// - Parameters:
	///   - requests: The sources to read.
	///   - isLowDataMode: When true, no page is loaded and the feed's text is used.
	///   - onProgress: Called on the main actor each time a source's state changes.
	/// - Throws: `CancellationError` when the task is cancelled.
	public func gather(_ requests: [SummarySourceRequest], isLowDataMode: Bool, onProgress: (ArticleKey, SummarySourceProgressState) -> Void) async throws -> [SummarySourceReading] {
		var readings = [SummarySourceReading?](repeating: nil, count: requests.count)
		var pageIndices = [Int]()
		for (index, request) in requests.enumerated() {
			if isLowDataMode || request.pageLink == nil {
				let feedReading = Self.reading(for: request, readerText: nil, failure: nil)
				readings[index] = feedReading
				onProgress(request.id, .finished(feedReading.status))
			} else {
				pageIndices.append(index)
				onProgress(request.id, .waiting)
			}
		}

		let pageReader = reader
		try await withThrowingTaskGroup(of: PageOutcome.self) { group in
			var nextPosition = 0
			while nextPosition < pageIndices.count && nextPosition < Self.maximumConcurrentReads {
				let index = pageIndices[nextPosition]
				onProgress(requests[index].id, .reading)
				let link = requests[index].pageLink ?? ""
				group.addTask { await Self.readPage(index: index, link: link, reader: pageReader) }
				nextPosition += 1
			}
			while let outcome = try await group.next() {
				let request = requests[outcome.index]
				let pageReading = Self.reading(for: request, readerText: outcome.text, failure: outcome.failure)
				readings[outcome.index] = pageReading
				onProgress(request.id, .finished(pageReading.status))
				if nextPosition < pageIndices.count {
					let index = pageIndices[nextPosition]
					onProgress(requests[index].id, .reading)
					let link = requests[index].pageLink ?? ""
					group.addTask { await Self.readPage(index: index, link: link, reader: pageReader) }
					nextPosition += 1
				}
			}
		}
		try Task.checkCancellation()

		var result = [SummarySourceReading]()
		for (index, request) in requests.enumerated() {
			result.append(readings[index] ?? Self.reading(for: request, readerText: nil, failure: .unreadable))
		}
		return result
	}
}

public extension SummarySourceGatherer {

	/// The reading for a source, from its reader text if Reader View gave
	/// enough, otherwise from its feed text, otherwise none.
	nonisolated static func reading(for request: SummarySourceRequest, readerText: String?, failure: SummaryPageReadFailure?) -> SummarySourceReading {
		let pageText = SummaryText.normalized(readerText ?? "")
		if pageText.count >= minimumReaderTextLength {
			return SummarySourceReading(id: request.id, status: .read, text: pageText, pageFailure: nil)
		}
		let pageFailure: SummaryPageReadFailure?
		if let failure {
			pageFailure = failure
		} else if readerText != nil {
			pageFailure = .unreadable
		} else {
			pageFailure = nil
		}
		let feedText = SummaryText.normalized(request.feedText)
		if !feedText.isEmpty {
			return SummarySourceReading(id: request.id, status: .excerptOnly, text: feedText, pageFailure: pageFailure)
		}
		return SummarySourceReading(id: request.id, status: .notRead, text: "", pageFailure: pageFailure ?? .unreadable)
	}

	/// The error for an article whose text could not be gathered, or nil
	/// when there is text to summarize.
	nonisolated static func articleError(for reading: SummarySourceReading) -> StorySummaryError? {
		guard reading.status == .notRead else {
			return nil
		}
		return reading.pageFailure == .offline ? .pageNotLoaded : .pageUnreadable
	}

	/// The error for a story with fewer than two usable sources, or nil.
	nonisolated static func storyError(for readings: [SummarySourceReading]) -> StorySummaryError? {
		let usableCount = readings.count(where: { $0.status.isUsable })
		guard usableCount < SummaryScope.minimumStorySourceCount else {
			return nil
		}
		return .notEnoughSourcesRead(readCount: usableCount, totalCount: readings.count)
	}
}

private extension SummarySourceGatherer {

	struct PageOutcome: Sendable {
		let index: Int
		let text: String?
		let failure: SummaryPageReadFailure?
	}

	nonisolated static func readPage(index: Int, link: String, reader: any SummaryPageReader) async -> PageOutcome {
		do {
			let text = try await reader.readerText(atLink: link)
			return PageOutcome(index: index, text: text, failure: nil)
		} catch let failure as SummaryPageReadFailure {
			return PageOutcome(index: index, text: nil, failure: failure)
		} catch {
			return PageOutcome(index: index, text: nil, failure: .unreadable)
		}
	}
}
