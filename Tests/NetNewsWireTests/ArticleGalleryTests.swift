//
//  ArticleGalleryTests.swift
//  NetNewsWireTests
//
//  Tests for the photo gallery's CSS: every rule is scoped and outranks a
//  theme's, and a tile's shape doesn't depend on a height a theme can take away.
//  The gallery itself is built in the page by main.js.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor @Suite struct ArticleGalleryTests {

	@Test func everyRuleIsScopedToTheGallery() {
		let css = ArticleRenderer.galleryCSS
		let lines = css.components(separatedBy: "\n").filter { !$0.isEmpty }

		#expect(!lines.isEmpty)
		for line in lines {
			let isScoped = line.hasPrefix(ArticleRenderer.gallerySelector) || line.hasPrefix("@media (min-resolution: 2dppx) { \(ArticleRenderer.gallerySelector)") || line.hasPrefix("@supports not (-webkit-touch-callout: none) { \(ArticleRenderer.gallerySelector)")
			#expect(isScoped, "Not scoped: \(line)")
			#expect(line.hasSuffix("}"), "Not one rule to a line: \(line)")
		}
		#expect(css.components(separatedBy: "{").count == css.components(separatedBy: "}").count)
		#expect(!css.contains("#gallery"))
		// The renderer’s macro processor must find nothing to substitute.
		#expect(!css.contains("[["))
	}

	@Test func theSelectorOutranksAThemesClassAndElementRules() {
		#expect(ArticleRenderer.gallerySelector == ":is(html, #wl-gallery-rule) body .wl-gallery")
	}

	// The bundled themes force `height: auto !important` on `img` and `div`.
	@Test func aTilesShapeNeedsNoHeight() {
		let css = ArticleRenderer.galleryCSS

		#expect(css.contains(".wl-gallery-tile img:not(.activityIndicator) { display: block !important;"))
		#expect(css.contains("height: auto !important; min-height: 100% !important; max-height: none !important; aspect-ratio: 4 / 3 !important; object-fit: cover !important;"))
		#expect(css.contains("\(ArticleRenderer.gallerySelector) { display: grid !important; grid-template-columns: repeat(auto-fill, minmax("))
		#expect(css.contains("gap: 6px !important;"))
		#expect(css.contains("border-radius: 10px !important;"))
		#expect(css.contains(".wl-gallery-lead > .wl-gallery-tile:first-child { grid-column: span 2 !important; grid-row: span 2 !important; }"))
		// An opened lead tile spans the grid like any other: its rule names the lead tile, to outrank the rule above.
		#expect(css.contains(".wl-gallery-lead > .wl-gallery-tile.wl-gallery-open:first-child { grid-column: 1 / -1 !important; grid-row: auto !important; }"))
	}
}
