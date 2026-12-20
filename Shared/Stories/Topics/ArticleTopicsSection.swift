//
//  ArticleTopicsSection.swift
//  Wireloom
//
//  The Topics block the article renderer adds after an article's text and
//  above its Coverage section (Technotes/Wireloom11Design.md, section 5): a
//  line, the small heading "Topics", and the article's topics as chips. A
//  followed topic's chip is filled with the accent colour and has a check;
//  the others are neutral. An article with no topics gets nothing. The block
//  does not depend on the Coverage section: an article in no story has it too.
//
//  It is plain HTML and CSS, built like the Coverage section
//  (ArticleCoverageSection.swift): the CSS is scoped to the block's ID and
//  mixes its greys from the theme's own text colour, so it follows every
//  article theme in light and dark. A chip is a link with the Coverage
//  section's scheme, so the web views intercept it the same way; it carries
//  the topic's ID.
//

import Foundation
import RSCore
import Articles
import StoryKit

@MainActor enum ArticleTopicsSection {

	/// One topic of the article.
	struct Chip: Hashable, Sendable {
		let topicID: String
		let name: String
		let isFollowed: Bool
	}

	/// The `id` of the block's element.
	static let elementID = "wireloomTopics"

	private static let linkHost = "topic"
	private static let topicIDQueryName = "id"

	// MARK: - API

	/// The article's topics, followed ones first, each group in name order.
	static func chips(for article: Article) -> [Chip] {
		let store = TopicStore.shared
		return store.topics(for: article).map { Chip(topicID: $0.id, name: $0.name, isFollowed: store.isFollowed($0)) }
	}

	/// The block's HTML for an article, or an empty string when the article has no topics.
	static func html(for article: Article) -> String {
		html(for: chips(for: article))
	}

	/// JavaScript that brings the Topics block of an already loaded article
	/// page up to date, adding or removing it as needed. A new block goes
	/// just above the Coverage section, or last when the page has none (the
	/// Coverage section is always added at the end, so it stays below).
	static func updateScript(for article: Article) -> String? {
		let articleChips = chips(for: article)
		let blockHTML = html(for: articleChips)
		guard let data = try? JSONEncoder().encode(blockHTML), let htmlLiteral = String(data: data, encoding: .utf8) else {
			return nil
		}
		let signatureLiteral = "\"\(articleChips.isEmpty ? "" : signature(for: articleChips))\""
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
			var coverage = document.getElementById('\(ArticleCoverageSection.elementID)');
			if (coverage) {
				coverage.insertAdjacentHTML('beforebegin', html);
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

	/// The link of a topic's chip. It has the Coverage section's scheme, so it is intercepted with its links.
	static func link(topicID: String) -> String? {
		guard let encodedTopicID = topicID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
			return nil
		}
		return "\(ArticleCoverageSection.linkScheme)://\(linkHost)?\(topicIDQueryName)=\(encodedTopicID)"
	}

	/// True when `url` is a topic's chip.
	static func isTopicLink(_ url: URL) -> Bool {
		ArticleCoverageSection.isCoverageLink(url) && url.host()?.lowercased() == linkHost
	}

	/// The topic ID a chip's link carries, or nil when `url` is not such a link.
	static func topicID(forLink url: URL) -> String? {
		guard isTopicLink(url), let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
			return nil
		}
		guard let topicID = queryItems.first(where: { $0.name == topicIDQueryName })?.value, !topicID.isEmpty else {
			return nil
		}
		return topicID
	}

	// MARK: - HTML

	static func html(for chips: [Chip]) -> String {
		guard !chips.isEmpty else {
			return ""
		}
		var lines = [String]()
		lines.append("<section id=\"\(elementID)\" class=\"wl-topics\" data-wl-signature=\"\(signature(for: chips))\">")
		lines.append("<h2 class=\"wl-topics-title\">\(TopicStrings.title.escapingSpecialXMLCharacters)</h2>")
		lines.append("<ul class=\"wl-topics-list\">")
		for chip in chips {
			lines.append(chipHTML(for: chip))
		}
		lines.append("</ul>")
		lines.append("</section>")
		return lines.joined(separator: "\n")
	}

	/// Changes when the block's content does, so a loaded page can tell whether its block is current.
	static func signature(for chips: [Chip]) -> String {
		String(chips.hashValue, radix: 36)
	}

	// MARK: - CSS

	/// The block's CSS. Added after the article theme's style sheet, with the Coverage section's.
	static let css: String = {
		var expanded = baseCSS.replacingOccurrences(of: "#topics", with: "#\(elementID)")
		let colors = ["$secondary": textColor(62), "$tertiary": textColor(34), "$raised": textColor(12)]
		for (placeholder, color) in colors {
			expanded = expanded.replacingOccurrences(of: placeholder, with: color)
		}
		return "\n" + expanded + "\n"
	}()
}

