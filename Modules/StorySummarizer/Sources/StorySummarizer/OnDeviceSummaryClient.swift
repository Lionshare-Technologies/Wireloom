//
//  OnDeviceSummaryClient.swift
//  StorySummarizer
//
//  Summaries written by Apple's on-device model, through the Foundation
//  Models framework (iOS 26 and macOS 26, on devices that support Apple
//  Intelligence). Nothing here makes a network request.
//
//  The framework is newer than the oldest systems Wireloom runs on, and is
//  missing from some SDKs. So it is imported only where it exists, every
//  use of it is inside an availability check, and no type of this module
//  stores or mentions one of its types outside those checks. Because every
//  symbol used from it is newer than the deployment target, each one is
//  weakly linked, and the framework itself is then loaded weakly: the
//  module loads on macOS 15 and iOS 18, where the checks keep the code
//  from running.
//

import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Availability

/// Why the on-device model cannot be used right now.
public enum OnDeviceModelUnavailableReason: Sendable, Hashable, CaseIterable {

	/// The device does not support Apple Intelligence.
	case deviceNotSupported
	/// The system is older than iOS 26 or macOS 26.
	case systemTooOld
	/// Apple Intelligence is turned off.
	case appleIntelligenceOff
	/// The model is still downloading, or the system is preparing it.
	case modelNotReady
	/// A reason the system added after this was written.
	case other
}

/// Whether the on-device model can be used right now.
public enum OnDeviceModelAvailability: Sendable, Hashable {

	case available
	case unavailable(OnDeviceModelUnavailableReason)

	public var isAvailable: Bool {
		self == .available
	}

	/// Nil when the model is available.
	public var unavailableReason: OnDeviceModelUnavailableReason? {
		switch self {
		case .available:
			nil
		case .unavailable(let reason):
			reason
		}
	}
}

/// Apple's on-device model, as the app sees it.
public enum OnDeviceSummaryModel {

	/// Stored with a summary the on-device model wrote. The system has one
	/// on-device model and does not name its version.
	public static let modelIdentifier = "apple-system-language-model"

	/// Whether the on-device model can be used right now. This only asks
	/// the system; it is quick, loads no model and can be called from the
	/// main actor.
	public static var availability: OnDeviceModelAvailability {
		SystemOnDeviceTextGenerator().availability
	}
}

// MARK: - Client

/// Runs one prompt on the on-device model. Tests use a fake.
protocol OnDeviceTextGenerator: Sendable {

	var availability: OnDeviceModelAvailability { get }

	/// The model's reply. Throws `StorySummaryError`, `CancellationError`,
	/// or an error of the system's that `OnDeviceErrorMapping` can read.
	func text(instructions: String, prompt: String) async throws -> String

	/// The model's reply as it is written: each element is the whole text
	/// so far. Throws as `text(instructions:prompt:)` does.
	func streamedText(instructions: String, prompt: String) -> AsyncThrowingStream<String, any Error>
}

extension OnDeviceTextGenerator {

	/// For a generator that cannot stream: the whole reply as one element.
	func streamedText(instructions: String, prompt: String) -> AsyncThrowingStream<String, any Error> {
		AsyncThrowingStream<String, any Error>(bufferingPolicy: .bufferingNewest(1)) { continuation in
			let task = Task {
				do {
					let reply = try await self.text(instructions: instructions, prompt: prompt)
					continuation.yield(reply)
					continuation.finish()
				} catch {
					continuation.finish(throwing: error)
				}
			}
			continuation.onTermination = { _ in
				task.cancel()
			}
		}
	}
}

/// The on-device client. It makes no network request and ignores the API key.
public struct OnDeviceSummaryClient: StorySummaryClient {

	private let generator: any OnDeviceTextGenerator

	public init() {
		self.init(generator: SystemOnDeviceTextGenerator())
	}

	init(generator: any OnDeviceTextGenerator) {
		self.generator = generator
	}

	public func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		// A request with a Claude model was made for Anthropic. It is not run here.
		guard request.model == nil else {
			throw StorySummaryError.invalidRequest
		}
		if let reason = generator.availability.unavailableReason {
			throw StorySummaryError.onDeviceModelUnavailable(reason)
		}

		let text: String
		do {
			text = try await generator.text(instructions: request.systemPrompt, prompt: request.userMessage)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as StorySummaryError {
			throw error
		} catch {
			throw OnDeviceErrorMapping.summaryError(for: error)
		}

		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedText.isEmpty else {
			throw StorySummaryError.emptyResponse
		}
		return trimmedText
	}

	public func streamedSummary(for request: SummaryRequest, apiKey: String) -> AsyncThrowingStream<String, any Error> {
		let generator = self.generator
		return AsyncThrowingStream<String, any Error>(bufferingPolicy: .bufferingNewest(1)) { continuation in
			let task = Task {
				do {
					let text = try await Self.streamedText(for: request, generator: generator) { textSoFar in
						continuation.yield(textSoFar)
					}
					continuation.yield(text)
					continuation.finish()
				} catch {
					continuation.finish(throwing: error)
				}
			}
			continuation.onTermination = { _ in
				task.cancel()
			}
		}
	}
}

private extension OnDeviceSummaryClient {

