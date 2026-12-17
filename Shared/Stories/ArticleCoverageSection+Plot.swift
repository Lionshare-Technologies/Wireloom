//
//  ArticleCoverageSection+Plot.swift
//  Wireloom
//
//  The Coverage section's plot: the five-point lean scale with each source
//  that covered the story as a tile standing on its position, the scale's
//  five-colour track and its labels, and the Left, Center and Right totals
//  underneath. In a narrow column a tile is the source's icon; in a wide
//  one the CSS turns it into a chip that also carries the source's name.
//
//  For a story with a coverage gap, the sources the reader follows that
//  have not covered it stand in the plot as rings, the totals read "4 of
//  5", and the gap side has a dashed outline and an outlined total.
//
//  The whole plot is one image for VoiceOver, described in words.
//

import Foundation
import RSCore

extension ArticleCoverageSection {

	// MARK: - Plot

	static func plotHTML(for content: Content) -> String {
		let gap = content.gap
		var label = content.summary.accessibilityDescription
		if let gap {
			label += " " + gap.chartLabel
		}

		var lines = [String]()
		lines.append("<div class=\"wl-plot\" role=\"img\" aria-label=\"\(label.escapingSpecialXMLCharacters)\">")

		lines.append("<span class=\"wl-cols\">")
		if let gap {
			for side in CoverageSide.allCases where gap.isMarked(side) {
				lines.append("<span class=\"wl-zone wl-zone-\(side.rawValue)\"></span>")
			}
		}
		for position in LeanScalePosition.allCases {
			lines.append(plotColumnHTML(for: position, content: content))
		}
		lines.append("</span>")

		var segments = [String]()
		var labels = [String]()
		for position in LeanScalePosition.allCases {
			let isEmpty = coveringEntries(at: position, in: content).isEmpty
			segments.append("<i class=\"wl-seg wl-pos-\(position.cssName)\(isEmpty ? " wl-off" : "")\"></i>")
			labels.append("<span>\(position.name.escapingSpecialXMLCharacters)</span>")
		}
		lines.append("<span class=\"wl-track\">" + segments.joined() + "</span>")
		lines.append("<span class=\"wl-labels\">" + labels.joined() + "</span>")

		lines.append(totalsHTML(for: content))

		if let gap, gap.hasMissingSources {
			lines.append("<span class=\"wl-key\"><span class=\"wl-tile wl-ring\"><span class=\"wl-ic\"></span></span><span class=\"wl-key-text\">\(ringsKeyText.escapingSpecialXMLCharacters)</span></span>")
		}
		if !content.unlabelledEntries.isEmpty {
			// Sources with no lean label have no place on the scale.
			let text = CoverageSummary.unlabelledCountText(content.unlabelledEntries.count)
			lines.append("<span class=\"wl-key\"><span class=\"wl-key-text\">\(text.escapingSpecialXMLCharacters)</span></span>")
		}

		lines.append("</div>")
		return lines.joined(separator: "\n")
	}

