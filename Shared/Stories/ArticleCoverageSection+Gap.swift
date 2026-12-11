//
//  ArticleCoverageSection+Gap.swift
//  Wireloom
//
//  Coverage Gaps in the article page (Technotes/CoverageGapsDesign.md 7.2,
//  8.1 and 10.2–10.4):
//
//  - Show Coverage Gap beside the Coverage section's summary link, for a
//    story with an open listed gap while Coverage Gaps is unlocked.
//  - The gap card at the top of an article shown from Coverage Gaps: the
//    title with its strength capsule, one sentence, the three rows of dots
//    and Show Details, in plain HTML and CSS that take the theme's fonts
//    and colours. Both links open the native Coverage Gap panel.
//
//  Like the Coverage section, a loaded page's card is brought up to date in
//  place by a script, so the lock and a gap that closes show at once.
//

import Foundation
import RSCore
import Articles
import StoryKit

extension ArticleCoverageSection {

	// MARK: - Links

	private static let gapLinkHost = "gap"
	/// The `id` of the Coverage section's Show Coverage Gap link, for anchoring the popover to it.
	static let gapLinkElementID = "wlGapLink"
	/// The `id` of the gap card's Show Details link.
	static let gapDetailsElementID = "wlGapDetails"
	/// The `id` of the gap card's element.
	static let gapCardElementID = "wireloomGapCard"

	/// The link that opens the Coverage Gap panel for the article being read.
	static var gapLink: String {
		"\(linkScheme)://\(gapLinkHost)"
	}

	/// True when `url` is Show Coverage Gap or Show Details.
	static func isGapLink(_ url: URL) -> Bool {
		isCoverageLink(url) && url.host()?.lowercased() == gapLinkHost
	}

	/// JavaScript that gives the rectangle of the gap link that is on the page, in the page's
	/// viewport, as [x, y, width, height]: Show Details when there is a card, else Show Coverage Gap.
	static var gapLinkRectScript: String {
		"""
		(function() {
			var link = document.getElementById('\(gapDetailsElementID)') || document.getElementById('\(gapLinkElementID)');
			if (!link) {
				return null;
			}
			var rect = link.getBoundingClientRect();
			return [rect.left, rect.top, rect.width, rect.height];
		})();
		"""
	}

	/// The rectangle a `gapLinkRectScript` result describes, or nil.
	static func rect(fromScriptResult result: Any?) -> CGRect? {
		guard let numbers = result as? [NSNumber], numbers.count == 4 else {
			return nil
		}
		let values = numbers.map { CGFloat($0.doubleValue) }
		return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
	}

	// MARK: - The Coverage section's first line

	/// "Summarize Story · Show Coverage Gap", or just one of the two.
	static func firstLineHTML(summaryLink: SummaryLink?, showsCoverageGapLink: Bool) -> String {
		guard showsCoverageGapLink else {
			return summaryLink.map { summaryLinkHTML(for: $0) } ?? ""
		}
		var links = [String]()
		if let summaryLink {
			links.append("<a href=\"\(summaryLink.link.escapingSpecialXMLCharacters)\">\(summaryLink.title.escapingSpecialXMLCharacters)</a>")
		}
		links.append("<a id=\"\(gapLinkElementID)\" href=\"\(gapLink.escapingSpecialXMLCharacters)\">\(CoverageGapStrings.showCoverageGapTitle.escapingSpecialXMLCharacters)</a>")
		return "<p class=\"wl-ai-link\">" + links.joined(separator: CoverageSummary.separator.escapingSpecialXMLCharacters) + "</p>"
	}

	/// For each side with no covering source that can be tested in this story, while Coverage
	/// Gaps is unlocked: "None of your 3 Center sources has covered this story."
	static func gapEmptyColumnTexts(for story: Story, columns: [Column]) -> [CoverageSide: String] {
		let coordinator = StoryCoordinator.shared
		guard coordinator.coverageGapsAccess.isUnlocked else {
			return [:]
		}
		let assessment = coordinator.assessment(for: story)
		var texts = [CoverageSide: String]()
		for column in columns where column.entries.isEmpty {
			guard let side = CoverageGapSide(rawValue: column.side.rawValue), let sideCoverage = assessment.coverage(on: side.leanSide), sideCoverage.isTestable else {
				continue
			}
			texts[column.side] = CoverageGapStrings.emptyColumnText(side: side, active: sideCoverage.activeSourceCount)
		}
		return texts
	}

