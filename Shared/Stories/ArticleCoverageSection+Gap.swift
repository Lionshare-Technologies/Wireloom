//
//  ArticleCoverageSection+Gap.swift
//  Wireloom
//
//  Coverage Gaps in the article's Coverage section (Technotes/CoverageGapsDesign.md
//  7.2, 8.1 and 10.2–10.4). A story with a coverage gap has one block, not a
//  card at the top of the article and a section below it:
//
//  - the gap's title with its strength capsule and one sentence, above the plot;
//  - in the plot, a ring for each source the reader follows that has not
//    covered the story, "4 of 5" under each side, and the gap side marked;
//  - Show Details, which opens the native Coverage Gap panel;
//  - the gap side's sources that have not covered the story, by name.
//
//  The block is shown for an open gap in every list, and for a closed gap
//  in an article opened from Coverage Gaps, while Coverage Gaps is unlocked.
//

import Foundation
import RSCore
import Articles
import StoryKit

extension ArticleCoverageSection {

	// MARK: - Links

	private static let gapLinkHost = "gap"
	/// The `id` of the Show Details button, for anchoring the popover to it.
	static let gapDetailsElementID = "wlGapDetails"

	/// The link that opens the Coverage Gap panel for the article being read.
	static var gapLink: String {
		"\(linkScheme)://\(gapLinkHost)"
	}

	/// True when `url` is Show Details.
	static func isGapLink(_ url: URL) -> Bool {
		isCoverageLink(url) && url.host()?.lowercased() == gapLinkHost
	}

	/// JavaScript that gives the rectangle of Show Details, in the page's
	/// viewport, as [x, y, width, height], or null when the page has none.
	static var gapLinkRectScript: String {
		"""
		(function() {
			var link = document.getElementById('\(gapDetailsElementID)');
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

	// MARK: - Empty sides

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

	// MARK: - The gap block

	/// A source the reader follows that has not covered the story.
	struct MissingSource: Hashable, Sendable {
		let name: String
		/// Nil when the position is not known; the plot draws it at the middle of its side.
		let position: LeanScalePosition?
	}

	/// One side of the reader's sources in a story with a gap.
	struct GapSide: Hashable, Sendable {
		let side: CoverageSide
		/// The reader's active sources on the side that covered the story, and all of them: "4 of 5".
		let covering: Int
		let active: Int
		/// The gap's primary or secondary side.
		let isGapSide: Bool
		/// The side's active sources that have not covered the story, by name.
		let missingSources: [MissingSource]
	}

	/// What the section shows about the story's coverage gap.
	struct GapBlock: Hashable, Sendable {
		/// "Coverage Gap in the Center".
		let title: String
		/// "Strong", "Clear", "Slight" or "Closed".
		let capsule: String
		let sentence: String
		/// A closed gap keeps its title, counts and rings, without the marks on the gap side.
		let isClosed: Bool
		/// Left, Center and Right, in that order.
		let sides: [GapSide]
		/// The counts for VoiceOver: "Your sources. Left: 5 of 6 covered it. …".
		let chartLabel: String

		func side(_ side: CoverageSide) -> GapSide? {
			sides.first { $0.side == side }
		}

		/// Whether the side is drawn as the gap: the outlined total, the dashed outline in the
		/// plot, and its group first in the list.
		func isMarked(_ side: CoverageSide) -> Bool {
			guard !isClosed, let gapSide = self.side(side) else {
				return false
			}
			return gapSide.isGapSide
		}

		var hasMissingSources: Bool {
			sides.contains { !$0.missingSources.isEmpty }
		}
	}

	/// The gap block for an article whose story has a listed gap, while Coverage Gaps is
	/// unlocked: an open gap in every list, and a closed gap too for an article shown from
	/// Coverage Gaps. Nil otherwise.
	static func gapBlock(for article: Article, isShownFromCoverageGaps: Bool) -> GapBlock? {
		let model = CoverageGapModel.shared
		guard isShownFromCoverageGaps || model.hasOpenGap(for: article) else {
			return nil
		}
		guard let detail = model.detail(for: article), let gap = detail.gap, let sentence = detail.cardSentence else {
			return nil
		}
		let sides = detail.sides.map { sideDetail in
			let missingSources = sideDetail.notCoveringSources.map { MissingSource(name: $0.name, position: $0.position) }
			let isGapSide = sideDetail.isPrimaryGapSide || sideDetail.isSecondaryGapSide
			return GapSide(side: sideDetail.side.coverageSide, covering: sideDetail.covering, active: sideDetail.active, isGapSide: isGapSide, missingSources: missingSources)
		}
		let capsule = gap.isClosed ? CoverageGapStrings.closedTitle : CoverageGapStrings.strengthTitle(gap.strength)
		return GapBlock(title: CoverageGapStrings.flagText(for: gap.primarySide), capsule: capsule, sentence: sentence, isClosed: gap.isClosed, sides: sides, chartLabel: detail.sourcesChartAccessibility)
	}

	/// The gap's title, capsule and sentence, above the plot.
	static func gapHeaderHTML(for gap: GapBlock) -> String {
		var lines = [String]()
		lines.append("<div class=\"wl-gapline\">")
		lines.append("<h3 class=\"wl-gap-head\"><span class=\"wl-gap-title\">\(gap.title.escapingSpecialXMLCharacters)</span> <span class=\"wl-gap-capsule\">\(gap.capsule.escapingSpecialXMLCharacters)</span></h3>")
		lines.append("<p class=\"wl-gap-sentence\">\(gap.sentence.escapingSpecialXMLCharacters)</p>")
		lines.append("</div>")
		return lines.joined(separator: "\n")
	}

	/// The key under a gap's plot.
	static var ringsKeyText: String {
		NSLocalizedString("Rings are sources you follow that haven’t covered it.", comment: "Coverage section: the key under the plot of a story with a coverage gap. A ring is an outlined circle.")
	}

	/// The gap side's sources that have not covered the story: "Your Right Sources That Haven’t" and their names.
	static func missingSourcesHTML(for gapSide: GapSide) -> String {
		guard gapSide.isGapSide, !gapSide.missingSources.isEmpty, let side = CoverageGapSide(rawValue: gapSide.side.rawValue) else {
			return ""
		}
		var lines = [String]()
		let title = CoverageGapStrings.sourcesThatHaventTitle(side: side)
		lines.append("<h4 class=\"wl-sub\">\(title.escapingSpecialXMLCharacters)</h4>")
		lines.append("<ul class=\"wl-havent\">")
		for source in gapSide.missingSources {
			lines.append("<li class=\"wl-ring\">\(iconHTML(name: source.name, iconURL: nil))<span class=\"wl-havent-name\">\(source.name.escapingSpecialXMLCharacters)</span></li>")
		}
		lines.append("</ul>")
		return lines.joined(separator: "\n")
	}
}
