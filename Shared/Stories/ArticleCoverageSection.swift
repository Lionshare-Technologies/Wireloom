//
//  ArticleCoverageSection.swift
//  Wireloom
//
//  The Coverage section the article renderer adds below an article that
//  belongs to a story with two or more sources: the coverage bar, a summary
//  line, and the story's sources in Left, Center and Right columns. It is
//  plain HTML and CSS that inherits the theme's fonts and text colours, so
//  it works with every article theme.
//

import Foundation
import RSCore
import Articles
import Account
import StoryKit

@MainActor struct ArticleCoverageSection {

	/// One source in the section, with the headline of its article.
	struct Entry: Hashable, Sendable {
		let sourceName: String
		let headline: String
		/// The link that opens the source's article in the app. Nil for the article being read.
		let link: String?
	}

	struct Column: Hashable, Sendable {
		let side: CoverageSide
		let entries: [Entry]
	}

	/// Everything the section shows.
	struct Content: Hashable, Sendable {
		let summary: CoverageSummary
		/// Left, Center and Right, in that order.
		let columns: [Column]
		/// Sources with no lean label.
		let unlabelledEntries: [Entry]
		/// The link that opens the AI Summary panel on the story. Nil when summaries are Disabled.
		let summaryLink: SummaryLink?
		/// Show Coverage Gap beside the summary link: the story has an open listed gap and
		/// Coverage Gaps is unlocked (Coverage Gaps design 7.2).
		var showsCoverageGapLink = false
		/// What an empty column says when its side can be tested: "None of your 3 Center
		/// sources has covered this story." Absent sides keep the general wording (design 10.4).
		var emptyColumnTexts = [CoverageSide: String]()
	}

	/// The `id` of the section's element.
	static let elementID = "wireloomCoverage"
	/// The scheme of the links that open a source's article in the app.
	static let linkScheme = "wireloom-coverage"
	/// A column lists this many sources; the rest are behind "and N more".
	static let maximumEntriesShown = 3

	private static let linkHost = "article"
	private static let accountIDQueryName = "accountID"
	private static let articleIDQueryName = "articleID"
	private static let maximumHeadlineLengthFromText = 140

	// MARK: - API

	/// The section's HTML for an article, or an empty string when the
	/// article's story has fewer than two sources.
	static func html(for article: Article) -> String {
		guard let coverageContent = content(for: article) else {
			return ""
		}
		return html(for: coverageContent)
	}

	/// JavaScript that brings the Coverage section of an already loaded
	/// article page up to date, adding or removing it as needed.
	static func updateScript(for article: Article) -> String? {
		let sectionHTML = html(for: article)
		guard let data = try? JSONEncoder().encode(sectionHTML), let htmlLiteral = String(data: data, encoding: .utf8) else {
			return nil
		}
		let signatureLiteral = "\"\(signature(for: sectionHTML))\""
		return """
		(function(html, signature) {
			var existing = document.getElementById('\(elementID)');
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
			if (!html) {
				return;
			}
			var bodyContainer = document.getElementById('bodyContainer');
			var parent = (bodyContainer && bodyContainer.parentNode) ? bodyContainer.parentNode : document.body;
			if (parent) {
				parent.insertAdjacentHTML('beforeend', html);
			}
		})(\(htmlLiteral), \(signatureLiteral));
		"""
	}

	// MARK: - Links