	/// The position a source with no known position is drawn at: its side's own.
	static func plotPosition(for side: CoverageSide) -> LeanScalePosition {
		switch side {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	/// A total as the plot draws it: the number large, and for a gap "of 5" small beside it.
	static func totalHTML(covering: Int, active: Int?) -> String {
		let number = String.localizedStringWithFormat("%lld", covering)
		guard let active else {
			return "<span class=\"wl-num-n\">\(number.escapingSpecialXMLCharacters)</span>"
		}
		let text = CoverageGapStrings.countText(covering: covering, active: active)
		guard text.hasPrefix(number) else {
			// A language that does not put the number first: the count as it is, small.
			return "<small>\(text.escapingSpecialXMLCharacters)</small>"
		}
		let rest = String(text.dropFirst(number.count))
		return "<span class=\"wl-num-n\">\(number.escapingSpecialXMLCharacters)</span><small>\(rest.escapingSpecialXMLCharacters)</small>"
	}

	// MARK: - Icons

	/// A source's icon: its letter on a tile, and over it the feed's icon once main.js has
	/// seen it load. Without an icon, or when it does not load, the letter stays.
	static func iconHTML(name: String, iconURL: String?) -> String {
		var html = "<span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">\(letter(for: name).escapingSpecialXMLCharacters)</span>"
		if let iconURL {
			// nnw-nozoom keeps the article view's image viewer away from it.
			html += "<img class=\"wl-icon nnw-nozoom\" src=\"\(iconURL.escapingSpecialXMLCharacters)\" alt=\"\">"
		}
		return html + "</span>"
	}

	/// The letter that stands for a source: the first of its name, after a leading "The".
	static func letter(for name: String) -> String {
		var trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
		let article = "the "
		if trimmedName.lowercased().hasPrefix(article) {
			trimmedName = String(trimmedName.dropFirst(article.count))
		}
		guard let first = trimmedName.first(where: { $0.isLetter || $0.isNumber }) else {
			return ""
		}
		return String(first).uppercased()
	}
}

// MARK: - Private

private extension ArticleCoverageSection {

	/// The sources at a position that covered the story, in the section's order.
	static func coveringEntries(at position: LeanScalePosition, in content: Content) -> [Entry] {
		var entries = [Entry]()
		for column in content.columns {
			entries += column.entries.filter { ($0.position ?? plotPosition(for: column.side)) == position }
		}
		return entries
	}

	/// The sources at a position that the reader follows and that have not covered the story.
	static func missingSources(at position: LeanScalePosition, in gap: GapBlock?) -> [MissingSource] {
		guard let gap else {
			return []
		}
		var sources = [MissingSource]()
		for gapSide in gap.sides {
			sources += gapSide.missingSources.filter { ($0.position ?? plotPosition(for: gapSide.side)) == position }
		}
		return sources
	}

	/// One position's tiles: the sources that covered the story, then the rings, and "+N"
	/// for those beyond `maximumTilesShown`. An empty position keeps its place on the scale.
	static func plotColumnHTML(for position: LeanScalePosition, content: Content) -> String {
		var tiles = coveringEntries(at: position, in: content).map { tileHTML(name: $0.sourceName, iconURL: $0.iconURL, isRing: false) }
		tiles += missingSources(at: position, in: content.gap).map { tileHTML(name: $0.name, iconURL: nil, isRing: true) }

		let moreCount = tiles.count - maximumTilesShown
		if moreCount > 0 {
			tiles = Array(tiles.prefix(maximumTilesShown))
			let moreText = CoverageGapStrings.moreCountText(moreCount)
			tiles.append("<span class=\"wl-tile wl-tile-more\"><span class=\"wl-more-text\">\(moreText.escapingSpecialXMLCharacters)</span></span>")
		}
		return "<span class=\"wl-col wl-col-\(position.cssName)\">" + tiles.joined() + "</span>"
	}

	static func tileHTML(name: String, iconURL: String?, isRing: Bool) -> String {
		let tileClass = isRing ? "wl-tile wl-ring" : "wl-tile"
		return "<span class=\"\(tileClass)\">\(iconHTML(name: name, iconURL: iconURL))<span class=\"wl-tile-name\">\(name.escapingSpecialXMLCharacters)</span></span>"
	}

	/// Left, Center and Right under the scale: the number of sources, or "4 of 5" for a gap.
	static func totalsHTML(for content: Content) -> String {
		var sides = [String]()
		for column in content.columns {
			let gapSide = content.gap?.side(column.side)
			let isMarked = content.gap?.isMarked(column.side) ?? false
			let total = totalHTML(covering: gapSide?.covering ?? column.entries.count, active: gapSide?.active)
			let sideClass = "wl-side wl-side-\(column.side.rawValue)" + (isMarked ? " wl-gap" : "")
			sides.append("<span class=\"\(sideClass)\"><span class=\"wl-num\">\(total)</span><span class=\"wl-side-name\">\(column.side.name.escapingSpecialXMLCharacters)</span></span>")
		}
		let totalsClass = content.gap == nil ? "wl-sides" : "wl-sides wl-sides-of"
		return "<span class=\"\(totalsClass)\">" + sides.joined() + "</span>"
	}
}