	/// Runs `request` on `generator`, calling `onText` with the text so far,
	/// and returns the finished, trimmed reply.
	static func streamedText(for request: SummaryRequest, generator: any OnDeviceTextGenerator, onText: (String) -> Void) async throws -> String {
		// A request with a Claude model was made for Anthropic. It is not run here.
		guard request.model == nil else {
			throw StorySummaryError.invalidRequest
		}
		if let reason = generator.availability.unavailableReason {
			throw StorySummaryError.onDeviceModelUnavailable(reason)
		}

		var latestText = ""
		do {
			for try await textSoFar in generator.streamedText(instructions: request.systemPrompt, prompt: request.userMessage) {
				latestText = textSoFar
				onText(textSoFar)
			}
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as StorySummaryError {
			throw error
		} catch {
			throw OnDeviceErrorMapping.summaryError(for: error)
		}
		try Task.checkCancellation()

		let trimmedText = latestText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedText.isEmpty else {
			throw StorySummaryError.emptyResponse
		}
		return trimmedText
	}
}

// MARK: - Errors

/// Turns the on-device model's errors into `StorySummaryError`.
enum OnDeviceErrorMapping {

	/// The failures the system reports that the app tells apart.
	enum Failure: Sendable, Hashable {
		case contextWindowExceeded
		case guardrailViolation
		case refusal
		case assetsUnavailable
		case unsupportedLanguageOrLocale
		case rateLimited
		case other
	}

	static func summaryError(forFailure failure: Failure) -> StorySummaryError {
		switch failure {
		case .contextWindowExceeded:
			.contextWindowExceeded
		case .guardrailViolation, .refusal:
			.refused
		case .assetsUnavailable:
			.onDeviceModelUnavailable(.modelNotReady)
		case .unsupportedLanguageOrLocale:
			.unsupportedLanguage
		case .rateLimited:
			.rateLimited(retryAfter: nil)
		case .other:
			.onDeviceFailure
		}
	}

	/// For an error whose type this build cannot name. The system framework
	/// has changed its error types between releases (the errors of iOS 27
	/// do not exist in the iOS 26 SDK), so this reads the error's type and
	/// case names instead of its type. An error it cannot read is `.onDeviceFailure`.
	static func summaryError(for error: any Error) -> StorySummaryError {
		var names = [String(reflecting: type(of: error)), String(describing: error)]
		if let caseName = Mirror(reflecting: error).children.first?.label {
			names.append(caseName)
		}
		return summaryError(forFailure: failure(named: names.joined(separator: " ")))
	}

	/// The failure that `name` stands for. `name` holds an error's type and
	/// case names, such as "GenerationError exceededContextWindowSize" or
	/// "LanguageModelError contextSizeExceeded".
	static func failure(named name: String) -> Failure {
		let lowercasedName = name.lowercased()
		let keywords: [(String, Failure)] = [
			("contextwindow", .contextWindowExceeded),
			("contextsize", .contextWindowExceeded),
			("guardrail", .guardrailViolation),
			("refusal", .refusal),
			("assetsunavailable", .assetsUnavailable),
			("unsupportedlanguage", .unsupportedLanguageOrLocale),
			("ratelimit", .rateLimited)
		]
		for (keyword, failure) in keywords where lowercasedName.contains(keyword) {
			return failure
		}
		return .other
	}
}

// MARK: - The system's model

/// The real generator: Apple's on-device model.
struct SystemOnDeviceTextGenerator: OnDeviceTextGenerator {

	var availability: OnDeviceModelAvailability {
		#if canImport(FoundationModels)
		if #available(iOS 26.0, macOS 26.0, *) {
			return Self.availability(for: SystemLanguageModel.default.availability)
		}
		return .unavailable(.systemTooOld)
		#else
		return .unavailable(.deviceNotSupported)
		#endif
	}

	func text(instructions: String, prompt: String) async throws -> String {
		#if canImport(FoundationModels)
		if #available(iOS 26.0, macOS 26.0, *) {
			return try await Self.generatedText(instructions: instructions, prompt: prompt)
		}
		throw StorySummaryError.onDeviceModelUnavailable(.systemTooOld)
		#else
		throw StorySummaryError.onDeviceModelUnavailable(.deviceNotSupported)
		#endif
	}
}

#if canImport(FoundationModels)
@available(iOS 26.0, macOS 26.0, *)
private extension SystemOnDeviceTextGenerator {

	static func availability(for systemAvailability: SystemLanguageModel.Availability) -> OnDeviceModelAvailability {
		switch systemAvailability {
		case .available:
			return .available
		case .unavailable(.deviceNotEligible):
			return .unavailable(.deviceNotSupported)
		case .unavailable(.appleIntelligenceNotEnabled):
			return .unavailable(.appleIntelligenceOff)
		case .unavailable(.modelNotReady):
			return .unavailable(.modelNotReady)
		@unknown default:
			return .unavailable(.other)
		}
	}

	/// One prompt in a new session, so nothing carries over between stories.
	///
	/// The guardrails are the ones Apple documents for turning text the app
	/// supplies into other text, "such as summarizing a news article": with
	/// the default ones, news about violence or crime is often blocked.
	static func generatedText(instructions: String, prompt: String) async throws -> String {
		let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
		let session = LanguageModelSession(model: model, instructions: instructions)
		do {
			let response = try await session.respond(to: prompt)
			return response.content
		} catch let error as LanguageModelSession.GenerationError {
			throw OnDeviceErrorMapping.summaryError(forFailure: failure(for: error))
		}
	}

	static func failure(for error: LanguageModelSession.GenerationError) -> OnDeviceErrorMapping.Failure {
		switch error {
		case .exceededContextWindowSize:
			return .contextWindowExceeded
		case .guardrailViolation:
			return .guardrailViolation
		case .refusal:
			return .refusal
		case .assetsUnavailable:
			return .assetsUnavailable
		case .unsupportedLanguageOrLocale:
			return .unsupportedLanguageOrLocale
		case .rateLimited:
			return .rateLimited
		default:
			return .other
		}
	}
}
#endif