	/// The link that opens an article in the app.
	static func link(accountID: String, articleID: String) -> String? {
		guard let encodedAccountID = accountID.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
			  let encodedArticleID = articleID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
			return nil
		}
		return "\(linkScheme)://\(linkHost)?\(accountIDQueryName)=\(encodedAccountID)&\(articleIDQueryName)=\(encodedArticleID)"
	}

	static func isCoverageLink(_ url: URL) -> Bool {
		url.scheme?.caseInsensitiveCompare(linkScheme) == .orderedSame
	}

	static func isCoverageLink(_ urlString: String) -> Bool {
		urlString.lowercased().hasPrefix(linkScheme + ":")
	}

	/// The account ID and article ID a coverage link carries.
	static func articleKey(forLink url: URL) -> ArticleKey? {
		guard isCoverageLink(url), let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
			return nil
		}
		let accountID = queryItems.first { $0.name == accountIDQueryName }?.value
		let articleID = queryItems.first { $0.name == articleIDQueryName }?.value
		guard let accountID, let articleID, !accountID.isEmpty, !articleID.isEmpty else {
			return nil
		}
		return ArticleKey(accountID: accountID, articleID: articleID)
	}

	/// The article a coverage link opens, or nil when it is gone.
	static func article(forLink url: URL) -> Article? {
		guard let linkedArticleKey = articleKey(forLink: url) else {
			return nil
		}
		return article(for: linkedArticleKey)
	}

	/// The article with a key, or nil when it is gone. Also used by the AI
	/// Summary panel's Sources card, whose rows open a source's article.
	static func article(for key: ArticleKey) -> Article? {
		guard let account = AccountManager.shared.existingAccount(accountID: key.accountID) else {
			return nil
		}
		let articles = account.fetchArticles(.articleIDs([key.articleID]))
		return articles.first { $0.articleID == key.articleID }
	}

	// MARK: - Content

	static func content(for article: Article) -> Content? {
		let coordinator = StoryCoordinator.shared
		guard let story = coordinator.story(for: article), story.sourceCount > 1 else {
			return nil
		}
		let currentArticleKey = ArticleKey(accountID: article.accountID, articleID: article.articleID)
		let (labelledMembers, unlabelledMembers) = orderedMembers(of: story, currentArticleKey: currentArticleKey)

		var columns = [Column]()
		for side in CoverageSide.allCases {
			let sideMembers = labelledMembers.filter { $0.position.side == side }
			let entries = sideMembers.map { entry(for: $0.member, currentArticleKey: currentArticleKey) }
			columns.append(Column(side: side, entries: entries))
		}
		let unlabelledEntries = unlabelledMembers.map { entry(for: $0, currentArticleKey: currentArticleKey) }

		let summary = StoryCoverageProvider.shared.summary(for: story)
		var sectionContent = Content(summary: summary, columns: columns, unlabelledEntries: unlabelledEntries, summaryLink: summaryLink(for: story))
		sectionContent.showsCoverageGapLink = CoverageGapModel.shared.hasOpenGap(for: article)
		sectionContent.emptyColumnTexts = gapEmptyColumnTexts(for: story, columns: columns)
		return sectionContent
	}

	// MARK: - Sources

	/// One source of a story, for a menu that chooses which source's article to read.
	struct SourceChoice: Hashable, Sendable {
		/// The source's article: the one being read, or else the source's earliest in the story.
		let articleKey: ArticleKey
		let sourceName: String
		/// The source's lean label, such as "Lean Left". Nil when it has none.
		let leanName: String?
		/// Whether this is the source of the article being read.
		let isCurrent: Bool
	}

	/// The sources of an article's story in the order the section lists them: Left to Right, then
	/// the sources with no lean label. Empty when the article's story has fewer than two sources.
	static func sourceChoices(for article: Article) -> [SourceChoice] {
		guard let story = StoryCoordinator.shared.story(for: article), story.sourceCount > 1 else {
			return []
		}
		let currentArticleKey = ArticleKey(accountID: article.accountID, articleID: article.articleID)
		let (labelledMembers, unlabelledMembers) = orderedMembers(of: story, currentArticleKey: currentArticleKey)
		var choices = labelledMembers.map { labelled in
			SourceChoice(articleKey: labelled.member.id, sourceName: sourceName(for: labelled.member), leanName: labelled.position.name, isCurrent: labelled.member.id == currentArticleKey)
		}
		choices += unlabelledMembers.map { member in
			SourceChoice(articleKey: member.id, sourceName: sourceName(for: member), leanName: nil, isCurrent: member.id == currentArticleKey)
		}
		return choices
	}

	// MARK: - HTML

	static func html(for content: Content) -> String {
		var lines = [String]()
		lines.append("<section id=\"\(elementID)\" class=\"wl-coverage\" data-wl-signature=\"\(signature(for: content))\">")

		let title = NSLocalizedString("Coverage", comment: "Title of the article view section that lists a story’s sources")
		lines.append("<h2 class=\"wl-title\">\(title.escapingSpecialXMLCharacters)</h2>")
		// The section's first line: the link that opens the AI Summary panel on Story, and Show Coverage Gap.
		if content.summaryLink != nil || content.showsCoverageGapLink {
			lines.append(firstLineHTML(summaryLink: content.summaryLink, showsCoverageGapLink: content.showsCoverageGapLink))
		}
		lines.append(barHTML(for: content.summary))
		lines.append(summaryHTML(for: content.summary))

		lines.append("<div class=\"wl-columns\">")
		for column in content.columns {
			let emptyText = content.emptyColumnTexts[column.side] ?? emptyColumnText(for: column.side)
			lines.append(columnHTML(for: column, emptyText: emptyText))
		}
		lines.append("</div>")

		if !content.unlabelledEntries.isEmpty {
			let heading = columnHeading(NSLocalizedString("No Label", comment: "Shown where a feed or a story’s source has no lean label"), count: content.unlabelledEntries.count)
			lines.append("<div class=\"wl-unlabelled\">")
			lines.append("<h3 class=\"wl-column-title\">\(heading.escapingSpecialXMLCharacters)</h3>")
			lines.append(entriesHTML(for: content.unlabelledEntries))
			lines.append("</div>")
		}

		lines.append("</section>")
		return lines.joined(separator: "\n")
	}

	/// "LEFT · 2". The CSS makes it uppercase.
	static func columnHeading(_ name: String, count: Int) -> String {
		let format = NSLocalizedString("%@ · %lld", comment: "Heading of a coverage column: the side and its number of sources, such as “Left · 2”")
		return String.localizedStringWithFormat(format, name, count)
	}

	/// What an empty column says.
	static func emptyColumnText(for side: CoverageSide) -> String {
		switch side {
		case .left:
			NSLocalizedString("No source you follow on the Left has covered this story.", comment: "Shown in the Left coverage column when it is empty")
		case .center:
			NSLocalizedString("No Center source you follow has covered this story.", comment: "Shown in the Center coverage column when it is empty")
		case .right:
			NSLocalizedString("No source you follow on the Right has covered this story.", comment: "Shown in the Right coverage column when it is empty")
		}
	}

	/// "and 2 more".
	static func moreEntriesText(_ count: Int) -> String {
		let format = NSLocalizedString("and %lld more", comment: "Shown under a coverage column for the sources that are not listed")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - CSS

	/// The section's CSS, including the lean colours for light and dark mode.
	static let css: String = {
		var lightVariables = [String]()
		var darkVariables = [String]()
		var segmentRules = [String]()
		for position in LeanScalePosition.allCases {
			lightVariables.append("--wl-\(position.cssName): \(position.lightHex);")
			darkVariables.append("--wl-\(position.cssName): \(position.darkHex);")
			segmentRules.append("#\(elementID) .wl-seg-\(position.cssName) { background-color: var(--wl-\(position.cssName)); }")
		}

		var rules = [String]()
		rules.append(":root { \(lightVariables.joined(separator: " ")) }")
		rules.append("@media (prefers-color-scheme: dark) { :root { \(darkVariables.joined(separator: " ")) } }")
		rules.append(contentsOf: segmentRules)
		rules.append(layoutCSS.replacingOccurrences(of: "#coverage", with: "#\(elementID)"))
		rules.append(summaryLayoutCSS.replacingOccurrences(of: "#coverage", with: "#\(elementID)"))
		rules.append(contentsOf: gapCardCSSRules)
		return "\n" + rules.joined(separator: "\n") + "\n"
	}()

	private static let layoutCSS = """
	#coverage { clear: both; margin: 2.5em 0 1em 0; padding-top: 1em; border-top: 1px solid color-mix(in srgb, currentColor 18%, transparent); font-size: 0.9em; line-height: 1.35; text-align: start; }
	#coverage .wl-title { font-size: 1.2em; font-weight: 600; margin: 0 0 0.6em 0; padding: 0; border: none; }
	#coverage .wl-bar { display: flex; gap: 2px; height: 8px; max-width: 22em; margin: 0 0 0.5em 0; }
	#coverage .wl-seg { flex-basis: 0; min-width: 6px; border-radius: 4px; box-sizing: border-box; }
	#coverage .wl-seg-unlabelled { background-color: transparent; border: 1.5px solid color-mix(in srgb, currentColor 55%, transparent); }
	#coverage .wl-summary { margin: 0 0 1em 0; padding: 0; }
	#coverage .wl-flag { font-weight: 600; }
	#coverage .wl-columns { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); column-gap: 1.25em; }
	#coverage .wl-column-title { font-size: 0.8em; font-weight: 600; letter-spacing: 0.06em; text-transform: uppercase; opacity: 0.65; margin: 0 0 0.5em 0; padding: 0; border: none; }
	#coverage ul.wl-entries { list-style: none; margin: 0; padding: 0; }
	#coverage li.wl-entry { margin: 0 0 0.75em 0; padding: 0; }
	#coverage .wl-source { display: block; font-weight: 600; }
	#coverage .wl-headline { display: block; }
	#coverage span.wl-headline { opacity: 0.65; }
	#coverage .wl-empty { margin: 0; padding: 0; opacity: 0.65; }
	#coverage details.wl-more > summary { cursor: pointer; opacity: 0.65; margin: 0 0 0.75em 0; }
	#coverage .wl-unlabelled { margin: 0.5em 0 0 0; }
	"""
}

