//
//  ArticleRenderer+Gallery.swift
//  Wireloom
//
//  The CSS for photo galleries. main.js (`wlBuildGalleries`) finds the
//  pictures that come in a run, or that make up an article, and moves them
//  into a grid:
//
//      <div class="wl-gallery">
//          <span class="wl-gallery-tile"><img …></span>
//          <span class="wl-gallery-tile"><a href="…"><img …></a></span>
//      </div>
//
//  The rules are added after the article theme's style sheet, and they are
//  written so no theme can break them:
//
//  - Every rule starts with `gallerySelector`, whose `:is()` names an ID that
//    matches nothing. A selector with an ID in it outranks a theme's element
//    and class rules, and every declaration that matters is `!important`.
//  - The bundled themes force `height: auto !important` on `img` and `div`.
//    So no tile has a height: a tile's picture is as wide as the tile, and
//    `aspect-ratio` gives it its 4:3 shape with `height: auto`. A tile is a
//    `span`, which those rules leave alone.
//  - Greys are mixed from the theme's own text colour, so they suit any
//    background, light or dark.
//  - On iPad the article's pictures are no taller than 40% of the window
//    (ArticleRenderer+FullWidth.swift). A tile's picture is not held to that.
//
//  Columns: as many 128 px tiles as fit, at most six, never fewer than two.
//  That is two on an iPhone held upright, four or five in the Mac's column,
//  and six on an iPad. Three pictures are always one row of three, and four,
//  five or seven pictures have fewer columns so their rows come out full.
//

import Foundation

extension ArticleRenderer {

	/// What every gallery rule starts with. The ID is there for its weight alone.
	static let gallerySelector = ":is(html, #wl-gallery-rule) body .wl-gallery"

	/// The gallery's CSS, for after the theme's style sheet.
	static let galleryCSS: String = "\n" + galleryRules.replacingOccurrences(of: "#gallery", with: gallerySelector) + "\n"

	/// Written with `#gallery` for `gallerySelector`, one rule to a line.
	private static let galleryRules = """
	#gallery { display: grid !important; grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 30px) / 6)), 1fr)) !important; grid-auto-flow: row dense !important; gap: 6px !important; clear: both !important; float: none !important; position: static !important; box-sizing: border-box !important; width: auto !important; max-width: 100% !important; margin: 1.25em 0 !important; padding: 0 !important; border: 0 !important; background: none !important; box-shadow: none !important; line-height: 0 !important; text-align: start !important; text-indent: 0 !important; overflow: visible !important; }
	#gallery.wl-gallery-columns-3 { grid-template-columns: repeat(3, minmax(0, 1fr)) !important; }
	#gallery.wl-gallery-max-4 { grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 18px) / 4)), 1fr)) !important; }
	#gallery.wl-gallery-max-5 { grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 24px) / 5)), 1fr)) !important; }
	#gallery > .wl-gallery-tile { display: block !important; position: relative !important; float: none !important; box-sizing: border-box !important; min-width: 0 !important; margin: 0 !important; padding: 0 !important; overflow: hidden !important; border: 1px solid color-mix(in srgb, currentColor 14%, transparent) !important; border-radius: 10px !important; background: color-mix(in srgb, currentColor 6%, transparent) !important; }
	#gallery.wl-gallery-lead > .wl-gallery-tile:first-child { grid-column: span 2 !important; grid-row: span 2 !important; }
	#gallery .wl-gallery-tile :is(a, picture, .activityIndicatorWrap) { display: block !important; float: none !important; width: 100% !important; height: 100% !important; margin: 0 !important; padding: 0 !important; border: 0 !important; background: none !important; box-shadow: none !important; text-decoration: none !important; }
	#gallery .wl-gallery-tile img:not(.activityIndicator) { display: block !important; float: none !important; box-sizing: border-box !important; width: 100% !important; min-width: 0 !important; max-width: none !important; height: auto !important; min-height: 100% !important; max-height: none !important; aspect-ratio: 4 / 3 !important; object-fit: cover !important; object-position: center !important; margin: 0 !important; padding: 0 !important; border: 0 !important; border-radius: 0 !important; box-shadow: none !important; background: none !important; transform: none !important; }
	#gallery .wl-gallery-tile.wl-gallery-small img:not(.activityIndicator) { object-fit: scale-down !important; }
	#gallery .wl-gallery-tile :is(figcaption, br) { display: none !important; }
	#gallery > .wl-gallery-tile.wl-gallery-open, #gallery.wl-gallery-lead > .wl-gallery-tile.wl-gallery-open:first-child { grid-column: 1 / -1 !important; grid-row: auto !important; }
	#gallery .wl-gallery-tile.wl-gallery-open img:not(.activityIndicator) { width: auto !important; max-width: 100% !important; min-height: 0 !important; max-height: 85vh !important; aspect-ratio: auto !important; object-fit: contain !important; margin: 0 auto !important; }
	@media (min-resolution: 2dppx) { #gallery > .wl-gallery-tile { border-width: 0.5px !important; } }
	@supports not (-webkit-touch-callout: none) { #gallery .wl-gallery-tile img { cursor: zoom-in; } #gallery .wl-gallery-tile.wl-gallery-open img { cursor: zoom-out; } #gallery .wl-gallery-tile a img { cursor: pointer; } }
	"""
}
