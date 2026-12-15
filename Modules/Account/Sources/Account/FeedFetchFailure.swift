//
//  FeedFetchFailure.swift
//  Account
//
//  Wireloom: why the latest download of a feed failed, when the failure was
//  not an HTTP status (that is `Feed.lastResponseCode`). Stored per feed in
//  `FeedSettingsDatabase`, column `lastFetchFailure`, as the raw value.
//  Shown by the Subscriptions screen (Technotes/SubscriptionsHealth.md).
//

import Foundation

public enum FeedFetchFailure: String, Sendable, CaseIterable {
	/// The server's name could not be found.
	case hostNotFound
	/// The connection timed out.
	case timedOut
	/// The server could not be connected to, or the connection was lost.
	case cannotConnect
	/// A secure connection could not be made.
	case secureConnectionFailed
	/// The download was not a feed that could be read.
	case unreadable
	/// Any other failure.
	case other

	/// The failure for a download error. Nil when the error says nothing about
	/// the feed: the download was cancelled, or the device is offline.
	init?(downloadError error: NSError) {
		guard error.domain == NSURLErrorDomain else {
			self = .other
			return
		}
		switch error.code {
		case NSURLErrorCancelled, NSURLErrorNotConnectedToInternet:
			return nil
		case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
			self = .hostNotFound
		case NSURLErrorTimedOut:
			self = .timedOut
		case NSURLErrorCannotConnectToHost, NSURLErrorNetworkConnectionLost:
			self = .cannotConnect
		case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateUntrusted,
			NSURLErrorServerCertificateHasUnknownRoot, NSURLErrorServerCertificateNotYetValid, NSURLErrorClientCertificateRejected,
			NSURLErrorClientCertificateRequired:
			self = .secureConnectionFailed
		case NSURLErrorCannotParseResponse, NSURLErrorCannotDecodeContentData, NSURLErrorCannotDecodeRawData:
			self = .unreadable
		default:
			self = .other
		}
	}
}