// MARK: - Private

private extension ArticleCoverageSection {

	typealias LabelledMember = (position: LeanScalePosition, member: StoryMember)

	/// One article per source, in the section's order: the labelled sources from Left to Right,
	/// then the sources with no lean label.
	static func orderedMembers(of story: Story, currentArticleKey: ArticleKey) -> (labelled: [LabelledMember], unlabelled: [StoryMember]) {
		// One article per source: the one being read, or else the source's earliest.
		var membersBySourceID = [String: StoryMember]()
		for member in story.members {
			if member.id == currentArticleKey || membersBySourceID[member.feedID] == nil {
				membersBySourceID[member.feedID] = member
			}
		}

		let coordinator = StoryCoordinator.shared
		var labelledMembers = [LabelledMember]()
		var unlabelledMembers = [StoryMember]()
		for (sourceID, member) in membersBySourceID {
			if let label = coordinator.leanLabel(forSourceID: sourceID), label.axisID == LeanScalePosition.axisID, let position = LeanScalePosition(positionID: label.positionID) {
				labelledMembers.append((position, member))
			} else {
				unlabelledMembers.append(member)
			}
		}
		labelledMembers.sort { lhs, rhs in
			if lhs.position.index != rhs.position.index {
				return lhs.position.index < rhs.position.index
			}
			return isOrderedBefore(lhs.member, rhs.member)
		}
		unlabelledMembers.sort { isOrderedBefore($0, $1) }
		return (labelledMembers, unlabelledMembers)
	}

