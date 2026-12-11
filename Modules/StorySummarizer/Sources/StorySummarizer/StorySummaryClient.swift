//
//  StorySummaryClient.swift
//  StorySummarizer
//

import Foundation
import RSWeb

/// One summary request, ready to send.
public struct SummaryRequest: Sendable, Hashable {

	/// The Claude model to ask. Nil in a request for one of Apple's models,
	/// which are the only ones of their kind; the Anthropic client sends
	/// nothing for a request without a model.
	public let model: SummaryModel?
	public let systemPrompt: String
	public let userMessage: String
	public let maximumOutputTokens: Int
	/// The API's `output_config.effort`. Summaries are a short, simple task.
	public let effort: String

	public init(model: SummaryModel?, systemPrompt: String, userMessage: String, maximumOutputTokens: Int = SummaryLimits.cloudOutputTokens, effort: String = "low") {
		self.model = model
		self.systemPrompt = systemPrompt
		self.userMessage = userMessage
		self.maximumOutputTokens = maximumOutputTokens
		self.effort = effort
	}
}

/// Takes a summary request and returns the summary's text: from the
/// Anthropic API (`AnthropicMessagesClient`), from the model on this device
/// (`OnDeviceSummaryClient`), or from Private Cloud Compute
/// (`PrivateCloudSummaryClient`, a stub). Tests use a fake.
public protocol StorySummaryClient: Sendable {

	/// The whole reply at once. `apiKey` is used only by the Anthropic
	/// client. Throws `StorySummaryError`, or `CancellationError` when the
	/// task is cancelled.
	func summary(for request: SummaryRequest, apiKey: String) async throws -> String

	/// The reply as it is written. Each element is the whole text so far,
	/// not just the new part. The stream ends when the reply is complete, and
	/// throws as `summary(for:apiKey:)` does. Ending the iteration cancels
	/// the request. Clients that cannot stream use the default, which
	/// gives the whole reply as one element.
	func streamedSummary(for request: SummaryRequest, apiKey: String) -> AsyncThrowingStream<String, any Error>
}

public extension StorySummaryClient {

