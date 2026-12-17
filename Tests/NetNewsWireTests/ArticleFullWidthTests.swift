//
//  ArticleFullWidthTests.swift
//  NetNewsWireTests
//
//  Tests for the article filling the width on iPad: the page is marked and
//  given the extra rules only when asked, and every rule needs the mark.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor struct ArticleFullWidthTests {

	private let rendering = ArticleRenderer.Rendering(style: "body { max-width: 36em; }", html: "<p>Text</p>", title: "Title", baseURL: "https://example.com/")

	@Test func aPageThatFillsTheWidthIsMarkedAndGetsTheRulesLast() {
		let substitutions = ArticleRenderer.pageSubstitutions(rendering, windowScrollY: 12, fillsWidth: true)

		#expect(substitutions["html_class"] == "wl-ipad")
		#expect(substitutions["style"] == rendering.style + ArticleRenderer.fullWidthCSS)
		#expect(substitutions["body"] == rendering.html)
		#expect(substitutions["title"] == "Title")
		#expect(substitutions["baseURL"] == "https://example.com/")
		#expect(substitutions["windowScrollY"] == "12")
	}

	@Test func anyOtherPageHasNeitherTheMarkNorTheRules() {
		let substitutions = ArticleRenderer.pageSubstitutions(rendering, windowScrollY: 0, fillsWidth: false)

		#expect(substitutions["html_class"]?.isEmpty == true)
		#expect(substitutions["style"] == rendering.style)
	}

	#if os(macOS)
	@Test func theMacNeverFillsTheWidth() {
		#expect(!ArticleRenderer.fillsWidthOnThisDevice)
	}
	#endif

	@Test func everyRuleNeedsTheMarkAndIsForIOSOnly() {
		let css = ArticleRenderer.fullWidthCSS
		let lines = css.components(separatedBy: "\n").filter { !$0.isEmpty }

		#expect(lines.first == "@supports (-webkit-touch-callout: none) {")
		#expect(lines.last == "}")
		for line in lines.dropFirst().dropLast() {
			#expect(line.hasPrefix("html.\(ArticleRenderer.fullWidthHTMLClass) "), "Not scoped: \(line)")
			#expect(line.hasSuffix("}"), "Not one rule to a line: \(line)")
		}
		#expect(css.components(separatedBy: "{").count == css.components(separatedBy: "}").count)
		// The renderer’s macro processor must find nothing to substitute.
		#expect(!css.contains("[["))
	}

	@Test func theRulesTakeTheColumnWidthAwayAndKeepPicturesInTheWindow() {
		let css = ArticleRenderer.fullWidthCSS

		#expect(css.contains("html.wl-ipad body { max-width: none !important; }"))
		// The wrappers the bundled themes cap: Gray, Plum and Verdana Revival.
		#expect(css.contains(".barContent, .articleContent"))
		// Nothing inside the article’s own text loses its width limit.
		#expect(css.contains(":not(:is(#bodyContainer, #body-container, .articleBody, .article-body) *) { max-width: none !important; }"))
		#expect(css.contains(":is(img, video):not(#wireloomCoverage *) { max-height: 80vh; object-fit: contain; object-position: left center; }"))
		// Only the width limit is taken away: the side margins stay the theme’s.
		#expect(!css.contains("padding"))
		#expect(!css.contains("margin"))
	}
}