	static func isOrderedBefore(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		if lhs.date != rhs.date {
			return lhs.date < rhs.date
		}
		return lhs.id < rhs.id
	}

	static func entry(for member: StoryMember, currentArticleKey: ArticleKey) -> Entry {
		let isCurrentArticle = member.id == currentArticleKey
		let entryLink = isCurrentArticle ? nil : link(accountID: member.accountID, articleID: member.articleID)
		return Entry(sourceName: sourceName(for: member), headline: headline(for: member), link: entryLink)
	}

	/// The feed's name, or the host of its URL when the feed cannot be found.
	static func sourceName(for member: StoryMember) -> String {
		let sourceID = member.feedID
		if let feed = AccountManager.shared.existingAccount(accountID: member.accountID)?.existingFeed(withURL: sourceID) {
			return feed.nameForDisplay
		}
		for account in AccountManager.shared.activeAccounts {
			if let feed = account.existingFeed(withURL: sourceID) {
				return feed.nameForDisplay
			}
		}
		return URL(string: sourceID)?.host() ?? sourceID
	}

	/// The article's title, or the start of its text when it has no title.
	static func headline(for member: StoryMember) -> String {
		if !member.title.isEmpty {
			return member.title
		}
		if member.leadText.count <= maximumHeadlineLengthFromText {
			return member.leadText
		}
		return String(member.leadText.prefix(maximumHeadlineLengthFromText)) + "…"
	}