	// MARK: - The gap card

	/// One row of the card's chart.
	struct GapCardRow: Hashable, Sendable {
		let side: CoverageGapSide
		/// Covering sources first, each in its position's colour.
		let marks: [CoverageGapMark]
		let countText: String
		let isGapSide: Bool
		/// Where the expected tick goes, in dots, on the primary gap side only.
		let expected: Int?
	}

	/// What the gap card shows.
	struct GapCard: Hashable, Sendable {
		let side: CoverageGapSide
		/// "Coverage Gap in the Center".
		let title: String
		/// "Strong", "Clear", "Slight" or "Closed".
		let capsule: String
		let sentence: String
		let rows: [GapCardRow]
		/// The chart for VoiceOver.
		let chartLabel: String
	}

	/// The card for an article whose story has a listed gap, open or closed, while Coverage
	/// Gaps is unlocked; nil otherwise.
	static func gapCard(for article: Article) -> GapCard? {
		guard let detail = CoverageGapModel.shared.detail(for: article), let gap = detail.gap, let sentence = detail.cardSentence else {
			return nil
		}
		let rows = detail.sides.map { sideDetail in
			GapCardRow(side: sideDetail.side, marks: marks(of: sideDetail), countText: sideDetail.countText, isGapSide: sideDetail.isPrimaryGapSide || sideDetail.isSecondaryGapSide, expected: sideDetail.isPrimaryGapSide ? sideDetail.expected : nil)
		}
		let capsule = gap.isClosed ? CoverageGapStrings.closedTitle : CoverageGapStrings.strengthTitle(gap.strength)
		return GapCard(side: gap.primarySide, title: CoverageGapStrings.flagText(for: gap.primarySide), capsule: capsule, sentence: sentence, rows: rows, chartLabel: detail.sourcesChartAccessibility)
	}

	/// The card's HTML for an article, or an empty string when it has none.
	static func gapCardHTML(for article: Article) -> String {
		guard let card = gapCard(for: article) else {
			return ""
		}
		return gapCardHTML(for: card)
	}

	static func gapCardHTML(for card: GapCard) -> String {
		var lines = [String]()
		let cardSignature = String(card.hashValue, radix: 36)
		lines.append("<section id=\"\(gapCardElementID)\" class=\"wl-gap-card wl-gap-side-\(card.side.rawValue)\" data-wl-signature=\"\(cardSignature)\">")
		lines.append("<div class=\"wl-gap-head\"><h2 class=\"wl-gap-title\">\(card.title.escapingSpecialXMLCharacters)</h2> <span class=\"wl-gap-capsule\">\(card.capsule.escapingSpecialXMLCharacters)</span></div>")
		lines.append("<p class=\"wl-gap-sentence\">\(card.sentence.escapingSpecialXMLCharacters)</p>")
		lines.append("<div class=\"wl-gap-chart\" role=\"img\" aria-label=\"\(card.chartLabel.escapingSpecialXMLCharacters)\">")
		let usesBullets = card.rows.contains { $0.marks.count > maximumGapCardDots }
		let largestSide = card.rows.map(\.marks.count).max() ?? 0
		for row in card.rows {
			lines.append(gapCardRowHTML(for: row, usesBullets: usesBullets, largestSide: largestSide))
		}
		lines.append("</div>")
		lines.append("<p class=\"wl-gap-details\"><a id=\"\(gapDetailsElementID)\" href=\"\(gapLink.escapingSpecialXMLCharacters)\">\(CoverageGapStrings.showDetailsTitle.escapingSpecialXMLCharacters)</a></p>")
		lines.append("</section>")
		return lines.joined(separator: "\n")
	}

