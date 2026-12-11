//
//  ArticleCoverageSection+Summary.swift
//  Wireloom
//
//  The one AI summary link in the article Coverage section, as its first
//  line: "Summarize Story" when no story summary is stored, "Show Story
//  Summary" when one is (design 3.3). It opens the native AI Summary panel
//  on Story. The line is absent when summaries are Disabled. The summary
//  itself is never drawn in the web view.
//

import Foundation
import RSCore
import StoryKit

extension ArticleCoverageSection {

	/// The Coverage section's summary link.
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

	/// True when `url` is the Coverage section's summary link.
	static func isSummarizeLink(_ url: URL) -> Bool {
		isCoverageLink(url) && url.host()?.lowercased() == summarizeLinkHost
	}

	/// The summary link for a story's Coverage section. Nil when summaries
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

	static func summaryLinkHTML(for summaryLink: SummaryLink) -> String {
		let href = summaryLink.link.escapingSpecialXMLCharacters
		let title = summaryLink.title.escapingSpecialXMLCharacters
		return "<p class=\"wl-ai-link\"><a href=\"\(href)\">\(title)</a></p>"
	}

	// MARK: - CSS

	/// Added to the section's CSS. `#coverage` stands for the section's ID.
	/// The link itself keeps the theme's own link style.
	static let summaryLayoutCSS = """
	#coverage .wl-ai-link { margin: 0 0 0.75em 0; padding: 0; }
	"""
}
