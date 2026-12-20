//
//  StoryTextCleaner.swift
//  StoryKit
//

import Foundation

/// Removes text that says nothing about the event before an article is
/// compared: feed furniture in the lead (bylines, datelines, newsletter and
/// "read more" lines, update stamps) and format labels in the title
/// ("Live updates:", "Opinion |").
///
/// Without it, two unrelated articles from outlets with the same habits
/// share words such as "subscribe", "newsletter" or "staff writer", and
/// names such as the outlet's own.
enum StoryTextCleaner {

	/// The title without a leading format label.
	static func cleanedTitle(_ title: String) -> String {
		let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
		guard let end = Patterns.shared.titleLabel?.endOfMatch(atStartOf: text) else {
			return text
		}
		let remainder = text[end...].trimmingCharacters(in: .whitespacesAndNewlines)
		// A title that is only a label ("Live updates") keeps its words.
		return remainder.isEmpty ? text : remainder
	}

	/// True for a title that marks a digest of several events, such as
	/// "Morning briefing: …", "What we're watching today", "Live updates:
	/// Monday's top stories" or "The Ledger Morning: Tuesday". A live blog
	/// about one event ("Live updates: Quake hits Peru") is not a digest.
	static func isDigestTitle(_ title: String) -> Bool {
		var text = title.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
		if let end = Patterns.shared.liveLabel?.endOfMatch(atStartOf: text) {
			text = String(text[end...])
		}
		return Patterns.shared.digest?.matches(text) ?? false
	}

	/// For tests: every pattern compiled.
	static var patternsAreValid: Bool {
		Patterns.shared.compiledAll
	}

