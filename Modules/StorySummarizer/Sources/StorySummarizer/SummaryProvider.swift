//
//  SummaryProvider.swift
//  StorySummarizer
//

import Foundation

/// Who writes a summary. The raw value is what is stored with a summary.
public enum SummaryProvider: String, CaseIterable, Sendable, Hashable {

	/// Apple's on-device model. Nothing leaves the device.
	case onDevice = "apple-on-device"
	/// Apple's larger model on Private Cloud Compute. Only in builds made
	/// with `WIRELOOM_PRIVATE_CLOUD_COMPUTE` (see `PrivateCloudComputeSupport`).
	case privateCloudCompute = "apple-private-cloud-compute"
	/// Claude, through the Anthropic API, with the user's own key.
	/// Summaries stored before providers were recorded were all Claude's,
	/// and the stories database reads them with this same identifier.
	case claude = "anthropic"
}

/// How the user wants summaries written. The raw value is what is stored
/// in the user's settings.
///
/// `allCases` lists only the choices this build can offer, in the order the
/// settings show them: Local, Private Cloud Compute (only when
/// `PrivateCloudComputeSupport.isBuilt`), Claude, Disabled.
public enum SummaryProviderChoice: String, CaseIterable, Sendable, Hashable {

	/// On this device, with Apple's on-device model.
	case local
	/// With Apple's larger model on Private Cloud Compute.
	case privateCloudCompute
	/// With Claude, through the Anthropic API.
	case claude
	/// No summaries.
	case disabled

	/// The choices this build offers. Private Cloud Compute is left out
	/// unless the build was made with `WIRELOOM_PRIVATE_CLOUD_COMPUTE`: a
	/// build without its entitlement would crash on the first request.
	public static var allCases: [SummaryProviderChoice] {
		if PrivateCloudComputeSupport.isBuilt {
			return [.local, .privateCloudCompute, .claude, .disabled]
		}
		return [.local, .claude, .disabled]
	}

	/// The provider this choice asks for. Nil when summaries are off.
	public var provider: SummaryProvider? {
		switch self {
		case .local:
			.onDevice
		case .privateCloudCompute:
			.privateCloudCompute
		case .claude:
			.claude
		case .disabled:
			nil
		}
	}

	/// Whether a summary with this choice sends text off the device when the
	/// user presses Summarize.
	public var sendsTextOffDevice: Bool {
		self == .privateCloudCompute || self == .claude
	}

	/// Whether the Reading Limits settings apply to this choice. They apply
	/// to the two cloud providers only; on the device the model's context
	/// window decides (design 9.2).
	public var usesReadingLimits: Bool {
		sendsTextOffDevice
	}

	/// The choice in effect until the user makes one: on the device when
	/// its model can be used, otherwise Claude. Neither sends anything by
	/// itself: the on-device model never does, and Claude needs a key and
	/// a press on Summarize. Private Cloud Compute is never chosen for the user.
	public static func standard(isOnDeviceModelAvailable: Bool) -> SummaryProviderChoice {
		isOnDeviceModelAvailable ? .local : .claude
	}

	/// The choice in effect.
	///
	/// - Parameters:
	///   - storedChoice: The stored raw value of a choice the user made, if
	///     any. A stored choice this build does not offer is ignored.
	///   - legacyIsEnabled: The earlier on/off setting, if the user ever
	///     changed it. On becomes Claude and off becomes Disabled.
	///   - isOnDeviceModelAvailable: Whether the on-device model can be
	///     used now. It matters, and is worked out, only when the user has
	///     chosen nothing.
	public static func resolved(storedChoice: String?, legacyIsEnabled: Bool?, isOnDeviceModelAvailable: @autoclosure () -> Bool) -> SummaryProviderChoice {
		if let storedChoice, let choice = SummaryProviderChoice(rawValue: storedChoice), allCases.contains(choice) {
			return choice
		}
		if let legacyIsEnabled {
			return legacyIsEnabled ? .claude : .disabled
		}
		return standard(isOnDeviceModelAvailable: isOnDeviceModelAvailable())
	}
}
