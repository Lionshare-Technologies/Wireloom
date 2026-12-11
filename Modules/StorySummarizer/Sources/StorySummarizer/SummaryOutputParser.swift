//
//  SummaryOutputParser.swift
//  StorySummarizer
//
//  Reads the model's line-tagged reply as it streams in.
//

import Foundation

/// Turns streamed, line-tagged text into a `SummaryOutput`.
///
/// Tolerant by design: tags are matched without regard to case, and may be
/// preceded by list markers or Markdown emphasis ("- **LEAD:** …"); a full-width
/// colon counts as a colon. Lines without a known tag are ignored. The line
/// still being written counts as soon as its tag is complete, so a section
/// appears when its first word arrives.
///
/// Feed it pieces with `append(_:)`, or the whole text so far with
/// `update(withTextSoFar:)`; read `output` at any time.
public struct SummaryOutputParser: Sendable {

	private var committed = SummaryOutput()
	private var pendingLine = ""
	private var receivedText = ""

	public init() {
	}

	/// Everything read so far, including the line still being written.
	public var output: SummaryOutput {
		var result = committed
		Self.apply(line: pendingLine, to: &result)
		return result
	}

	/// Adds the next piece of the reply.
	public mutating func append(_ text: String) {
		guard !text.isEmpty else {
			return
		}
		receivedText += text
		pendingLine += text
		while let newlineIndex = pendingLine.firstIndex(where: { $0.isNewline }) {
			let line = String(pendingLine[..<newlineIndex])
			pendingLine = String(pendingLine[pendingLine.index(after: newlineIndex)...])
			Self.apply(line: line, to: &committed)
		}
	}

	/// For a provider that reports the whole reply so far each time. When
	/// `text` does not continue what was read before, reading starts again.
	public mutating func update(withTextSoFar text: String) {
		let previousBytes = receivedText.utf8
		if text.utf8.starts(with: previousBytes) {
			let addition = String(decoding: text.utf8.dropFirst(previousBytes.count), as: UTF8.self)
			append(addition)
		} else {
			self = SummaryOutputParser()
			append(text)
		}
	}

	/// Reads the last line and returns the finished output.
	public mutating func finish() -> SummaryOutput {
		if !pendingLine.isEmpty {
			Self.apply(line: pendingLine, to: &committed)
			pendingLine = ""
		}
		return committed
	}

	/// The output of a complete reply.
	public static func parse(_ text: String) -> SummaryOutput {
		var parser = SummaryOutputParser()
		parser.append(text)
		return parser.finish()
	}
}

extension SummaryOutputParser {

	/// The tag a line starts with and the text after it, or nil when the line
	/// has no known tag.
	static func taggedLine(_ line: String) -> (tag: SummaryLineTag, value: String)? {
		let markerCharacters = CharacterSet(charactersIn: "-*•#>_").union(.whitespaces)
		let unmarked = line.trimmingCharacters(in: .whitespaces)
		var start = unmarked.startIndex
		while start < unmarked.endIndex, let scalar = unmarked[start].unicodeScalars.first, markerCharacters.contains(scalar) {
			start = unmarked.index(after: start)
		}
		let body = unmarked[start...]
		guard let colonIndex = body.firstIndex(where: { $0 == ":" || $0 == "：" }) else {
			return nil
		}
		// Tags are short; a colon far into the line belongs to the text.
		guard body.distance(from: body.startIndex, to: colonIndex) <= maximumTagLength else {
			return nil
		}
		let tagText = body[..<colonIndex].trimmingCharacters(in: markerCharacters).uppercased()
		guard let tag = SummaryLineTag(rawValue: tagText) else {
			return nil
		}
		let valueStart = body.index(after: colonIndex)
		let emphasisCharacters = CharacterSet(charactersIn: "*").union(.whitespaces)
		let value = body[valueStart...].trimmingCharacters(in: emphasisCharacters)
		return (tag, value)
	}

	/// Room for the longest tag with some emphasis around it.
	static let maximumTagLength = 12

	static func apply(line: String, to output: inout SummaryOutput) {
		guard let tagged = taggedLine(line) else {
			return
		}
		let tag = tagged.tag
		let value = tagged.value
		if tag == .noDifference {
			output.hasNoMeaningfulDifference = true
			return
		}
		guard !value.isEmpty else {
			return
		}
		switch tag {
		case .lead:
			if output.lead == nil {
				output.lead = value
			}
		case .point:
			output.points.append(value)
		case .agree:
			output.agreements.append(value)
		case .left:
			output.left = joined(output.left, value)
		case .center:
			output.center = joined(output.center, value)
		case .right:
			output.right = joined(output.right, value)
		case .gap:
			output.gap = joined(output.gap, value)
		case .noDifference:
			break
		}
	}

	static func joined(_ existing: String?, _ value: String) -> String {
		guard let existing else {
			return value
		}
		return "\(existing) \(value)"
	}
}
