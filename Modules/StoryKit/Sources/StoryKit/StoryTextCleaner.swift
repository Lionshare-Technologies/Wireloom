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
public enum StoryTextCleaner {

	/// The title without a leading format label.
	public static func cleanedTitle(_ title: String) -> String {
		var text = title.trimmingCharacters(in: .whitespacesAndNewlines)
		if let range = text.range(of: titleLabelPattern, options: [.regularExpression, .caseInsensitive, .anchored]) {
			let remainder = text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
			// A title that is only a label ("Live updates") keeps its words.
			if !remainder.isEmpty {
				text = remainder
			}
		}
		return text
	}

	/// True for a title that marks a digest of several events, such as
	/// "Morning briefing: …", "What we're watching today", "Live updates:
	/// Monday's top stories" or "The Ledger Morning: Tuesday". A live blog
	/// about one event ("Live updates: Quake hits Peru") is not a digest.
	public static func isDigestTitle(_ title: String) -> Bool {
		var text = title.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{2019}", with: "'")
		if let range = text.range(of: liveLabelPattern, options: [.regularExpression, .caseInsensitive, .anchored]) {
			text = String(text[range.upperBound...])
		}
		return text.range(of: digestPattern, options: [.regularExpression, .caseInsensitive]) != nil
	}

	/// The lead without bylines, datelines and boilerplate sentences.
	public static func cleanedLeadText(_ leadText: String) -> String {
		var text = leadText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else {
			return text
		}

		// Furniture at the start can come in any order ("Updated 9:15 a.m.
		// By Mara Quint LISBON -"), so strip until nothing more matches.
		var stripped = true
		while stripped {
			stripped = false
			for pattern in leadingPatterns {
				if let range = text.range(of: pattern, options: [.regularExpression, .anchored]), !range.isEmpty {
					text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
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

	/// "Live updates:", "LIVE:", "Opinion |", "Morning briefing -", "Watch:", "Analysis:".
	static let titleLabelPattern = #"(live( updates| blog| coverage)?|latest|breaking( news)?|opinion|analysis|editorial|commentary|watch|video|listen|podcast|explainer|factbox|fact check|update[d]?|(morning|evening|daily|weekend) (briefing|brief|digest|update|wrap)|briefing|newsletter)\s*[:|–—-]\s*"#

	static let liveLabelPattern = #"(live( updates| blog| coverage)?|latest)\s*[:|–—-]\s*"#

	static let digestPattern = #"^((morning|evening|daily|weekend|weekly|news) )?(briefing|brief|digest|roundup|round-up|wrap|newsletter)\b|\btop (stories|headlines)\b|^what (we're|we are|to) watch(ing)?\b|^what (happened|you need to know|you missed)( today| this week)?\b|^the latest$|^the [\p{L}-]+ (morning|evening)\b"#

	static let leadingPatterns = [
		// "Updated 3:42 p.m." / "Published 9 March 2026" / "Last updated: 10:05 GMT"
		#"(?i:(last )?updated|published|posted)\s*:?\s*([0-9]{1,2}[:.][0-9]{2}\s*([ap]\.?m\.?)?(\s*[A-Z]{2,4})?|[0-9]{1,2}\s+[A-Z][a-z]+(\s+[0-9]{4})?|[A-Z][a-z]+\s+[0-9]{1,2}(,\s*[0-9]{4})?)[ ,.;|–—-]*"#,
		// "Listen to this article" / "Listen to this story (4 min)"
		#"(?i:listen to this (article|story)|reading time)[^.A-Z]*[.:]?"#,
		// "By Mara Quint, Staff Writer" / "By Mara Quint and Leo Hart |"
		#"By\s+([A-Z][\p{L}'.-]*\s+){0,3}[A-Z][\p{L}'.-]*(\s+(and|&)\s+([A-Z][\p{L}'.-]*\s+){0,3}[A-Z][\p{L}'.-]*)?(\s*,\s*([A-Z][\p{L}]*\s+){0,3}(Writer|Reporter|Correspondent|Editor|Staff|Desk|Contributor)\b)?\s*[,|:–—-]?"#,
		// "LISBON (Quarry Gazette) -" / "NEW YORK, March 3 —": a place in capitals, then a dash.
		#"\p{Lu}[\p{Lu}.'-]+(\s+\p{Lu}[\p{Lu}.'-]+){0,3}(,\s*[\p{L}0-9 .]{1,30}?)?(\s*\([^)]{1,40}\))?\s*(—|–|--?)\s+"#
	]

	static let boilerplateMarkers = [
		"subscribe", "sign up", "signup", "newsletter", "read more", "read the full", "continue reading",
		"first appeared", "originally published", "click here", "all rights reserved", "©", "listen to this",
		"follow us", "download our app", "support our journalism", "photo:", "photograph:", "image:", "credit:"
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
