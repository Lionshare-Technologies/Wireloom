//
//  ArticleRenderer+FullWidth.swift
//  Wireloom
//
//  On iPad the article fills the width of its window, with only the side
//  margins the theme has on iPhone (20 px in every bundled theme). The
//  themes cap the text column (`max-width` on `body` or on a wrapper), which
//  is what the Mac keeps and what an iPhone never reaches in portrait.
//
//  Nothing here edits a theme. The page is marked with a class on `<html>`
//  when it is made for an iPad, and the rules below are added after the
//  theme's style sheet (and after the Coverage section's), so they apply to
//  bundled themes and to themes the reader has installed. A page made for an
//  iPhone or for the Mac has neither the class nor the rules.
//

import Foundation
#if os(iOS)
import UIKit
#endif

extension ArticleRenderer {

	/// The class on the page's `<html>` element when the article fills the width.
	static let fullWidthHTMLClass = "wl-ipad"

	/// True on iPad, at every window size. False on iPhone and on the Mac.
	static var fillsWidthOnThisDevice: Bool {
		#if os(iOS)
		return UIDevice.current.userInterfaceIdiom == .pad
		#else
		return false
		#endif
	}

	/// What `page.html`'s macros are replaced with. With `fillsWidth`, `fullWidthCSS` comes after every
	/// other style and the `<html>` element gets `fullWidthHTMLClass`; without it the page has neither.
	static func pageSubstitutions(_ rendering: Rendering, windowScrollY: Int, fillsWidth: Bool) -> [String: String] {
		[
			"title": rendering.title,
			"baseURL": rendering.baseURL,
			"style": fillsWidth ? rendering.style + fullWidthCSS : rendering.style,
			"body": rendering.html,
			"windowScrollY": String(windowScrollY),
			"html_class": fillsWidth ? fullWidthHTMLClass : ""
		]
	}

	/// The rules that take a theme's column width away, for a page whose `<html>` has `fullWidthHTMLClass`.
	/// Every rule starts with that class, and the block is for iOS only, as the themes' own iOS blocks are.
	///
	/// - The width caps: `body`, every element the article's text is inside, the blocks the bundled themes
	///   cap by name, and the page's top-level sections. Only `max-width` is changed: the side margins stay
	///   the theme's own. Elements inside the article's own text keep the themes' `max-width: 100%`.
	/// - Pictures and video in the article keep their own size up to the full width (nothing is scaled up),
	///   and are no taller than 40% of the window. `object-fit` keeps the shape of a picture whose width
	///   comes from its `width` attribute; it then sits at the start of the box that attribute gives it.
	/// - The Coverage section needs nothing here: it spans the width in its wide layout.
	static let fullWidthCSS = """

	@supports (-webkit-touch-callout: none) {
	html.wl-ipad body { max-width: none !important; }
	html.wl-ipad body :has(#bodyContainer, #body-container, .articleBody, .article-body):not(:is(#bodyContainer, #body-container, .articleBody, .article-body) *) { max-width: none !important; }
	html.wl-ipad :is(#bodyContainer, #body-container, .articleBody, .article-body, article, header, .barContent, .articleContent, .headerContainer, .header-container, .feedHeader, .headerTable, .articleTitle, .article-title):not(:is(#bodyContainer, #body-container, .articleBody, .article-body) *) { max-width: none !important; }
	html.wl-ipad body > :is(header, main, article, section, footer, nav) { max-width: none !important; }
	html.wl-ipad :is(#bodyContainer, #body-container, .articleBody, .article-body, .nnw-primary-media, .nnw-enclosure) :is(img, video):not(#wireloomCoverage *) { max-height: 40vh; object-fit: contain; object-position: left center; }
	html.wl-ipad :is(#bodyContainer, #body-container, .articleBody, .article-body, .nnw-primary-media, .nnw-enclosure) :is(img, video):not(#wireloomCoverage *):dir(rtl) { object-position: right center; }
	}

	"""
}
