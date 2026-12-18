//
//  ArticleRenderer+Gallery.swift
//  Wireloom
//
//  Photo galleries: their CSS, and the gallery of an article's attached
//  pictures.
//
//  A gallery is made in two places, with the same markup:
//
//      <div class="wl-gallery">
//          <span class="wl-gallery-tile"><img …></span>
//          <span class="wl-gallery-tile"><a href="…"><img …></a></span>
//      </div>
//
//  - In the article's text, main.js (`wlBuildGalleries`) finds the pictures
//    that come in a run, or that make up an article, and moves them into a
//    grid.
//  - Pictures attached to the article (enclosures and Media RSS) are put
//    into a grid here, by `attachedGalleryHTML`, when there are two or more
//    to show after the article image, or one when the article image is
//    shown above (a second large picture, often the same photograph cropped
//    differently, looked wrong; one tile is small). The page arrives with
//    its grid, so nothing moves once it is shown.
//
//  Which classes a gallery of so many pictures has is one rule, written
//  twice: `galleryClassName(pictureCount:)` here and `wlGalleryClassName`
//  in main.js. Change both together.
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
//  and six on an iPad. Two pictures are always one row of two and three one
//  row of three, and four, five or seven pictures have fewer columns so their
//  rows come out full.
//

import Foundation
import RSCore
import Articles

extension ArticleRenderer {

	/// This many attached pictures or more are shown as a gallery. One is too, when the article image is shown above it.
	static let galleryMinimumAttachedPictureCount = 2
	/// A gallery of this many pictures or more, when the number is odd, shows its first one at twice the width and height.
	static let galleryMinimumPictureCountForLeadTile = 5

	/// The gallery’s classes for this many pictures. main.js has the same rule (`wlGalleryClassName`).
	///
	/// - 1 (the one picture attached to an article that has its article image above, or a gallery whose other
	///   pictures turned out to be repeats): one tile, half the width on an iPhone and a third on an iPad or a Mac.
	/// - 2: one row of two. 3: one row of three.
	/// - 4, 5 and 8: at most four columns. 7 and 10: at most five. Otherwise at most six.
	/// - An odd number, five or more: the first tile is twice the size, which leaves no half-filled row in two columns.
	static func galleryClassName(pictureCount: Int) -> String {
		var className = "wl-gallery"
		switch pictureCount {
		case 1:
			className += " wl-gallery-single"
		case 2:
			className += " wl-gallery-columns-2"
		case 3:
			className += " wl-gallery-columns-3"
		case 4, 5, 8:
			className += " wl-gallery-max-4"
		case 7, 10:
			className += " wl-gallery-max-5"
		default:
			break
		}
		if pictureCount >= galleryMinimumPictureCountForLeadTile && !pictureCount.isMultiple(of: 2) {
			className += " wl-gallery-lead"
		}
		return className
	}

	/// The article’s attached pictures as a gallery, for the enclosures. A picture’s title isn’t shown in the grid:
	/// it is the picture’s `title`, which the image viewer shows on iOS and the Mac shows as a tooltip, and its `alt`.
	static func attachedGalleryHTML(_ pictures: [Attachment]) -> String {
		let tiles = pictures.map { picture -> String in
			var attributes = "src=\"\(picture.url.escapingSpecialXMLCharacters)\""
			if let title = picture.title, !title.isEmpty {
				let escapedTitle = title.escapingSpecialXMLCharacters
				attributes += " alt=\"\(escapedTitle)\" title=\"\(escapedTitle)\""
			} else {
				attributes += " alt=\"\""
			}
			attributes += dimensionAttributes(picture)
			return "<span class=\"wl-gallery-tile\"><img \(attributes)></span>"
		}
		return "<div class=\"\(galleryClassName(pictureCount: pictures.count))\">\(tiles.joined())</div>"
	}

	/// What every gallery rule starts with. The ID is there for its weight alone.
	static let gallerySelector = ":is(html, #wl-gallery-rule) body .wl-gallery"

	/// The gallery's CSS, for after the theme's style sheet.
	static let galleryCSS: String = "\n" + galleryRules.replacingOccurrences(of: "#gallery", with: gallerySelector) + "\n"

	/// Written with `#gallery` for `gallerySelector`, one rule to a line.
	private static let galleryRules = """
	#gallery { display: grid !important; grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 30px) / 6)), 1fr)) !important; grid-auto-flow: row dense !important; gap: 6px !important; clear: both !important; float: none !important; position: static !important; box-sizing: border-box !important; width: auto !important; max-width: 100% !important; margin: 1.25em 0 !important; padding: 0 !important; border: 0 !important; background: none !important; box-shadow: none !important; line-height: 0 !important; text-align: start !important; text-indent: 0 !important; overflow: visible !important; }
	#gallery.wl-gallery-columns-2 { grid-template-columns: repeat(2, minmax(0, 1fr)) !important; }
	#gallery.wl-gallery-columns-3 { grid-template-columns: repeat(3, minmax(0, 1fr)) !important; }
	#gallery.wl-gallery-max-4 { grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 18px) / 4)), 1fr)) !important; }
	#gallery.wl-gallery-max-5 { grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 24px) / 5)), 1fr)) !important; }
	#gallery > .wl-gallery-tile { display: block !important; position: relative !important; float: none !important; box-sizing: border-box !important; min-width: 0 !important; margin: 0 !important; padding: 0 !important; overflow: hidden !important; border: 1px solid color-mix(in srgb, currentColor 14%, transparent) !important; border-radius: 10px !important; background: color-mix(in srgb, currentColor 6%, transparent) !important; }
	#gallery > .wl-gallery-tile.wl-repeat { display: none !important; }
	#gallery.wl-gallery-single { grid-template-columns: repeat(auto-fill, minmax(max(min(128px, calc(50% - 3px)), calc((100% - 12px) / 3)), 1fr)) !important; }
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