	/// The lead without bylines, datelines and boilerplate sentences.
	static func cleanedLeadText(_ leadText: String) -> String {
		var text = leadText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else {
			return text
		}

		// Furniture at the start can come in any order ("Updated 9:15 a.m.
		// By Mara Quint LISBON -"), so strip until nothing more matches.
		var stripped = true
		while stripped && !text.isEmpty {
			stripped = false
			for pattern in Patterns.shared.leading {
				if let end = pattern.endOfMatch(atStartOf: text), end > text.startIndex {
					text = String(text[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
					stripped = true
				}
			}
		}

		let sentences = splitIntoSentences(text)
		let kept = sentences.filter { !isBoilerplate($0) }
		return kept.joined(separator: " ")
	}
}

private extension StoryTextCleaner {

	/// Compiled once. `NSRegularExpression` is immutable and safe to use
	/// from any thread.
	final class Patterns: @unchecked Sendable {

		static let shared = Patterns()

		/// "Live updates:", "LIVE:", "Opinion |", "Morning briefing -", "Watch:", "Analysis:".
		let titleLabel = Patterns.compile(#"(live( updates| blog| coverage)?|latest|breaking( news)?|opinion|analysis|editorial|commentary|watch|video|listen|podcast|explainer|factbox|fact check|update[d]?|(morning|evening|daily|weekend) (briefing|brief|digest|update|wrap)|briefing|newsletter)\s*[:|–—-]\s*"#, caseInsensitive: true)

		let liveLabel = Patterns.compile(#"(live( updates| blog| coverage)?|latest)\s*[:|–—-]\s*"#, caseInsensitive: true)

		let digest = Patterns.compile(#"^(morning|evening|daily|weekend|weekly|news) (briefing|brief|digest|roundup|round-up|wrap|newsletter)\b|^(briefing|digest|roundup|round-up|newsletter)\s*([:|–—-]|$)|\btop (stories|headlines)\b|^what (we're|we are|to) watch(ing)?\b|^what (happened|you need to know|you missed)( today| this week)?\b|^the latest$|^the [\p{L}-]+ (morning|evening)\b"#, caseInsensitive: true)

		let leading: [NSRegularExpression] = [
			// "Updated 3:42 p.m." / "Published 9 March 2026" / "Last updated: 10:05 GMT"
			Patterns.compile(#"(?i:(last )?updated|published|posted)\s*:?\s*([0-9]{1,2}[:.][0-9]{2}\s*([ap]\.?m\.?)?(\s*[A-Z]{2,4})?|[0-9]{1,2}\s+[A-Z][a-z]+(\s+[0-9]{4})?|[A-Z][a-z]+\s+[0-9]{1,2}(,\s*[0-9]{4})?)[ ,.;|–—-]*"#),
			// "Listen to this article" / "Listen to this story (4 min)"
			Patterns.compile(#"(?i:listen to this (article|story)|reading time)[^.A-Z]*[.:]?"#),
			// "By Mara Quint, Staff Writer" / "By Mara Quint and Leo Hart |"
			Patterns.compile(#"By\s+([A-Z][\p{L}'.-]*\s+){0,3}[A-Z][\p{L}'.-]*(\s+(and|&)\s+([A-Z][\p{L}'.-]*\s+){0,3}[A-Z][\p{L}'.-]*)?(\s*,\s*([A-Z][\p{L}]*\s+){0,3}(Writer|Reporter|Correspondent|Editor|Staff|Desk|Contributor)\b)?\s*[,|:–—-]?"#),
			// "LISBON (Quarry Gazette) -" / "NEW YORK, March 3 —": a place in capitals, then a dash.
			Patterns.compile(#"\p{Lu}[\p{Lu}.'-]+(\s+\p{Lu}[\p{Lu}.'-]+){0,3}(,\s*[\p{L}0-9 .]{1,30}?)?(\s*\([^)]{1,40}\))?\s*(—|–|--?)\s+"#)
		].compactMap { $0 }

		var compiledAll: Bool {
			titleLabel != nil && liveLabel != nil && digest != nil && leading.count == 4
		}

		/// The patterns are constants, checked by the tests; one that failed
		/// to compile would match nothing.
		static func compile(_ pattern: String, caseInsensitive: Bool = false) -> NSRegularExpression? {
			let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
			return try? NSRegularExpression(pattern: pattern, options: options)
		}
	}

	/// Sentences that mark the lead as feed furniture rather than news.
	static let boilerplateMarkers = [
		"subscribe to", "subscribe now", "subscribe for", "subscribe here", "sign up for our", "sign up to our",
		"sign up here", "newsletter", "read more", "read the full", "continue reading", "first appeared",
		"originally published", "click here", "all rights reserved", "©", "listen to this", "follow us on",
		"download our app", "support our journalism", "photo:", "photograph:", "image:", "credit:"
	]

	static func splitIntoSentences(_ text: String) -> [String] {
		var sentences = [String]()
		var current = ""
		let characters = Array(text)
		for (index, character) in characters.enumerated() {
			current.append(character)
			guard character == "." || character == "!" || character == "?" else {
				continue
			}
			let nextIndex = index + 1
			guard nextIndex == characters.count || characters[nextIndex].isWhitespace else {
				continue
			}
			sentences.append(current.trimmingCharacters(in: .whitespaces))
			current = ""
		}
		let remainder = current.trimmingCharacters(in: .whitespaces)
		if !remainder.isEmpty {
			sentences.append(remainder)
		}
		return sentences
	}

	static func isBoilerplate(_ sentence: String) -> Bool {
		let lowercased = sentence.lowercased()
		return boilerplateMarkers.contains { lowercased.contains($0) }
	}
}

private extension NSRegularExpression {

	/// Where a match anchored at the start of `text` ends, if there is one.
	func endOfMatch(atStartOf text: String) -> String.Index? {
		let range = NSRange(text.startIndex..., in: text)
		guard let match = firstMatch(in: text, options: [.anchored], range: range), let matchRange = Range(match.range, in: text) else {
			return nil
		}
		return matchRange.upperBound
	}

	func matches(_ text: String) -> Bool {
		firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) != nil
	}
}
