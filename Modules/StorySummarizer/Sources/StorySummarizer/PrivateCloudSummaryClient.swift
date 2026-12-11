//
//  PrivateCloudSummaryClient.swift
//  StorySummarizer
//
//  STUB. Private Cloud Compute (design 9b) is specified but not built: it
//  needs the iOS 27 / macOS 27 SDK (Xcode 26.2 does not have
//  `PrivateCloudComputeLanguageModel`), and the managed entitlement
//  `com.apple.developer.private-cloud-compute`, without which the first
//  request crashes the app. Until both exist, this client sends nothing
//  and always throws `.privateCloudComputeUnavailable`.
//
//  The provider is compiled in only with the Swift compilation condition
//  `WIRELOOM_PRIVATE_CLOUD_COMPUTE` (off; see Package.swift). Without it,
//  `SummaryProviderChoice.allCases` leaves Private Cloud Compute out, so the
//  choice is never shown, stored or resolved.
//
//  To build it: set the condition, add the entitlement, and replace the body
//  of `streamedSummary(for:apiKey:)` with a `LanguageModelSession(model:
//  PrivateCloudComputeLanguageModel())` call inside `#available(iOS 27,
//  macOS 27, *)`, with `ContextOptions(reasoningLevel: .light)`, budgets from
//  `PrivateCloudComputeLanguageModel.contextSize` (see
//  `SummaryLimits.privateCloudCompute`), and errors mapped to
//  `StorySummaryError` (`quotaLimitReached` to `.dailyLimitReached`).
//

import Foundation

/// Why Private Cloud Compute cannot be used.
public enum PrivateCloudComputeUnavailableReason: Sendable, Hashable, CaseIterable {

	/// This build was made without `WIRELOOM_PRIVATE_CLOUD_COMPUTE`.
	case notBuilt
	/// The device does not support Apple Intelligence.
	case deviceNotEligible
	/// The system is older than iOS 27 or macOS 27.
	case systemTooOld
	/// The system is not ready yet.
	case notReady
	/// A reason the system added after this was written.
	case other
}

/// Whether Private Cloud Compute can be used right now.
public enum PrivateCloudComputeAvailability: Sendable, Hashable {

	case available
	case unavailable(PrivateCloudComputeUnavailableReason)

	public var isAvailable: Bool {
		self == .available
	}

	/// Nil when it is available.
	public var unavailableReason: PrivateCloudComputeUnavailableReason? {
		switch self {
		case .available:
			nil
		case .unavailable(let reason):
			reason
		}
	}
}

/// Private Cloud Compute as the app sees it.
public enum PrivateCloudComputeSupport {

	/// True only in builds made with the compilation condition
	/// `WIRELOOM_PRIVATE_CLOUD_COMPUTE`. When false, the provider is hidden.
	public static var isBuilt: Bool {
		#if WIRELOOM_PRIVATE_CLOUD_COMPUTE
		return true
		#else
		return false
		#endif
	}

	/// Stored with a summary Private Cloud Compute wrote (design 9b.3).
	public static let modelIdentifier = "apple-afm-cloud"

	/// Whether Private Cloud Compute can be used. Always unavailable until
	/// the client is built (see the note at the top of this file).
	public static var availability: PrivateCloudComputeAvailability {
		isBuilt ? .unavailable(.systemTooOld) : .unavailable(.notBuilt)
	}

	/// The context window to budget from. Apple documents 32K tokens; the
	/// built client should read `PrivateCloudComputeLanguageModel.contextSize`.
	public static let documentedContextSize = 32_768

	/// Whether today's limit is close (design 9b.3). Always false until built.
	public static var isApproachingDailyLimit: Bool {
		false
	}
}

/// STUB: the Private Cloud Compute client. It sends nothing and always
/// throws `.privateCloudComputeUnavailable`.
public struct PrivateCloudSummaryClient: StorySummaryClient {

	public init() {
	}

	public func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		throw StorySummaryError.privateCloudComputeUnavailable(PrivateCloudComputeSupport.availability.unavailableReason ?? .notBuilt)
	}
}
