//
//  ArticleCoverageSection+Summary.swift
//  Wireloom
//
//  The buttons under the Coverage section's plot: Show Details for a story
//  with a coverage gap, and the one AI summary button, "Summarize Story" when
//  no story summary is stored and "Show Story Summary" when one is (design
//  3.3). The summary button opens the native AI Summary panel on Story, and
//  is absent when summaries are Disabled. The summary itself is never drawn
//  in the web view.
//

import Foundation
import RSCore
import StoryKit

extension ArticleCoverageSection {

	/// The Coverage section's summary button.
	struct SummaryLink: Hashable, Sendable {
		let title: String
		let link: String
	}

	private static let summarizeLinkHost = "summarize"

	// MARK: - Links

	/// The link that opens the AI Summary panel on the story of the article being read.
	static var summarizeLink: String {
		"\(linkScheme)://\(summarizeLinkHost)"
	}

	/// True when `url` is the Coverage section's summary button.
	static func isSummarizeLink(_ url: URL) -> Bool {
		isCoverageLink(url) && url.host()?.lowercased() == summarizeLinkHost
	}

	/// The summary button for a story's Coverage section. Nil when summaries
	/// are Disabled. Reads only the local database; never starts a request.
	static func summaryLink(for story: Story) -> SummaryLink? {
		let controller = StorySummaryController.shared
		guard controller.isEnabled else {
			return nil
		}
		let hasStoredSummary = controller.hasStoredStorySummary(storyID: story.id)
		let title = hasStoredSummary ? StorySummaryStrings.showStorySummaryTitle : StorySummaryStrings.summarizeStoryTitle
		return SummaryLink(title: title, link: summarizeLink)
	}

	// MARK: - HTML

	/// The row of buttons, or an empty string when there is none. Show Details comes first and
	/// is the tinted one; the summary button is tinted when it stands alone.
	static func buttonsHTML(summaryLink: SummaryLink?, showsGapDetails: Bool) -> String {
		var buttons = [String]()
		if showsGapDetails {
			buttons.append("<a id=\"\(gapDetailsElementID)\" class=\"wl-button\" href=\"\(gapLink.escapingSpecialXMLCharacters)\">\(detailsGlyph)<span>\(CoverageGapStrings.showDetailsTitle.escapingSpecialXMLCharacters)</span></a>")
		}
		if let summaryLink {
			let buttonClass = showsGapDetails ? "wl-button wl-button-plain" : "wl-button"
			buttons.append("<a class=\"\(buttonClass)\" href=\"\(summaryLink.link.escapingSpecialXMLCharacters)\">\(summaryGlyph)<span>\(summaryLink.title.escapingSpecialXMLCharacters)</span></a>")
		}
		guard !buttons.isEmpty else {
			return ""
		}
		return "<p class=\"wl-buttons\">" + buttons.joined(separator: " ") + "</p>"
	}

	/// A half-filled circle, for Show Details.
	private static let detailsGlyph = "<svg class=\"wl-glyph\" viewBox=\"0 0 24 24\" aria-hidden=\"true\"><circle cx=\"12\" cy=\"12\" r=\"8.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\"/><path d=\"M12 3.5a8.5 8.5 0 0 0 0 17z\" fill=\"currentColor\"/></svg>"

	/// Two sparkles, for the summary button.
	private static let summaryGlyph = "<svg class=\"wl-glyph\" viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M10 3l2 6.2L18 11l-6 1.8L10 19l-2-6.2L2 11l6-1.8zM19 14l.9 2.6 2.6.9-2.6.9L19 21l-.9-2.6-2.6-.9 2.6-.9z\" fill=\"currentColor\"/></svg>"
}
