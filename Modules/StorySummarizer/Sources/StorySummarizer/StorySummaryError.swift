//
//  StorySummaryError.swift
//  StorySummarizer
//

import Foundation

/// Why a summary could not be made. The app turns these into messages;
/// none of them carries the API key or a request or response body.
public enum StorySummaryError: Error, Sendable, Hashable {

	/// No API key is stored. Nothing was sent.
	case noAPIKey
	/// There is nothing to summarize. Nothing was sent.
	case nothingToSummarize
	/// The request could not be built. Nothing was sent.
	case invalidRequest

	// MARK: Reading the pages (before anything is sent)

	/// Reader View could not find the article's text, and the feed has no
	/// text to fall back on. Nothing was sent.
	case pageUnreadable
	/// The article's page could not be loaded: there is no connection.
	/// Nothing was sent.
	case pageNotLoaded
	/// Only the text in the feed may be used (Use Reader View Text is off),
	/// and the feed has none for the article. No page was loaded. Nothing
	/// was sent.
	case noFeedText
	/// Fewer than two of a story's sources could be read, in full or from
	/// their feed excerpt. Nothing was sent.
	case notEnoughSourcesRead(readCount: Int, totalCount: Int)

	// MARK: Anthropic

	/// 401: the API key was not accepted.
	case invalidAPIKey
	/// 402: a billing problem with the user's Anthropic account.
	case billing
	/// 403: the key may not do this.
	case permissionDenied
	/// 404: the model does not exist or the account cannot use it.
	case modelUnavailable
	/// 429: too many requests. `retryAfter` is in seconds, when the API said.
	case rateLimited(retryAfter: TimeInterval?)
	/// 529, or an `overloaded_error`: the API is busy.
	case overloaded
	/// Another 5xx status.
	case serverError(status: Int)
	/// Another non-success status, such as 400 or 413.
	case requestRejected(status: Int)

	/// The request did not reach the service, or the connection was lost.
	case network
	/// The response could not be read.
	case invalidResponse
	/// The response was not a stream. The summarizer then asks once more
	/// without streaming; the app never sees this.
	case streamingUnavailable
	/// The model, or a safety classifier, declined to write a summary.
	case refused
	/// The reply was cut off at the output limit.
	case truncated
	/// The reply had no text, or no `LEAD:` line (design 9.3: incomplete).
	case emptyResponse

	// MARK: On the device

	/// The on-device model cannot be used right now. Nothing was sent anywhere.
	case onDeviceModelUnavailable(OnDeviceModelUnavailableReason)
	/// The text did not fit the on-device model's context window, even in parts.
	case contextWindowExceeded
	/// The model does not support a language in the request.
	case unsupportedLanguage
	/// Another failure of the on-device model.
	case onDeviceFailure

	// MARK: Private Cloud Compute

	/// Private Cloud Compute cannot be used. Nothing was sent.
	case privateCloudComputeUnavailable(PrivateCloudComputeUnavailableReason)
	/// Today's limit for Private Cloud Compute is reached. `resetDate` is
	/// when it resets, when the system says.
	case dailyLimitReached(resetDate: Date?)
	/// Another failure of Private Cloud Compute.
	case privateCloudComputeFailure
}