	/// JavaScript that brings the gap card of a loaded page up to date: adds it at the top,
	/// replaces it, or takes it away. `showsCard` is false for an article not shown from Coverage Gaps.
	static func gapCardUpdateScript(for article: Article, showsCard: Bool) -> String? {
		let cardHTML = showsCard ? gapCardHTML(for: article) : ""
		guard let data = try? JSONEncoder().encode(cardHTML), let htmlLiteral = String(data: data, encoding: .utf8) else {
			return nil
		}
		let signatureLiteral = "\"\(signature(forGapCardHTML: cardHTML))\""
		return """
		(function(html, signature) {
			var existing = document.getElementById('\(gapCardElementID)');
			if (existing) {
				if (existing.getAttribute('data-wl-signature') === signature) {
					return;
				}
				if (html) {
					existing.outerHTML = html;
				} else {
					existing.remove();
				}
				return;
			}
			if (html && document.body) {
				document.body.insertAdjacentHTML('afterbegin', html);
			}
		})(\(htmlLiteral), \(signatureLiteral));
		"""
	}
}

// MARK: - Private

private extension ArticleCoverageSection {

	/// Up to this many dots on a side; above, each side is a bullet bar (design 5.1).
	static let maximumGapCardDots = 12

	static func marks(of sideDetail: CoverageGapSideDetail) -> [CoverageGapMark] {
		let covering = sideDetail.coveringSources.map { CoverageGapMark(position: $0.position, isCovering: true) }
		let notCovering = sideDetail.notCoveringSources.map { CoverageGapMark(position: $0.position, isCovering: false) }
		return covering + notCovering
	}

	/// The CSS name of a mark's colour: its position's, or its side's.
	static func colorName(for mark: CoverageGapMark, side: CoverageGapSide) -> String {
		if let position = mark.position {
			return position.cssName
		}
		return sidePosition(side).cssName
	}

	/// The position whose colour stands for a side.
	static func sidePosition(_ side: CoverageGapSide) -> LeanScalePosition {
		switch side {
		case .left:
			.left
		case .center:
			.center
		case .right:
			.right
		}
	}

	static func gapCardRowHTML(for row: GapCardRow, usesBullets: Bool, largestSide: Int) -> String {
		let rowClass = row.isGapSide ? "wl-gap-row wl-gap-row-thin" : "wl-gap-row"
		let marksHTML = usesBullets ? gapCardBulletHTML(for: row, largestSide: largestSide) : gapCardDotsHTML(for: row)
		var parts = [String]()
		parts.append("<div class=\"\(rowClass)\" style=\"--wl-gap-row: var(--wl-\(sidePosition(row.side).cssName));\">")
		parts.append("<span class=\"wl-gap-side\">\(row.side.name.escapingSpecialXMLCharacters)</span>")
		parts.append("<span class=\"wl-gap-marks\">\(marksHTML)</span>")
		parts.append("<span class=\"wl-gap-count\">\(row.countText.escapingSpecialXMLCharacters)</span>")
		parts.append("</div>")
		return parts.joined()
	}

	/// The dots, with the expected tick after the expected number of them.
	static func gapCardDotsHTML(for row: GapCardRow) -> String {
		var spans = [String]()
		for (index, mark) in row.marks.enumerated() {
			if row.expected == index {
				spans.append("<span class=\"wl-gap-tick\"></span>")
			}
			let kind = mark.isCovering ? "wl-gap-dot-filled" : "wl-gap-dot-ring"
			let strong = !mark.isCovering && row.side == .center ? " wl-gap-dot-strong" : ""
			spans.append("<span class=\"wl-gap-dot \(kind)\(strong)\" style=\"--wl-gap-dot: var(--wl-\(colorName(for: mark, side: row.side)));\"></span>")
		}
		if let expected = row.expected, expected >= row.marks.count {
			spans.append("<span class=\"wl-gap-tick\"></span>")
		}
		return spans.joined()
	}

	/// A track as long as the side's share of the largest side, filled to the share that covered it.
	static func gapCardBulletHTML(for row: GapCardRow, largestSide: Int) -> String {
		let active = row.marks.count
		let covering = row.marks.count(where: \.isCovering)
		let trackPercent = largestSide > 0 ? Int((Double(active) / Double(largestSide) * 100.0).rounded()) : 0
		let fillPercent = active > 0 ? Int((Double(covering) / Double(active) * 100.0).rounded()) : 0
		var html = "<span class=\"wl-gap-track\" style=\"width: \(trackPercent)%;\"><span class=\"wl-gap-fill\" style=\"width: \(fillPercent)%;\"></span>"
		if let expected = row.expected, active > 0 {
			let tickPercent = Int((Double(expected) / Double(active) * 100.0).rounded())
			html += "<span class=\"wl-gap-track-tick\" style=\"left: \(min(100, tickPercent))%;\"></span>"
		}
		return html + "</span>"
	}