// MARK: - Private

private extension ArticleTopicsSection {

	static func chipHTML(for chip: Chip) -> String {
		let name = chip.name.escapingSpecialXMLCharacters
		let nameHTML = "<span class=\"wl-topic-name\">\(name)</span>"
		let stateClass = chip.isFollowed ? "wl-topic-on" : "wl-topic-off"
		let contentHTML = chip.isFollowed ? checkGlyph + nameHTML : nameHTML
		let label = chip.isFollowed ? TopicStrings.followedChipAccessibilityLabel(chip.name) : chip.name
		// A topic whose link cannot be written is shown, and is not a link.
		guard let chipLink = link(topicID: chip.topicID) else {
			return "<li><span class=\"wl-topic \(stateClass)\" aria-label=\"\(label.escapingSpecialXMLCharacters)\">\(contentHTML)</span></li>"
		}
		return "<li><a class=\"wl-topic \(stateClass)\" href=\"\(chipLink.escapingSpecialXMLCharacters)\" aria-label=\"\(label.escapingSpecialXMLCharacters)\">\(contentHTML)</a></li>"
	}

	/// A check, before a followed topic's name.
	static let checkGlyph = "<svg class=\"wl-topic-check\" viewBox=\"0 0 24 24\" aria-hidden=\"true\"><path d=\"M5 12.5l4.5 4.5L19 7.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>"

	/// The theme's text colour at a strength, over whatever is behind it, as the Coverage section mixes its greys.
	static func textColor(_ percent: Int) -> String {
		"color-mix(in srgb, currentColor \(percent)%, transparent)"
	}

	// Written with `#topics` for the block's ID, and `$secondary`, `$tertiary` and `$raised` for the greys.
	// Every rule starts with the ID, which outranks a theme's element and class rules, and the block resets what
	// themes commonly set on the elements it uses. Sizes are in `em`, so the block follows the article text size,
	// with the design's 13 px text and 28 px height as floors. A followed chip is filled with the theme's accent
	// colour, or its link colour when the theme names no accent, with white text; the others have the neutral fill
	// of the Coverage section's plain button.
	static let baseCSS = """
	#topics { clear: both; margin: 2.5em 0 1em 0; padding: 1.5em 0 0 0; border-top: 1px solid $tertiary; font-family: -apple-system, system-ui, "Helvetica Neue", sans-serif; font-size: var(--article-text-size, 1em); font-style: normal; font-weight: 400; line-height: 1.3; letter-spacing: normal; text-align: start; text-transform: none; word-break: normal; overflow-wrap: break-word; -webkit-hyphens: manual; hyphens: manual; }
	#topics h2, #topics ul, #topics li, #topics span, #topics a { box-sizing: border-box; margin: 0; padding: 0; border: 0; max-width: none; float: none; font: inherit; letter-spacing: inherit; text-transform: inherit; text-indent: 0; text-decoration: none; text-shadow: none; background: none; list-style: none; }
	#topics h2, #topics ul, #topics li, #topics span, #topics svg, #topics svg * { color: inherit; }
	#topics a:hover { text-decoration: none; }
	#topics .wl-topics-title { margin-bottom: 0.8em; font-size: max(11px, 0.76em); line-height: 1.4; font-weight: 600; letter-spacing: 0.04em; text-transform: uppercase; color: $secondary; }
	#topics .wl-topics-list { display: flex; flex-wrap: wrap; gap: 8px; }
	#topics .wl-topics-list li { display: block; min-width: 0; max-width: 100%; }
	#topics .wl-topic { position: relative; display: inline-flex; align-items: center; gap: 0.3em; max-width: 100%; min-height: max(28px, 2.15em); padding: 0.2em 0.85em; border-radius: 1.08em; font-size: max(13px, 0.8em); line-height: 1.25; font-weight: 500; -webkit-tap-highlight-color: transparent; }
	#topics a.wl-topic::after { content: ""; position: absolute; inset: -4px 0; }
	#topics a.wl-topic:active { opacity: 0.6; }
	#topics .wl-topic-name { min-width: 0; overflow-wrap: anywhere; }
	#topics .wl-topic-off, #topics .wl-topic-off * { color: inherit; }
	#topics .wl-topic-off { background-color: $raised; }
	#topics .wl-topic-on { background-color: var(--primary-accent-color, currentColor); }
	#topics .wl-topic-on .wl-topic-name, #topics .wl-topic-on .wl-topic-check, #topics .wl-topic-on .wl-topic-check * { color: #fff; }
	#topics .wl-topic-check { flex: none; width: 1em; height: 1em; }
	#topics a.wl-topic:focus-visible { outline: 2px solid currentColor; outline-offset: 1px; }
	"""
}