	func streamedSummary(for request: SummaryRequest, apiKey: String) -> AsyncThrowingStream<String, any Error> {
		AsyncThrowingStream<String, any Error>(bufferingPolicy: .bufferingNewest(1)) { continuation in
			let task = Task {
				do {
					let text = try await self.summary(for: request, apiKey: apiKey)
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

/// The real client: `POST /v1/messages` to the Anthropic API, streamed with
/// server-sent events, or in one piece.
///
/// The key goes only into the `x-api-key` header. Nothing here logs, prints
/// or stores the key, the request body or the response body.
public struct AnthropicMessagesClient: StorySummaryClient {

	static let endpoint = "https://api.anthropic.com/v1/messages"
	static let apiVersion = "2026-10-21"
	/// Lets the API run a request a safety classifier declined again on a
	/// model chosen by the API, within the same call.
	static let serverSideFallbackBeta = "server-side-fallback-2026-07-01"
	/// For a stream, the longest wait for the next bytes.
	static let requestTimeout: TimeInterval = 90.0
	/// The most of an error response that is read.
	static let maximumErrorBodySize = 64 * 1024
	/// The most of a response that is read when it is not a stream.
	static let maximumBodySize = 4 * 1024 * 1024

	private let session: URLSession

	public init(session: URLSession = URLSession.makeWebserviceSession()) {
		self.session = session
	}

	public func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		let urlRequest = try Self.urlRequest(for: request, apiKey: apiKey)

		let result: (Data, URLResponse)
		do {
			result = try await session.data(for: urlRequest)
		} catch let error as URLError where error.code == .cancelled {
			throw CancellationError()
		} catch is URLError {
			throw StorySummaryError.network
		}

		let (data, response) = result
		guard let httpResponse = response as? HTTPURLResponse else {
			throw StorySummaryError.invalidResponse
		}
		let retryAfter = httpResponse.value(forHTTPHeaderField: HTTPResponseHeader.retryAfter)
		return try Self.summaryText(fromBody: data, statusCode: httpResponse.statusCode, retryAfterHeader: retryAfter)
	}

	public func streamedSummary(for request: SummaryRequest, apiKey: String) -> AsyncThrowingStream<String, any Error> {
		let session = self.session
		return AsyncThrowingStream<String, any Error>(bufferingPolicy: .bufferingNewest(1)) { continuation in
			let task = Task {
				do {
					try await Self.stream(request, apiKey: apiKey, session: session) { text in
						continuation.yield(text)
					}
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

// MARK: - Streaming

extension AnthropicMessagesClient {

	/// Sends `request` with `"stream": true` and calls `onText` with the
	/// whole text so far each time it grows.
	static func stream(_ request: SummaryRequest, apiKey: String, session: URLSession, onText: (String) -> Void) async throws {
		let urlRequest = try Self.urlRequest(for: request, apiKey: apiKey, streams: true)

		let result: (URLSession.AsyncBytes, URLResponse)
		do {
			result = try await session.bytes(for: urlRequest)
		} catch let error as URLError where error.code == .cancelled {
			throw CancellationError()
		} catch is URLError {
			throw StorySummaryError.network
		}

		let (bytes, response) = result
		guard let httpResponse = response as? HTTPURLResponse else {
			bytes.task.cancel()
			throw StorySummaryError.invalidResponse
		}
		let statusCode = httpResponse.statusCode
		guard (200...299).contains(statusCode) else {
			let body = (try? await collectedBody(bytes, limit: maximumErrorBodySize)) ?? Data()
			let retryAfter = httpResponse.value(forHTTPHeaderField: HTTPResponseHeader.retryAfter)
			throw error(forStatusCode: statusCode, body: body, retryAfterHeader: retryAfter)
		}

		let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
		guard contentType.contains("text/event-stream") else {
			// Not a stream. Read it as a whole message if it is one.
			let body = (try? await collectedBody(bytes, limit: maximumBodySize)) ?? Data()
			let wholeText = try wholeMessageText(fromBody: body, statusCode: statusCode)
			onText(wholeText)
			return
		}

		var accumulator = MessagesStreamAccumulator()
		do {
			for try await line in bytes.lines {
				if try accumulator.handle(line: line) {
					onText(accumulator.text)
				}
			}
		} catch let error as URLError where error.code == .cancelled {
			throw CancellationError()
		} catch is URLError {
			throw StorySummaryError.network
		}
		try Task.checkCancellation()
		let finalText = try accumulator.finalText()
		onText(finalText)
	}

	/// The text of a response that was not a stream. One that cannot be read
	/// as a message means streaming did not work, and the summarizer asks
	/// again without it.
	static func wholeMessageText(fromBody body: Data, statusCode: Int) throws -> String {
		do {
			return try summaryText(fromBody: body, statusCode: statusCode, retryAfterHeader: nil)
		} catch StorySummaryError.invalidResponse {
			throw StorySummaryError.streamingUnavailable
		}
	}

	static func collectedBody(_ bytes: URLSession.AsyncBytes, limit: Int) async throws -> Data {
		var data = Data()
		for try await byte in bytes {
			guard data.count < limit else {
				bytes.task.cancel()
				break
			}
			data.append(byte)
		}
		return data
	}
}

/// Reads the Messages API's server-sent events, one line at a time, and
/// collects the reply's text.
///
/// Only `data:` lines matter: each holds one JSON event with its type.
/// With a server-side fallback, the stream carries on after a `fallback`
/// block and the text continues from the declined partial, so every text
/// block counts.
struct MessagesStreamAccumulator {

	private(set) var text = ""
	private(set) var stopReason: String?
	private(set) var didStop = false
	private var blockTypes = [Int: String]()

	/// Reads one line. Returns true when the text grew. Throws for an error event.
	mutating func handle(line: String) throws -> Bool {
		guard line.hasPrefix("data:") else {
			return false
		}
		let payload = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
		guard let event = try? JSONDecoder().decode(StreamEvent.self, from: Data(payload.utf8)) else {
			return false
		}

		switch event.type {
		case "content_block_start":
			guard let index = event.index, let block = event.contentBlock else {
				return false
			}
			blockTypes[index] = block.type
			guard block.type == "text", let blockText = block.text, !blockText.isEmpty else {
				return false
			}
			text += blockText
			return true
		case "content_block_delta":
			guard let index = event.index, blockTypes[index] == "text", let delta = event.delta, delta.type == "text_delta", let deltaText = delta.text, !deltaText.isEmpty else {
				return false
			}
			text += deltaText
			return true
		case "message_delta":
			if let reason = event.delta?.stopReason {
				stopReason = reason
			}
			return false
		case "message_stop":
			didStop = true
			return false
		case "error":
			throw Self.error(forStreamErrorType: event.error?.type)
		default:
			return false
		}
	}

	/// The reply's text once the stream has ended, or the error it stands for.
	func finalText() throws -> String {
		// Check the stop reason before the text: a declined request has no usable text.
		if stopReason == "refusal" {
			throw StorySummaryError.refused
		}
		if stopReason == "max_tokens" {
			throw StorySummaryError.truncated
		}
		// A stream that ended without saying so lost its connection.
		guard didStop || stopReason != nil else {
			throw StorySummaryError.network
		}
		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedText.isEmpty else {
			throw StorySummaryError.emptyResponse
		}
		return trimmedText
	}

	static func error(forStreamErrorType type: String?) -> StorySummaryError {
		switch type {
		case "overloaded_error":
			.overloaded
		case "rate_limit_error":
			.rateLimited(retryAfter: nil)
		case "authentication_error":
			.invalidAPIKey
		case "billing_error":
			.billing
		case "permission_error":
			.permissionDenied
		case "not_found_error":
			.modelUnavailable
		case "invalid_request_error":
			.requestRejected(status: HTTPResponseCode.badRequest)
		default:
			.serverError(status: 500)
		}
	}
}

struct StreamEvent: Decodable {

	struct ContentBlock: Decodable {
		let type: String
		let text: String?
	}

	struct Delta: Decodable {
		let type: String?
		let text: String?
		let stopReason: String?

		enum CodingKeys: String, CodingKey {
			case type
			case text
			case stopReason = "stop_reason"
		}
	}

	struct ErrorDetails: Decodable {
		let type: String
	}

	let type: String
	let index: Int?
	let contentBlock: ContentBlock?
	let delta: Delta?
	let error: ErrorDetails?

	enum CodingKeys: String, CodingKey {
		case type
		case index
		case contentBlock = "content_block"
		case delta
		case error
	}
}

// MARK: - Request and response

extension AnthropicMessagesClient {

	static func urlRequest(for request: SummaryRequest, apiKey: String, streams: Bool = false) throws -> URLRequest {
		// A request without a Claude model was made for one of Apple's models. It is never sent.
		guard let model = request.model, let url = URL(string: endpoint) else {
			throw StorySummaryError.invalidRequest
		}
		let body = MessagesRequestBody(
			model: model.rawValue,
			maxTokens: request.maximumOutputTokens,
			system: request.systemPrompt,
			messages: [MessagesRequestBody.Message(role: "user", content: request.userMessage)],
			outputConfig: MessagesRequestBody.OutputConfig(effort: request.effort),
			fallbacks: model.supportsServerSideFallback ? "default" : nil,
			stream: streams ? true : nil
		)
		let bodyData: Data
		do {
			bodyData = try JSONEncoder().encode(body)
		} catch {
			throw StorySummaryError.invalidRequest
		}

		var urlRequest = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeout)
		urlRequest.httpMethod = HTTPMethod.post
		urlRequest.setValue("application/json", forHTTPHeaderField: HTTPRequestHeader.contentType)
		if streams {
			urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
		}
		urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
		urlRequest.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
		if model.supportsServerSideFallback {
			urlRequest.setValue(serverSideFallbackBeta, forHTTPHeaderField: "anthropic-beta")
		}
		urlRequest.httpBody = bodyData
		return urlRequest
	}

	/// The summary in a response, or the error the response stands for.
	static func summaryText(fromBody data: Data, statusCode: Int, retryAfterHeader: String?) throws -> String {
		guard (200...299).contains(statusCode) else {
			throw error(forStatusCode: statusCode, body: data, retryAfterHeader: retryAfterHeader)
		}
		guard let response = try? JSONDecoder().decode(MessagesResponseBody.self, from: data) else {
			throw StorySummaryError.invalidResponse
		}
		// Check the stop reason before reading the content: a declined request has no usable text.
		if response.stopReason == "refusal" {
			throw StorySummaryError.refused
		}
		if response.stopReason == "max_tokens" {
			throw StorySummaryError.truncated
		}

		// After a fallback, the text that counts comes after the last fallback block.
		var blocks = response.content[...]
		if let lastFallbackIndex = blocks.lastIndex(where: { $0.type == "fallback" }) {
			blocks = blocks[(lastFallbackIndex + 1)...]
		}
		let text = blocks.filter { $0.type == "text" }.compactMap(\.text).joined()
		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedText.isEmpty else {
			throw StorySummaryError.emptyResponse
		}
		return trimmedText
	}

	static func error(forStatusCode statusCode: Int, body: Data, retryAfterHeader: String?) -> StorySummaryError {
		let errorType = (try? JSONDecoder().decode(ErrorResponseBody.self, from: body))?.error.type
		if errorType == "overloaded_error" {
			return .overloaded
		}
		switch statusCode {
		case HTTPResponseCode.unauthorized:
			return .invalidAPIKey
		case HTTPResponseCode.paymentRequired:
			return .billing
		case HTTPResponseCode.forbidden:
			return .permissionDenied
		case HTTPResponseCode.notFound:
			return .modelUnavailable
		case HTTPResponseCode.tooManyRequests:
			let retryAfter = retryAfterHeader.flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
			return .rateLimited(retryAfter: retryAfter)
		case 529:
			return .overloaded
		case 500...599:
			return .serverError(status: statusCode)
		default:
			return .requestRejected(status: statusCode)
		}
	}
}

// MARK: - Wire formats

struct MessagesRequestBody: Encodable {

	struct Message: Encodable {
		let role: String
		let content: String
	}

	struct OutputConfig: Encodable {
		let effort: String
	}

	let model: String
	let maxTokens: Int
	let system: String
	let messages: [Message]
	let outputConfig: OutputConfig
	/// "default" lets the API pick the fallback model. Left out when nil.
	let fallbacks: String?
	/// True for a streamed request. Left out when nil.
	let stream: Bool?

	enum CodingKeys: String, CodingKey {
		case model
		case maxTokens = "max_tokens"
		case system
		case messages
		case outputConfig = "output_config"
		case fallbacks
		case stream
	}
}

struct MessagesResponseBody: Decodable {

	/// A content block. Only text blocks matter here; thinking and fallback
	/// blocks are read for their type and otherwise ignored.
	struct Block: Decodable {
		let type: String
		let text: String?
	}

	let content: [Block]
	let stopReason: String?

	enum CodingKeys: String, CodingKey {
		case content
		case stopReason = "stop_reason"
	}
}

struct ErrorResponseBody: Decodable {

	struct Details: Decodable {
		let type: String
	}

	let error: Details
}
