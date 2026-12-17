//
//  ArticleCoverageSection+Rows.swift
//  Wireloom
//
//  The Coverage section's list: the All, Left, Center, Right filter, and
//  one row per source, grouped by side. A row has the source's icon, its
//  name, lean label and when it reported, and its headline; it opens the
//  source's article. The article being read is marked "Reading now" and
//  is not a link.
//
//  The filter's buttons set `data-wl-filter` on the section (main.js), and
//  the CSS shows the matching groups. The section starts on All, and stays
//  there if the script does not run.
//

import Foundation
import RSCore

extension ArticleCoverageSection {

	/// The section's attribute that says which sources are shown.
	static let filterAttribute = "data-wl-filter"
	/// The filter's value for every side.
	static let filterAll = "all"

	// MARK: - Filter

	static var allTitle: String {
		NSLocalizedString("All", comment: "Coverage section: the filter button that shows the sources of every side")
	}

	static var readingNowTitle: String {
		NSLocalizedString("Reading now", comment: "Coverage section: marks the source whose article is being read")
	}

	/// All, Left, Center and Right, each with its number of sources.
	static func filterHTML(for content: Content) -> String {
		var total = content.unlabelledEntries.count
		var buttons = [String]()
		for column in content.columns {
			total += column.entries.count
			buttons.append(filterButtonHTML(filter: column.side.rawValue, title: column.side.name, count: column.entries.count, isPressed: false))
		}
		buttons.insert(filterButtonHTML(filter: filterAll, title: allTitle, count: total, isPressed: true), at: 0)
		return "<div class=\"wl-filter\" role=\"group\">" + buttons.joined() + "</div>"
	}

	// MARK: - Groups

	static func groupsHTML(for content: Content) -> String {
		var lines = [String]()
		lines.append("<div class=\"wl-groups\">")
		for column in content.columns {
			lines.append(groupHTML(for: column, content: content))
		}
		if !content.unlabelledEntries.isEmpty {
			let heading = columnHeading(noLabelTitle, count: content.unlabelledEntries.count)
			lines.append("<div class=\"wl-group wl-group-none\">")
			lines.append("<h3 class=\"wl-group-title\"><span class=\"wl-swatch wl-swatch-hollow\" aria-hidden=\"true\"><i class=\"wl-pos-none\"></i></span><span>\(heading.escapingSpecialXMLCharacters)</span></h3>")
			lines.append(entriesHTML(for: content.unlabelledEntries))
			lines.append("</div>")
		}
		lines.append("</div>")
		return lines.joined(separator: "\n")
	}
}

// MARK: - Private

private extension ArticleCoverageSection {

	static let chevronGlyph = "<svg class=\"wl-chevron\" viewBox=\"0 0 10 16\" aria-hidden=\"true\"><path d=\"M2 2l6 6-6 6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>"

	static func filterButtonHTML(filter: String, title: String, count: Int, isPressed: Bool) -> String {
		let countText = String.localizedStringWithFormat("%lld", count)
		return "<button type=\"button\" class=\"wl-filter-button\" \(filterAttribute)=\"\(filter)\" aria-pressed=\"\(isPressed ? "true" : "false")\">\(title.escapingSpecialXMLCharacters) <span class=\"wl-filter-count\">\(countText.escapingSpecialXMLCharacters)</span></button>"
	}

	/// One side: its heading, its rows or what an empty side says, and for a gap side the
	/// sources that have not covered the story.
	static func groupHTML(for column: Column, content: Content) -> String {
		let isMarked = content.gap?.isMarked(column.side) ?? false
		let heading = columnHeading(column.side.name, count: column.entries.count)

		var lines = [String]()
		lines.append("<div class=\"wl-group wl-group-\(column.side.rawValue)\(isMarked ? " wl-gap-group" : "")\">")
		lines.append("<h3 class=\"wl-group-title\">\(swatchHTML(for: column.side, isHollow: isMarked))<span>\(heading.escapingSpecialXMLCharacters)</span></h3>")
		if column.entries.isEmpty {
			let emptyText = content.emptyColumnTexts[column.side] ?? emptyColumnText(for: column.side)
			lines.append("<p class=\"wl-empty\">\(emptyText.escapingSpecialXMLCharacters)</p>")
		} else {
			lines.append(entriesHTML(for: column.entries))
		}
		if let gapSide = content.gap?.side(column.side) {
			let missingSources = missingSourcesHTML(for: gapSide)
			if !missingSources.isEmpty {
				lines.append(missingSources)
			}
		}
		lines.append("</div>")
		return lines.joined(separator: "\n")
	}

	/// The side's positions as a small swatch of their colours; outlined for a gap side.
	static func swatchHTML(for side: CoverageSide, isHollow: Bool) -> String {
		let positions = LeanScalePosition.allCases.filter { $0.side == side }
		let marks = positions.map { "<i class=\"wl-pos-\($0.cssName)\"></i>" }
		return "<span class=\"wl-swatch\(isHollow ? " wl-swatch-hollow" : "")\" aria-hidden=\"true\">" + marks.joined() + "</span>"
	}

	/// The first few rows, and the rest inside a disclosure labelled "and N more".
	static func entriesHTML(for entries: [Entry]) -> String {
		let shownEntries = Array(entries.prefix(maximumEntriesShown))
		let moreEntries = Array(entries.dropFirst(maximumEntriesShown))

		var lines = [String]()
		lines.append(listHTML(for: shownEntries))
		if !moreEntries.isEmpty {
			lines.append("<details class=\"wl-more\">")
			lines.append("<summary>\(moreEntriesText(moreEntries.count).escapingSpecialXMLCharacters)</summary>")
			lines.append(listHTML(for: moreEntries))
			lines.append("</details>")
		}
		return lines.joined(separator: "\n")
	}

	static func listHTML(for entries: [Entry]) -> String {
		var lines = [String]()
		lines.append("<ul class=\"wl-rows\">")
		for entry in entries {
			lines.append("<li class=\"wl-row-item\">\(rowHTML(for: entry))</li>")
		}
		lines.append("</ul>")
		return lines.joined(separator: "\n")
	}

	/// A row: a link to the source's article, or plain for the article being read.
	static func rowHTML(for entry: Entry) -> String {
		var details = [String]()
		if let position = entry.position {
			details.append(position.name)
		}
		if let timeText = entry.timeText {
			details.append(timeText)
		}

		var meta = "<span class=\"wl-row-name\">\(entry.sourceName.escapingSpecialXMLCharacters)</span>"
		if !details.isEmpty {
			meta += " <span class=\"wl-row-lean\">\(details.joined(separator: CoverageSummary.separator).escapingSpecialXMLCharacters)</span>"
		}
		if entry.isCurrent {
			meta += " <span class=\"wl-now\">\(readingNowTitle.escapingSpecialXMLCharacters)</span>"
		}

		var content = iconHTML(name: entry.sourceName, iconURL: entry.iconURL)
		content += "<span class=\"wl-row-body\"><span class=\"wl-row-meta\">\(meta)</span> <span class=\"wl-row-headline\">\(entry.headline.escapingSpecialXMLCharacters)</span></span>"

		guard let link = entry.link else {
			return "<span class=\"wl-row wl-row-current\">\(content)</span>"
		}
		return "<a class=\"wl-row\" href=\"\(link.escapingSpecialXMLCharacters)\">\(content)\(chevronGlyph)</a>"
	}
}
