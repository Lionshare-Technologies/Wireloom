//
//  ArticleCoverageSectionTests.swift
//  NetNewsWireTests
//
//  Tests for the HTML and CSS of the article view's Coverage section, for
//  the links that open a source's article in the app, and for the addresses
//  of the sources' icons.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor struct ArticleCoverageSectionTests {

	// MARK: - Section

	@Test func sectionHasTitleCountAndStartsOnAll() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.hasPrefix("<section id=\"wireloomCoverage\" class=\"wl-coverage\" data-wl-signature=\""))
		#expect(html.contains("\" data-wl-filter=\"all\">\n"))
		#expect(html.hasSuffix("</section>"))
		#expect(html.contains("<div class=\"wl-top\"><h2 class=\"wl-title\">Coverage</h2> <span class=\"wl-count\">6 sources</span></div>"))
		// No gap: no gap header, no rings, no dashed outline, and plain totals.
		#expect(!html.contains("wl-gapline"))
		#expect(!html.contains("wl-ring"))
		#expect(!html.contains("wl-zone"))
		#expect(!html.contains("wl-sides-of"))
	}

	@Test func signatureChangesWithContent() {
		let html = ArticleCoverageSection.html(for: makeContent())
		let otherHTML = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock()))

		#expect(html == ArticleCoverageSection.html(for: makeContent()))
		#expect(html != otherHTML)
	}

	// MARK: - Plot

	@Test func plotIsOneImageWithTheCountsInWords() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<div class=\"wl-plot\" role=\"img\" aria-label=\"6 sources: 2 Left, 2 Lean Left, 1 Center, 1 with no label.\">"))
	}

	@Test func plotKeepsAllFivePositionsAndDimsTheEmptyOnes() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<span class=\"wl-labels\"><span>Left</span><span>Lean Left</span><span>Center</span><span>Lean Right</span><span>Right</span></span>"))
		#expect(html.contains("<span class=\"wl-track\"><i class=\"wl-seg wl-pos-left\"></i><i class=\"wl-seg wl-pos-lean-left\"></i><i class=\"wl-seg wl-pos-center\"></i><i class=\"wl-seg wl-pos-lean-right wl-off\"></i><i class=\"wl-seg wl-pos-right wl-off\"></i></span>"))
		// A position with no source keeps its place on the scale.
		#expect(html.contains("<span class=\"wl-col wl-col-lean-right\"></span>"))
		#expect(html.contains("<span class=\"wl-col wl-col-right\"></span>"))
	}

	@Test func plotStandsEachSourceOnItsPosition() throws {
		let html = ArticleCoverageSection.html(for: makeContent())
		let iconURL = try #require(ArticleCoverageSection.iconURL(accountID: "acct", sourceID: "https://tom.example/feed"))

		let firstTile = "<span class=\"wl-tile\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">T</span><img class=\"wl-icon nnw-nozoom\" src=\"\(iconURL)\" alt=\"\"></span><span class=\"wl-tile-name\">Tom &amp; Jerry Times</span></span>"
		let secondTile = "<span class=\"wl-tile\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">S</span></span><span class=\"wl-tile-name\">Second Source</span></span>"
		#expect(html.contains("<span class=\"wl-col wl-col-left\">" + firstTile + secondTile + "</span>"))
		#expect(html.contains("<span class=\"wl-col wl-col-center\"><span class=\"wl-tile\">"))
	}

	@Test func plotTotalsAreTheSidesCounts() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<span class=\"wl-sides\"><span class=\"wl-side wl-side-left\"><span class=\"wl-num\"><span class=\"wl-num-n\">4</span></span><span class=\"wl-side-name\">Left</span></span>"))
		#expect(html.contains("<span class=\"wl-side wl-side-center\"><span class=\"wl-num\"><span class=\"wl-num-n\">1</span></span><span class=\"wl-side-name\">Center</span></span>"))
		#expect(html.contains("<span class=\"wl-side wl-side-right\"><span class=\"wl-num\"><span class=\"wl-num-n\">0</span></span><span class=\"wl-side-name\">Right</span></span>"))
	}

	@Test func tallPositionShowsFourTilesAndTheRestAsANumber() {
		var entries = [ArticleCoverageSection.Entry]()
		for index in 1...6 {
			var entry = ArticleCoverageSection.Entry(sourceName: "Source \(index)", headline: "Headline \(index)", link: ArticleCoverageSection.link(accountID: "acct", articleID: "t\(index)"))
			entry.position = .left
			entries.append(entry)
		}
		let summary = CoverageSummary(countsByPosition: [.left: 6], unlabelledCount: 0, gapSide: nil)
		let columns = [
			ArticleCoverageSection.Column(side: .left, entries: entries),
			ArticleCoverageSection.Column(side: .center, entries: []),
			ArticleCoverageSection.Column(side: .right, entries: [])
		]
		let html = ArticleCoverageSection.html(for: ArticleCoverageSection.Content(summary: summary, columns: columns, unlabelledEntries: [], summaryLink: nil))

		#expect(html.components(separatedBy: "<span class=\"wl-tile\">").count == 5)
		#expect(html.contains("<span class=\"wl-tile-name\">Source 4</span></span><span class=\"wl-tile wl-tile-more\"><span class=\"wl-more-text\">+2</span></span></span>"))
		#expect(!html.contains("<span class=\"wl-tile-name\">Source 5</span>"))
		// Every source still has its row.
		#expect(html.contains("<span class=\"wl-row-name\">Source 6</span>"))
	}

	@Test func sourceLetterSkipsALeadingThe() {
		#expect(ArticleCoverageSection.letter(for: "The Lantern Daily") == "L")
		#expect(ArticleCoverageSection.letter(for: "eastbank tribune") == "E")
		#expect(ArticleCoverageSection.letter(for: " 9 News") == "9")
		#expect(ArticleCoverageSection.letter(for: "").isEmpty)
	}

	// MARK: - Buttons

	@Test func summaryButtonStandsAloneAndTinted() throws {
		let summaryLink = ArticleCoverageSection.SummaryLink(title: "Summarize Story", link: ArticleCoverageSection.summarizeLink)
		let html = ArticleCoverageSection.html(for: makeContent(summaryLink: summaryLink))
		let url = try #require(URL(string: ArticleCoverageSection.summarizeLink))
		let articleLink = try #require(ArticleCoverageSection.link(accountID: "acct", articleID: "a1"))
		let articleURL = try #require(URL(string: articleLink))

		#expect(html.contains("<p class=\"wl-buttons\"><a class=\"wl-button\" href=\"wireloom-coverage://summarize\"><svg"))
		#expect(html.contains("<span>Summarize Story</span></a></p>"))
		#expect(!html.contains("wlGapDetails"))
		#expect(!ArticleCoverageSection.html(for: makeContent()).contains("wl-buttons"))
		#expect(ArticleCoverageSection.isSummarizeLink(url))
		#expect(!ArticleCoverageSection.isSummarizeLink(articleURL))
	}

	@Test func showDetailsComesFirstForAGap() throws {
		let summaryLink = ArticleCoverageSection.SummaryLink(title: "Summarize Story", link: ArticleCoverageSection.summarizeLink)
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock(), summaryLink: summaryLink))
		let url = try #require(URL(string: ArticleCoverageSection.gapLink))

		#expect(html.contains("<p class=\"wl-buttons\"><a id=\"wlGapDetails\" class=\"wl-button\" href=\"wireloom-coverage://gap\"><svg"))
		#expect(html.contains("<span>Show Details</span></a> <a class=\"wl-button wl-button-plain\" href=\"wireloom-coverage://summarize\"><svg"))
		#expect(ArticleCoverageSection.gapLinkRectScript.contains("getElementById('wlGapDetails')"))
		#expect(ArticleCoverageSection.isGapLink(url))
		#expect(!ArticleCoverageSection.isSummarizeLink(url))
		#expect(ArticleCoverageSection.isCoverageLink(url))
	}

	@Test func showDetailsStandsAloneWithSummariesDisabled() {
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock()))

		#expect(html.contains("<span>Show Details</span></a></p>"))
		#expect(!html.contains("wireloom-coverage://summarize"))
	}

	// MARK: - Filter

	@Test func filterHasAllAndEachSideWithItsCount() {
		let html = ArticleCoverageSection.html(for: makeContent())

		let all = "<button type=\"button\" class=\"wl-filter-button\" data-wl-filter=\"all\" aria-pressed=\"true\">All <span class=\"wl-filter-count\">6</span></button>"
		let left = "<button type=\"button\" class=\"wl-filter-button\" data-wl-filter=\"left\" aria-pressed=\"false\">Left <span class=\"wl-filter-count\">4</span></button>"
		let center = "<button type=\"button\" class=\"wl-filter-button\" data-wl-filter=\"center\" aria-pressed=\"false\">Center <span class=\"wl-filter-count\">1</span></button>"
		let right = "<button type=\"button\" class=\"wl-filter-button\" data-wl-filter=\"right\" aria-pressed=\"false\">Right <span class=\"wl-filter-count\">0</span></button>"
		#expect(html.contains("<div class=\"wl-filter\" role=\"group\">" + all + left + center + right + "</div>"))
	}

	// MARK: - Groups and rows

	@Test func groupsAreLeftCenterRightThenNoLabel() throws {
		let html = ArticleCoverageSection.html(for: makeContent())

		let left = try #require(html.range(of: "<div class=\"wl-group wl-group-left\">"))
		let center = try #require(html.range(of: "<div class=\"wl-group wl-group-center\">"))
		let right = try #require(html.range(of: "<div class=\"wl-group wl-group-right\">"))
		let noLabel = try #require(html.range(of: "<div class=\"wl-group wl-group-none\">"))
		#expect(left.lowerBound < center.lowerBound)
		#expect(center.lowerBound < right.lowerBound)
		#expect(right.lowerBound < noLabel.lowerBound)

		#expect(html.contains("<span class=\"wl-swatch\" aria-hidden=\"true\"><i class=\"wl-pos-left\"></i><i class=\"wl-pos-lean-left\"></i></span><span>Left · 4</span></h3>"))
		#expect(html.contains("<span>Center · 1</span></h3>"))
		#expect(html.contains("<span>Right · 0</span></h3>"))
	}

	@Test func rowsLinkToTheirArticlesAndAreEscaped() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<li class=\"wl-row-item\"><a class=\"wl-row\" href=\"wireloom-coverage://article?accountID=acct&amp;articleID=a1\">"))
		#expect(html.contains("<span class=\"wl-row-meta\"><span class=\"wl-row-name\">Tom &amp; Jerry Times</span> <span class=\"wl-row-lean\">Left · 7h ago</span></span> <span class=\"wl-row-headline\">Prices &lt;rise&gt; again</span></span><svg class=\"wl-chevron\""))
		#expect(html.contains("<span class=\"wl-row-lean\">Lean Left · 3h ago</span>"))
		#expect(!html.contains("Tom & Jerry"))
		#expect(!html.contains("<rise>"))
	}

	@Test func theArticleBeingReadIsMarkedAndIsNotALink() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<li class=\"wl-row-item\"><span class=\"wl-row wl-row-current\">"))
		#expect(html.contains("<span class=\"wl-row-name\">Second Source</span> <span class=\"wl-row-lean\">Left · 9h ago</span> <span class=\"wl-now\">Reading now</span></span> <span class=\"wl-row-headline\">The article being read</span></span></span></li>"))
		#expect(html.components(separatedBy: "class=\"wl-now\"").count == 2)
		// Six sources, five links.
		#expect(html.components(separatedBy: "<a class=\"wl-row\"").count == 6)
	}

	@Test func emptySideSaysSoPlainly() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<p class=\"wl-empty\">No source you follow on the Right has covered this story.</p>"))
		#expect(!html.contains("No source you follow on the Left has covered this story."))
		#expect(ArticleCoverageSection.emptyColumnText(for: .center) == "No Center source you follow has covered this story.")
	}

	@Test func aTestableEmptySideNamesTheSourcesYouFollow() {
		var content = makeContent()
		content.emptyColumnTexts = [.right: CoverageGapStrings.emptyColumnText(side: .right, active: 5)]
		let html = ArticleCoverageSection.html(for: content)

		#expect(html.contains("<p class=\"wl-empty\">None of your 5 Right sources has covered this story.</p>"))
		#expect(!html.contains("No source you follow on the Right has covered this story."))
	}

	@Test func longSidesCollapse() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<details class=\"wl-more\">\n<summary>and 1 more</summary>"))
		#expect(ArticleCoverageSection.moreEntriesText(12) == "and 12 more")
	}

	@Test func sourcesWithNoLabelHaveTheirOwnGroupAndNoPlaceOnTheScale() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<span class=\"wl-swatch wl-swatch-hollow\" aria-hidden=\"true\"><i class=\"wl-pos-none\"></i></span><span>No Label · 1</span></h3>"))
		#expect(html.contains("<span class=\"wl-row-meta\"><span class=\"wl-row-name\">Unlabelled Daily</span></span>"))
		#expect(!html.contains("<span class=\"wl-tile-name\">Unlabelled Daily</span>"))
		#expect(html.contains("<span class=\"wl-key\"><span class=\"wl-key-text\">1 with no label</span></span>"))
	}

	@Test func relativeTimeIsNeverInTheFuture() {
		let now = Date(timeIntervalSince1970: 1_800_000_000)

		#expect(!ArticleCoverageSection.relativeTimeText(for: now.addingTimeInterval(-7.0 * 3600.0), now: now).isEmpty)
		#expect(ArticleCoverageSection.relativeTimeText(for: now.addingTimeInterval(3600.0), now: now) == ArticleCoverageSection.relativeTimeText(for: now.addingTimeInterval(-60.0), now: now))
	}

	// MARK: - Coverage Gaps

	@Test func gapHasItsTitleStrengthAndSentenceAboveThePlot() throws {
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock()))

		let head = try #require(html.range(of: "<h3 class=\"wl-gap-head\"><span class=\"wl-gap-title\">Coverage Gap on the Right</span> <span class=\"wl-gap-capsule\">Strong</span></h3>"))
		let plot = try #require(html.range(of: "<div class=\"wl-plot\""))
		#expect(head.lowerBound < plot.lowerBound)
		#expect(html.contains("<p class=\"wl-gap-sentence\">None of your 5 Right sources has covered this story. 5 of your 7 Left and Center sources have.</p>"))
	}

	@Test func gapTotalsReadOfAndTheGapSideIsMarked() {
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock()))

		#expect(html.contains("<span class=\"wl-sides wl-sides-of\"><span class=\"wl-side wl-side-left\"><span class=\"wl-num\"><span class=\"wl-num-n\">4</span><small> of 5</small></span>"))
		#expect(html.contains("<span class=\"wl-side wl-side-center\"><span class=\"wl-num\"><span class=\"wl-num-n\">1</span><small> of 2</small></span>"))
		// The gap side's total is the outlined one.
		#expect(html.contains("<span class=\"wl-side wl-side-right wl-gap\"><span class=\"wl-num\"><span class=\"wl-num-n\">0</span><small> of 5</small></span><span class=\"wl-side-name\">Right</span></span>"))
		#expect(html.components(separatedBy: " wl-gap\">").count == 2)
		#expect(ArticleCoverageSection.css.contains(".wl-side.wl-gap .wl-num-n { -webkit-text-fill-color: transparent; -webkit-text-stroke: 0.05em currentColor; }"))
		// VoiceOver hears the counts, the outlined zero included.
		#expect(html.contains("Coverage Gap on the Right. Your sources. Left: 4 of 5 covered it. Center: 1 of 2. Right: 0 of 5; about 2 would be expected if coverage matched your mix of sources.\">"))
	}

	@Test func gapPlotHasRingsForSourcesThatHaveNotCoveredIt() {
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock()))

		let calder = "<span class=\"wl-tile wl-ring\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">C</span></span><span class=\"wl-tile-name\">Calder &lt;Gazette&gt;</span></span>"
		let ridgeline = "<span class=\"wl-tile wl-ring\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">R</span></span><span class=\"wl-tile-name\">Ridgeline Times</span></span>"
		#expect(html.contains("<span class=\"wl-col wl-col-lean-right\">" + calder + ridgeline + "</span>"))
		// A ring stands above the sources that covered the story at its position.
		#expect(html.contains("<span class=\"wl-tile-name\">Center Source</span></span><span class=\"wl-tile wl-ring\">"))
		// A source with no known position stands on its side's own.
		#expect(html.contains("<span class=\"wl-col wl-col-right\"><span class=\"wl-tile wl-ring\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">S</span></span><span class=\"wl-tile-name\">Stonebridge Review</span></span>"))
		#expect(html.components(separatedBy: "<span class=\"wl-zone wl-zone-right\"></span>").count == 2)
		#expect(!html.contains("wl-zone-left"))
		#expect(html.contains("<span class=\"wl-key-text\">Rings are sources you follow that haven’t covered it.</span>"))
	}

	@Test func gapSideGroupNamesTheSourcesThatHaveNot() {
		var content = makeContent(gap: makeGapBlock())
		content.emptyColumnTexts = [.right: CoverageGapStrings.emptyColumnText(side: .right, active: 5)]
		let html = ArticleCoverageSection.html(for: content)

		#expect(html.contains("<div class=\"wl-group wl-group-right wl-gap-group\">"))
		#expect(html.contains("<span class=\"wl-swatch wl-swatch-hollow\" aria-hidden=\"true\"><i class=\"wl-pos-lean-right\"></i><i class=\"wl-pos-right\"></i></span><span>Right · 0</span></h3>\n<p class=\"wl-empty\">None of your 5 Right sources has covered this story.</p>\n<h4 class=\"wl-sub\">Your Right Sources That Haven’t</h4>"))
		#expect(html.contains("<li class=\"wl-ring\"><span class=\"wl-ic\" aria-hidden=\"true\"><span class=\"wl-letter\">C</span></span><span class=\"wl-havent-name\">Calder &lt;Gazette&gt;</span></li>"))
		#expect(html.components(separatedBy: "<li class=\"wl-ring\">").count == 6)
		// Only the gap side lists them.
		#expect(!html.contains("Your Left Sources That Haven’t"))
		#expect(!html.contains("<span class=\"wl-havent-name\">Quiet Left</span>"))
	}

	@Test func closedGapKeepsItsCountsWithoutTheMarks() {
		let html = ArticleCoverageSection.html(for: makeContent(gap: makeGapBlock(isClosed: true)))

		#expect(html.contains("<span class=\"wl-gap-capsule\">Closed</span>"))
		#expect(html.contains("<span class=\"wl-sides wl-sides-of\">"))
		#expect(html.contains("<span class=\"wl-tile wl-ring\">"))
		#expect(html.contains("<h4 class=\"wl-sub\">Your Right Sources That Haven’t</h4>"))
		#expect(!html.contains(" wl-gap\">"))
		#expect(!html.contains("wl-zone"))
		#expect(!html.contains("wl-gap-group"))
	}

	// MARK: - CSS

	@Test func cssWritesEveryLeanColourForLightAndDark() {
		let css = ArticleCoverageSection.css

		for position in LeanScalePosition.allCases {
			#expect(css.contains("#wireloomCoverage .wl-pos-\(position.cssName) { color: \(position.lightHex); }"))
			#expect(css.contains("#wireloomCoverage .wl-pos-\(position.cssName) { color: \(position.darkHex); }"))
			#expect(css.contains("#wireloomCoverage .wl-col-\(position.cssName) { grid-column: \(position.index + 1); }"))
		}
		#expect(css.contains("@media (prefers-color-scheme: dark) { #wireloomCoverage .wl-pos-left { color: #4F86E8; }"))
		// The lean colours do not depend on variables a theme could drop.
		#expect(!css.contains("var(--wl-"))
	}

	@Test func cssIsScopedToTheSection() {
		let css = ArticleCoverageSection.css

		for line in css.components(separatedBy: "\n") where !line.isEmpty {
			#expect(line.hasPrefix("#wireloomCoverage") || line.hasPrefix("@media ") || line.hasPrefix("@container ") || line == "}", "Not scoped: \(line)")
		}
		// No placeholder is left behind.
		#expect(!css.contains("#coverage"))
		#expect(!css.contains("$"))
		// The renderer’s macro processor must find nothing to substitute.
		#expect(!css.contains("[["))
	}

	@Test func cssWrapsAnOutletNameOnlyAtSpaces() {
		let css = ArticleCoverageSection.css

		// Two lines at most, never split inside a word; a word too long for its chip ends in an ellipsis.
		#expect(css.contains("#wireloomCoverage .wl-tile-name { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; min-width: 0;"))
		#expect(css.contains("overflow: hidden; text-overflow: ellipsis; word-break: normal; overflow-wrap: normal; -webkit-hyphens: none; hyphens: none; }"))
		#expect(!css.contains("overflow-wrap: anywhere"))
	}

	@Test func cssFiltersBySideAndHasTheWideLayout() {
		let css = ArticleCoverageSection.css

		for side in CoverageSide.allCases {
			#expect(css.contains("#wireloomCoverage[data-wl-filter=\"\(side.rawValue)\"] .wl-group:not(.wl-group-\(side.rawValue)) { display: none; }"))
		}
		#expect(css.contains("@container wl-coverage (min-width: 33em) {"))
		#expect(css.contains("#wireloomCoverage[data-wl-filter=\"all\"] .wl-groups { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr));"))
		// Themes force `height: auto !important` on images; the icon has to outrank that.
		#expect(css.contains("#wireloomCoverage img.wl-icon { position: absolute; inset: 0; display: block; width: 100%; height: 100% !important;"))
	}

	// MARK: - Links

	@Test func linkEncodesBothIDs() {
		let link = ArticleCoverageSection.link(accountID: "a b", articleID: "https://x.y/?q=1&r=2")

		#expect(link == "wireloom-coverage://article?accountID=a%20b&articleID=https%3A%2F%2Fx%2Ey%2F%3Fq%3D1%26r%3D2")
	}

	@Test func coverageLinksAreRecognized() throws {
		let link = try #require(ArticleCoverageSection.link(accountID: "acct", articleID: "a1"))
		let url = try #require(URL(string: link))
		let webURL = try #require(URL(string: "https://example.com/article"))

		#expect(ArticleCoverageSection.isCoverageLink(url))
		#expect(ArticleCoverageSection.isCoverageLink(link))
		#expect(!ArticleCoverageSection.isCoverageLink(webURL))
		#expect(!ArticleCoverageSection.isCoverageLink("https://example.com/article"))
	}

	// MARK: - Icons

	@Test func sourceIconAddressCarriesTheFeedInHex() throws {
		let address = try #require(ArticleCoverageSection.iconURL(accountID: "acct", sourceID: "https://feeds.feedburner.com/example?format=xml"))
		let url = try #require(URL(string: address))
		let source = try #require(ArticleCoverageSection.iconSource(forIconURL: url))

		#expect(address.hasPrefix("nnwImageIcon://feed/61636374/"))
		// Nothing the style sheet hides images by can be in the address.
		#expect(!address.contains("feedburner"))
		#expect(ArticleCoverageSection.isSourceIconURL(url))
		#expect(source.accountID == "acct")
		#expect(source.sourceID == "https://feeds.feedburner.com/example?format=xml")
	}

	@Test func theArticleIconAddressIsNotASourceIcon() throws {
		let articleIconURL = try #require(URL(string: "nnwImageIcon:article-1"))
		let brokenURL = try #require(URL(string: "nnwImageIcon://feed/61636374/zz"))

		#expect(!ArticleCoverageSection.isSourceIconURL(articleIconURL))
		#expect(ArticleCoverageSection.iconSource(forIconURL: articleIconURL) == nil)
		#expect(ArticleCoverageSection.iconSource(forIconURL: brokenURL) == nil)
		#expect(ArticleCoverageSection.iconURL(accountID: "", sourceID: "https://example.com/feed") == nil)
	}
}