	static func signature(forGapCardHTML cardHTML: String) -> String {
		let marker = "data-wl-signature=\""
		guard let markerRange = cardHTML.range(of: marker) else {
			return ""
		}
		let remainder = cardHTML[markerRange.upperBound...]
		guard let endIndex = remainder.firstIndex(of: "\"") else {
			return ""
		}
		return String(remainder[..<endIndex])
	}
}

// MARK: - CSS

extension ArticleCoverageSection {

	/// The gap card's CSS (design 8.1): a 1 pixel border at 18% of the text colour, 12 pixel
	/// corners and a 3 pixel leading bar in the gap side's colour. Uses the section's lean colours.
	static var gapCardCSSRules: [String] {
		[gapCardCSS.replacingOccurrences(of: "#gapcard", with: "#\(gapCardElementID)")]
	}

	private static let gapCardCSS = """
	#gapcard { margin: 0 0 1.5em 0; padding: 0.8em 1em; border: 1px solid color-mix(in srgb, currentColor 18%, transparent); border-inline-start: 3px solid var(--wl-center); border-radius: 12px; font-size: 0.9em; line-height: 1.35; text-align: start; }
	#gapcard.wl-gap-side-left { border-inline-start-color: var(--wl-left); }
	#gapcard.wl-gap-side-right { border-inline-start-color: var(--wl-right); }
	#gapcard .wl-gap-head { display: flex; align-items: baseline; justify-content: space-between; gap: 0.5em; margin: 0 0 0.3em 0; }
	#gapcard .wl-gap-title { font-size: 1em; font-weight: 600; margin: 0; padding: 0; border: none; }
	#gapcard .wl-gap-capsule { flex: none; font-size: 0.8em; padding: 0 0.6em; border: 1px solid color-mix(in srgb, currentColor 35%, transparent); border-radius: 999px; opacity: 0.8; }
	#gapcard .wl-gap-sentence { margin: 0 0 0.6em 0; padding: 0; }
	#gapcard .wl-gap-chart { display: grid; grid-template-columns: auto 1fr auto; column-gap: 0.8em; row-gap: 0.35em; align-items: center; margin: 0 0 0.6em 0; }
	#gapcard .wl-gap-row { display: contents; }
	#gapcard .wl-gap-side { font-weight: 600; font-size: 0.9em; }
	#gapcard .wl-gap-count { font-size: 0.85em; opacity: 0.65; font-variant-numeric: tabular-nums; text-align: end; }
	#gapcard .wl-gap-marks { display: flex; align-items: center; gap: 4px; flex-wrap: wrap; min-height: 18px; }
	#gapcard .wl-gap-dot { display: inline-block; box-sizing: border-box; width: 10px; height: 10px; border-radius: 50%; }
	#gapcard .wl-gap-dot-filled { background-color: var(--wl-gap-dot); }
	#gapcard .wl-gap-dot-ring { border: 1.5px solid var(--wl-gap-dot); }
	#gapcard .wl-gap-dot-strong { border-width: 2px; }
	#gapcard .wl-gap-tick { display: inline-block; width: 2px; height: 16px; border-radius: 1px; background-color: currentColor; opacity: 0.55; }
	#gapcard .wl-gap-track { position: relative; display: inline-block; height: 6px; border-radius: 3px; background-color: color-mix(in srgb, currentColor 18%, transparent); }
	#gapcard .wl-gap-fill { position: absolute; left: 0; top: 0; bottom: 0; border-radius: 3px; background-color: var(--wl-gap-row); }
	#gapcard .wl-gap-track-tick { position: absolute; top: -5px; width: 2px; height: 16px; margin-left: -1px; border-radius: 1px; background-color: currentColor; opacity: 0.55; }
	#gapcard .wl-gap-details { margin: 0; padding: 0; }
	@media (prefers-contrast: more) { #gapcard .wl-gap-dot-ring { border-width: 2px; } }
	"""
}
