//
//  ArticleCoverageSection.swift
//  Wireloom
//
//  The Coverage section the article renderer adds below an article that
//  belongs to a story with two or more sources. From the top: the title and
//  the source count; for a story with a coverage gap, the gap's title,
//  strength and sentence; the plot (each source on its position of the
//  five-point scale, with the Left, Center and Right totals under it); the
//  Show Details and Summarize Story buttons; the All, Left, Center, Right
//  filter; and one row per source, grouped by side.
//
//  It is plain HTML and CSS. The CSS (ArticleCoverageSection+CSS.swift) is
//  scoped to the section and writes its own colours, so it works with every
//  article theme. The filter and the source icons are finished by a few
//  lines in main.js.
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
		/// The source's lean position. Nil for a source with no lean label.
		var position: LeanScalePosition?
		/// When the source reported, such as "7h ago".
		var timeText: String?
		/// The address of the source's icon, for the web view's icon handler.
		var iconURL: String?

		/// Whether this is the article being read.
		var isCurrent: Bool {
			link == nil
		}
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
		/// The story's coverage gap, when the section shows it: its title and sentence, the
		/// counts of the reader's sources on each side, and the sources that have not covered it.
		var gap: GapBlock?
		/// What an empty side says when it can be tested: "None of your 3 Center
		/// sources has covered this story." Other sides keep the general wording (design 10.4).
		var emptyColumnTexts = [CoverageSide: String]()
	}

	/// The `id` of the section's element.
	static let elementID = "wireloomCoverage"
	/// The scheme of the links that open a source's article in the app.
	static let linkScheme = "wireloom-coverage"
	/// A side lists this many sources; the rest are behind "and N more".
	static let maximumEntriesShown = 3
	/// A position of the plot draws this many sources; the rest are a "+N" tile.
	static let maximumTilesShown = 4

	private static let linkHost = "article"
	private static let accountIDQueryName = "accountID"
	private static let articleIDQueryName = "articleID"
	private static let maximumHeadlineLengthFromText = 140

	// MARK: - API

	/// The section's HTML for an article, or an empty string when the
	/// article's story has fewer than two sources. `isShownFromCoverageGaps`
	/// is true for an article opened from Coverage Gaps, where a closed gap is shown too.
	static func html(for article: Article, isShownFromCoverageGaps: Bool = false) -> String {
		guard let coverageContent = content(for: article, isShownFromCoverageGaps: isShownFromCoverageGaps) else {
			return ""
		}
		return html(for: coverageContent)
	}

	/// JavaScript that brings the Coverage section of an already loaded
	/// article page up to date, adding or removing it as needed. A section
	/// that is replaced keeps the side its filter was showing.
	static func updateScript(for article: Article, isShownFromCoverageGaps: Bool = false) -> String? {
		let sectionHTML = html(for: article, isShownFromCoverageGaps: isShownFromCoverageGaps)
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
					var filter = existing.getAttribute('\(filterAttribute)');
					existing.outerHTML = html;
					var updated = document.getElementById('\(elementID)');
					if (updated && filter && typeof wlSetCoverageFilter === 'function') {
						wlSetCoverageFilter(updated, filter);
					}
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

	static func content(for article: Article, isShownFromCoverageGaps: Bool = false) -> Content? {
		let coordinator = StoryCoordinator.shared
		guard let story = coordinator.story(for: article), story.sourceCount > 1 else {
			return nil
		}
		let currentArticleKey = ArticleKey(accountID: article.accountID, articleID: article.articleID)
		let (labelledMembers, unlabelledMembers) = orderedMembers(of: story, currentArticleKey: currentArticleKey)
		let now = Date()

		var columns = [Column]()
		for side in CoverageSide.allCases {
			let sideMembers = labelledMembers.filter { $0.position.side == side }
			let entries = sideMembers.map { entry(for: $0.member, position: $0.position, currentArticleKey: currentArticleKey, now: now) }
			columns.append(Column(side: side, entries: entries))
		}
		let unlabelledEntries = unlabelledMembers.map { entry(for: $0, position: nil, currentArticleKey: currentArticleKey, now: now) }

		let summary = StoryCoverageProvider.shared.summary(for: story)
		var sectionContent = Content(summary: summary, columns: columns, unlabelledEntries: unlabelledEntries, summaryLink: summaryLink(for: story))
		sectionContent.gap = gapBlock(for: article, isShownFromCoverageGaps: isShownFromCoverageGaps)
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
		lines.append("<section id=\"\(elementID)\" class=\"wl-coverage\" data-wl-signature=\"\(signature(for: content))\" \(filterAttribute)=\"\(filterAll)\">")

		let title = NSLocalizedString("Coverage", comment: "Title of the article view section that lists a story’s sources")
		lines.append("<div class=\"wl-top\"><h2 class=\"wl-title\">\(title.escapingSpecialXMLCharacters)</h2> <span class=\"wl-count\">\(content.summary.sourceCountText.escapingSpecialXMLCharacters)</span></div>")
		if let gap = content.gap {
			lines.append(gapHeaderHTML(for: gap))
		}
		lines.append(plotHTML(for: content))
		let buttons = buttonsHTML(summaryLink: content.summaryLink, showsGapDetails: content.gap != nil)
		if !buttons.isEmpty {
			lines.append(buttons)
		}
		lines.append(filterHTML(for: content))
		lines.append(groupsHTML(for: content))

		lines.append("</section>")
		return lines.joined(separator: "\n")
	}

	/// "LEFT · 2". The CSS makes it uppercase.
	static func columnHeading(_ name: String, count: Int) -> String {
		let format = NSLocalizedString("%@ · %lld", comment: "Heading of a coverage column: the side and its number of sources, such as “Left · 2”")
		return String.localizedStringWithFormat(format, name, count)
	}

	/// What an empty side says.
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

	/// "No Label": the group of sources with no lean label.
	static var noLabelTitle: String {
		NSLocalizedString("No Label", comment: "Shown where a feed or a story’s source has no lean label")
	}

	/// When a source reported, relative to now: "7h ago".
	static func relativeTimeText(for date: Date, now: Date) -> String {
		// Never in the future, and never "0 seconds ago".
		let reportDate = min(date, now.addingTimeInterval(-60.0))
		return relativeTimeFormatter.localizedString(for: reportDate, relativeTo: now)
	}

	private static let relativeTimeFormatter: RelativeDateTimeFormatter = {
		let formatter = RelativeDateTimeFormatter()
		formatter.unitsStyle = .abbreviated
		return formatter
	}()

	/// Changes when the section's content does, so a loaded page can tell
	/// whether its section is current.
	static func signature(for content: Content) -> String {
		String(content.hashValue, radix: 36)
	}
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

	static func entry(for member: StoryMember, position: LeanScalePosition?, currentArticleKey: ArticleKey, now: Date) -> Entry {
		let isCurrentArticle = member.id == currentArticleKey
		let entryLink = isCurrentArticle ? nil : link(accountID: member.accountID, articleID: member.articleID)
		var sourceEntry = Entry(sourceName: sourceName(for: member), headline: headline(for: member), link: entryLink)
		sourceEntry.position = position
		sourceEntry.timeText = relativeTimeText(for: member.date, now: now)
		sourceEntry.iconURL = iconURL(accountID: member.accountID, sourceID: member.feedID)
		return sourceEntry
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