private extension ArticleCoverageSectionTests {

	/// Right is the gap: 4 of 5 Left, 1 of 2 Center, 0 of 5 Right.
	func makeGapBlock(isClosed: Bool = false) -> ArticleCoverageSection.GapBlock {
		let rightMissing = [
			ArticleCoverageSection.MissingSource(name: "Calder <Gazette>", position: .leanRight),
			ArticleCoverageSection.MissingSource(name: "Ridgeline Times", position: .leanRight),
			ArticleCoverageSection.MissingSource(name: "Stonebridge Review", position: nil),
			ArticleCoverageSection.MissingSource(name: "Alder Examiner", position: .right),
			ArticleCoverageSection.MissingSource(name: "Westmark Journal", position: .right)
		]
		let sides = [
			ArticleCoverageSection.GapSide(side: .left, covering: 4, active: 5, isGapSide: false, missingSources: [ArticleCoverageSection.MissingSource(name: "Quiet Left", position: .leanLeft)]),
			ArticleCoverageSection.GapSide(side: .center, covering: 1, active: 2, isGapSide: false, missingSources: [ArticleCoverageSection.MissingSource(name: "Quiet Center", position: .center)]),
			ArticleCoverageSection.GapSide(side: .right, covering: 0, active: 5, isGapSide: true, missingSources: rightMissing)
		]
		let chartLabel = "Your sources. Left: 4 of 5 covered it. Center: 1 of 2. Right: 0 of 5; about 2 would be expected if coverage matched your mix of sources."
		return ArticleCoverageSection.GapBlock(title: "Coverage Gap on the Right", capsule: isClosed ? "Closed" : "Strong", sentence: "None of your 5 Right sources has covered this story. 5 of your 7 Left and Center sources have.", isClosed: isClosed, sides: sides, chartLabel: chartLabel)
	}