	static func barHTML(for summary: CoverageSummary) -> String {
		var spans = [String]()
		for segment in summary.segments {
			let className: String
			switch segment.kind {
			case .position(let position):
				className = "wl-seg-\(position.cssName)"
			case .unlabelled:
				className = "wl-seg-unlabelled"
			}
			spans.append("<span class=\"wl-seg \(className)\" style=\"flex-grow: \(segment.count);\"></span>")
		}
		let label = summary.accessibilityDescription.escapingSpecialXMLCharacters
		return "<div class=\"wl-bar\" role=\"img\" aria-label=\"\(label)\">" + spans.joined() + "</div>"
	}

	static func summaryHTML(for summary: CoverageSummary) -> String {
		var text = summary.sourceCountText.escapingSpecialXMLCharacters
		if let gapFlagText = summary.gapFlagText {
			text += CoverageSummary.separator.escapingSpecialXMLCharacters
			text += "<span class=\"wl-flag\">\(gapFlagText.escapingSpecialXMLCharacters)</span>"
		}
		return "<p class=\"wl-summary\" aria-hidden=\"true\">\(text)</p>"
	}

	static func columnHTML(for column: Column, emptyText: String) -> String {
		var lines = [String]()
		let heading = columnHeading(column.side.name, count: column.entries.count)
		lines.append("<div class=\"wl-column wl-column-\(column.side.rawValue)\">")
		lines.append("<h3 class=\"wl-column-title\">\(heading.escapingSpecialXMLCharacters)</h3>")
		if column.entries.isEmpty {
			lines.append("<p class=\"wl-empty\">\(emptyText.escapingSpecialXMLCharacters)</p>")
		} else {
			lines.append(entriesHTML(for: column.entries))
		}
		lines.append("</div>")
		return lines.joined(separator: "\n")
	}

	/// The first few entries, and the rest inside a disclosure labelled "and N more".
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
		lines.append("<ul class=\"wl-entries\">")
		for entry in entries {
			let sourceName = entry.sourceName.escapingSpecialXMLCharacters
			let headline = entry.headline.escapingSpecialXMLCharacters
			lines.append("<li class=\"wl-entry\">")
			lines.append("<span class=\"wl-source\">\(sourceName)</span>")
			if let link = entry.link {
				lines.append("<a class=\"wl-headline\" href=\"\(link.escapingSpecialXMLCharacters)\">\(headline)</a>")
			} else {
				lines.append("<span class=\"wl-headline\">\(headline)</span>")
			}
			lines.append("</li>")
		}
		lines.append("</ul>")
		return lines.joined(separator: "\n")
	}

	/// Changes when the section's content does, so a loaded page can tell
	/// whether its section is current.
	static func signature(for content: Content) -> String {
		String(content.hashValue, radix: 36)
	}

	/// The signature inside a section's HTML, or an empty string for no section.
	static func signature(for sectionHTML: String) -> String {
		let marker = "data-wl-signature=\""
		guard let markerRange = sectionHTML.range(of: marker) else {
			return ""
		}
		let remainder = sectionHTML[markerRange.upperBound...]
		guard let endIndex = remainder.firstIndex(of: "\"") else {
			return ""
		}
		return String(remainder[..<endIndex])
	}
}