	func makeEntry(_ sourceName: String, _ headline: String, articleID: String?, position: LeanScalePosition?, timeText: String? = nil, sourceID: String? = nil) -> ArticleCoverageSection.Entry {
		let link = articleID.flatMap { ArticleCoverageSection.link(accountID: "acct", articleID: $0) }
		var entry = ArticleCoverageSection.Entry(sourceName: sourceName, headline: headline, link: link)
		entry.position = position
		entry.timeText = timeText
		entry.iconURL = sourceID.flatMap { ArticleCoverageSection.iconURL(accountID: "acct", sourceID: $0) }
		return entry
	}

	/// Six sources: two Left (one of them the article being read), two Lean Left, one Center and one with no label.
	func makeContent(gap: ArticleCoverageSection.GapBlock? = nil, summaryLink: ArticleCoverageSection.SummaryLink? = nil) -> ArticleCoverageSection.Content {
		let summary = CoverageSummary(countsByPosition: [.left: 2, .leanLeft: 2, .center: 1], unlabelledCount: 1, gapSide: gap == nil ? nil : .right)

		let leftEntries = [
			makeEntry("Tom & Jerry Times", "Prices <rise> again", articleID: "a1", position: .left, timeText: "7h ago", sourceID: "https://tom.example/feed"),
			makeEntry("Second Source", "The article being read", articleID: nil, position: .left, timeText: "9h ago"),
			makeEntry("Third Source", "Third headline", articleID: "a3", position: .leanLeft, timeText: "3h ago"),
			makeEntry("Fourth Source", "Fourth headline", articleID: "a4", position: .leanLeft)
		]
		let centerEntries = [
			makeEntry("Center Source", "Center headline", articleID: "a5", position: .center)
		]
		let unlabelledEntries = [
			makeEntry("Unlabelled Daily", "Another headline", articleID: "a6", position: nil)
		]

		let columns = [
			ArticleCoverageSection.Column(side: .left, entries: leftEntries),
			ArticleCoverageSection.Column(side: .center, entries: centerEntries),
			ArticleCoverageSection.Column(side: .right, entries: [])
		]
		var content = ArticleCoverageSection.Content(summary: summary, columns: columns, unlabelledEntries: unlabelledEntries, summaryLink: summaryLink)
		content.gap = gap
		return content
	}
}
