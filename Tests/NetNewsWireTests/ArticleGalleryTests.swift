//
//  ArticleGalleryTests.swift
//  NetNewsWireTests
//
//  Tests for the photo gallery's CSS: every rule is scoped and outranks a
//  theme's, and a tile's shape doesn't depend on a height a theme can take away.
//  A gallery in the article's text is built in the page by main.js. The gallery
//  of an article's attached pictures is built by the renderer, and tested here.
//

import Foundation
import Testing
import Articles

@testable import NetNewsWire

@MainActor @Suite struct ArticleGalleryTests {

	@Test func everyRuleIsScopedToTheGallery() {
		let css = ArticleRenderer.galleryCSS
		let lines = css.components(separatedBy: "\n").filter { !$0.isEmpty }

		#expect(!lines.isEmpty)
		for line in lines {
			let isScoped = line.hasPrefix(ArticleRenderer.gallerySelector) || line.hasPrefix("@media (min-resolution: 2dppx) { \(ArticleRenderer.gallerySelector)") || line.hasPrefix("@supports not (-webkit-touch-callout: none) { \(ArticleRenderer.gallerySelector)") || line.hasPrefix("@media (prefers-reduced-motion: reduce) { \(ArticleRenderer.gallerySelector)") || line.hasPrefix("@keyframes wl-gallery-")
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

	// A tile waiting for its picture (main.js adds wl-gallery-loading) hides the picture and shows the activity indicator.
	// One whose picture failed or timed out (wl-gallery-failed) shows the failure symbol. Neither can be tapped.
	@Test func aLoadingOrFailedTileShowsItsIndicatorAndCantBeTapped() {
		let css = ArticleRenderer.galleryCSS

		#expect(css.contains(".wl-gallery-tile:is(.wl-gallery-loading, .wl-gallery-failed) img:not(.activityIndicator) { opacity: 0 !important; }"))
		#expect(css.contains(".wl-gallery-tile:is(.wl-gallery-loading, .wl-gallery-failed) * { pointer-events: none !important; }"))
		#expect(css.contains(".wl-gallery-tile:is(.wl-gallery-loading, .wl-gallery-failed)::after { content: \"\" !important;"))
		#expect(css.contains(".wl-gallery-tile.wl-gallery-loading::after { -webkit-mask: url(\"\(ArticleRenderer.galleryLoadingIndicatorURL)\") center / contain no-repeat !important;"))
		#expect(css.contains("animation: wl-gallery-loading-spin 0.8s steps(8) infinite, wl-gallery-loading-appear 0.2s ease-out 0.5s both !important;"))
		#expect(css.contains(".wl-gallery-tile.wl-gallery-failed::after { width: 26px !important;"))
		#expect(css.contains("mask: url(\"\(ArticleRenderer.galleryFailedIndicatorURL)\") center / contain no-repeat !important;"))
		#expect(css.contains("@keyframes wl-gallery-loading-spin {"))
		#expect(css.contains("@keyframes wl-gallery-loading-appear {"))
		// The masks' quotes are single, so they can sit inside url("…"), and their # is encoded.
		for url in [ArticleRenderer.galleryLoadingIndicatorURL, ArticleRenderer.galleryFailedIndicatorURL] {
			#expect(!url.contains("\""))
			#expect(!url.contains("#"))
		}
	}

	// MARK: - Attached pictures

	private func picture(_ name: String, title: String? = nil, width: Int? = nil, height: Int? = nil) throws -> Articles.Attachment {
		try #require(Attachment(url: "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F\(name).jpg?w%3D1024", mimeType: nil, title: title, sizeInBytes: nil, durationInSeconds: nil, width: width, height: height, medium: .image))
	}

	private func tile(_ name: String) -> String {
		"<span class=\"wl-gallery-tile\"><img src=\"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F\(name).jpg?w%3D1024\" alt=\"\"></span>"
	}

	private func enclosuresHTML(_ attachments: [Articles.Attachment], body: String = "One sentence.") -> String {
		ArticleRenderer.enclosuresHTML(attachments: attachments, body: body, bodyImageIdentities: ArticleRenderer.bodyImageIdentities(body, baseURL: nil), posterURL: nil)
	}

	// main.js has the same rule (`wlGalleryClassName`).
	@Test func aGallerysClassesComeFromItsNumberOfPictures() {
		let expected = [
			1: "wl-gallery wl-gallery-single",
			2: "wl-gallery wl-gallery-columns-2",
			3: "wl-gallery wl-gallery-columns-3",
			4: "wl-gallery wl-gallery-max-4",
			5: "wl-gallery wl-gallery-max-4 wl-gallery-lead",
			6: "wl-gallery",
			7: "wl-gallery wl-gallery-max-5 wl-gallery-lead",
			8: "wl-gallery wl-gallery-max-4",
			9: "wl-gallery wl-gallery-lead",
			10: "wl-gallery wl-gallery-max-5",
			11: "wl-gallery wl-gallery-lead",
			12: "wl-gallery"
		]
		for (count, className) in expected {
			#expect(ArticleRenderer.galleryClassName(pictureCount: count) == className, "\(count) pictures")
		}
	}

	// New York Post on 2026-12-18 (host changed), “49ers’ fan invasion of Chargers on another level”: the text is one sentence
	// with no image, and the pictures are an image enclosure and four media:content images. The enclosure is the article image.
	@Test func attachedPicturesAfterTheArticleImageAreAGallery() throws {
		let enclosure = try #require(Attachment(url: "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fnewspress-collage-e83v6j5ej-1797581260112.jpg?quality%3D90%26strip%3Dall%261797563321", mimeType: "image/jpeg", title: nil, sizeInBytes: 880136, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let names = ["fred-warner-54-san-francisco-152530399", "san-francisco-49ers-fans-look-152526256", "2-donte-jackson-26-los-152529441", "nick-bosa-97-san-francisco-152530339"]
		var attachments = try [enclosure] + names.map { try picture($0) }
		let body = "The most common color on display, some 500 miles south of the 49ers’ home at Levi’s Stadium? Red."
		let bodyImageIdentities = ArticleRenderer.bodyImageIdentities(body, baseURL: nil)

		let primaryMedia = try #require(ArticleRenderer.primaryMedia(imageLink: nil, thumbnailLink: nil, attachments: attachments, articleTitle: "49ers’ fan invasion of Chargers on another level", body: body, bodyImageIdentities: bodyImageIdentities, includesImage: true))
		#expect(primaryMedia.html == "<div class=\"nnw-primary-media\"><div class=\"nnw-primary-image\"><img src=\"\(enclosure.url)\" alt=\"\"></div></div>")
		attachments.removeAll { primaryMedia.attachmentURLs.contains($0.url) }
		attachments = ArticleRenderer.removingRepeatedImages(attachments, shownURLs: primaryMedia.attachmentURLs)

		let html = ArticleRenderer.enclosuresHTML(attachments: attachments, body: body, bodyImageIdentities: bodyImageIdentities, posterURL: nil)

		#expect(html == "<div class=\"nnw-enclosures\">\n<div class=\"wl-gallery wl-gallery-max-4\">\(names.map { tile($0) }.joined())</div>\n</div>")
	}

	@Test func twoThreeFourAndFiveAttachedPicturesAreAGallery() throws {
		let names = ["a", "b", "c", "d", "e"]
		let classNames = [2: "wl-gallery wl-gallery-columns-2", 3: "wl-gallery wl-gallery-columns-3", 4: "wl-gallery wl-gallery-max-4", 5: "wl-gallery wl-gallery-max-4 wl-gallery-lead"]
		for (count, className) in classNames {
			let shownNames = Array(names.prefix(count))
			let html = try enclosuresHTML(shownNames.map { try picture($0) })

			#expect(html == "<div class=\"nnw-enclosures\">\n<div class=\"\(className)\">\(shownNames.map { tile($0) }.joined())</div>\n</div>", "\(count) pictures")
		}
	}

	@Test func oneAttachedPictureIsShownAsItAlwaysWas() throws {
		let html = try enclosuresHTML([picture("a", title: "The harbor at dawn", width: 1024, height: 683)])

		#expect(html == "<div class=\"nnw-enclosures\">\n<div class=\"nnw-enclosure nnw-enclosure-image\"><img src=\"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fa.jpg?w%3D1024\" alt=\"\" width=\"1024\" height=\"683\"><div class=\"nnw-enclosure-caption\">The harbor at dawn</div></div>\n</div>")
	}

	// With the article image above the text, one attached picture is one small tile.
	@Test func oneAttachedPictureUnderAnArticleImageIsATile() throws {
		let body = "One sentence."
		let attachedPicture = try picture("a")
		let html = ArticleRenderer.enclosuresHTML(attachments: [attachedPicture], body: body, bodyImageIdentities: ArticleRenderer.bodyImageIdentities(body, baseURL: nil), posterURL: nil, hasArticleImage: true)

		#expect(html == "<div class=\"nnw-enclosures\">\n<div class=\"wl-gallery wl-gallery-single\">\(tile("a"))</div>\n</div>")
	}

	// The gallery goes where the first picture was, and the players keep their places around it.
	@Test func playersKeepTheirPlacesAroundTheGallery() throws {
		let firstAudio = try #require(Attachment(url: "https://example.com/audio/one.mp3", mimeType: "audio/mpeg", title: "One", sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let secondAudio = try #require(Attachment(url: "https://example.com/audio/two.mp3", mimeType: "audio/mpeg", title: "Two", sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let document = try #require(Attachment(url: "https://example.com/files/report.pdf", mimeType: "application/pdf", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))

		let html = try enclosuresHTML([firstAudio, picture("a"), document, secondAudio, picture("b")])

		let firstPlayer = "<div class=\"nnw-enclosure nnw-enclosure-audio\"><audio controls preload=\"none\" src=\"https://example.com/audio/one.mp3\"></audio><div class=\"nnw-enclosure-caption\">One</div></div>"
		let secondPlayer = "<div class=\"nnw-enclosure nnw-enclosure-audio\"><audio controls preload=\"none\" src=\"https://example.com/audio/two.mp3\"></audio><div class=\"nnw-enclosure-caption\">Two</div></div>"
		#expect(html == "<div class=\"nnw-enclosures\">\n\(firstPlayer)\n<div class=\"wl-gallery wl-gallery-columns-2\">\(tile("a") + tile("b"))</div>\n\(secondPlayer)\n</div>")
	}

	// A picture’s title isn’t shown in the grid: it is the picture’s `title` and `alt`.
	@Test func aTilesTitleIsItsTitleAndDescription() throws {
		let html = try enclosuresHTML([picture("a", title: "Fans in the “cheap” seats <3 & \"Red\"", width: 1024, height: 683), picture("b", title: "")])

		let escapedTitle = "Fans in the “cheap” seats &lt;3 &amp; &quot;Red&quot;"
		#expect(html.contains("<span class=\"wl-gallery-tile\"><img src=\"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fa.jpg?w%3D1024\" alt=\"\(escapedTitle)\" title=\"\(escapedTitle)\" width=\"1024\" height=\"683\"></span>"))
		#expect(html.contains(tile("b")))
		#expect(!html.contains("nnw-enclosure-caption"))
		#expect(!html.contains("nnw-enclosure-image"))
	}

	// The feed lists one picture twice, and another is the article image at another size: two pictures are left, which is a gallery.
	@Test func repeatsAreLeftOutBeforeTheGalleryIsMade() throws {
		let heroURL = "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fhero.jpg?quality%3D90%26strip%3Dall"
		let copyOfA = try #require(Attachment(url: "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fa.jpg?quality%3D90%26", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let attachments = try ArticleRenderer.removingRepeatedImages([picture("hero"), picture("a"), copyOfA, picture("b")], shownURLs: [heroURL])

		#expect(enclosuresHTML(attachments) == "<div class=\"nnw-enclosures\">\n<div class=\"wl-gallery wl-gallery-columns-2\">\(tile("a") + tile("b"))</div>\n</div>")
	}

	// One of two attached pictures is already in the text: the other is shown as a single picture always was.
	@Test func aPictureInTheTextIsNotInTheGallery() throws {
		let body = "<p><img src=\"https://example.com/wp-content/uploads/sites/2/2026/12/a.jpg?quality=90&amp;strip=all\"></p>"

		let html = try enclosuresHTML([picture("a"), picture("b")], body: body)

		#expect(html == "<div class=\"nnw-enclosures\">\n<div class=\"nnw-enclosure nnw-enclosure-image\"><img src=\"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fb.jpg?w%3D1024\" alt=\"\"></div>\n</div>")
	}

	// On iPad a picture in an enclosure is no taller than 40% of the window. A gallery isn’t inside an `nnw-enclosure`, and its tiles say so themselves.
	@Test func tilesAreNotHeldToTheiPadHeightCap() throws {
		let html = try enclosuresHTML([picture("a"), picture("b")])

		#expect(!html.contains("class=\"nnw-enclosure "))
		#expect(ArticleRenderer.fullWidthCSS.contains(".nnw-primary-media, .nnw-enclosure) :is(img, video):not(#wireloomCoverage *) { max-height: 40vh;"))
		#expect(ArticleRenderer.galleryCSS.contains("max-height: none !important; aspect-ratio: 4 / 3 !important;"))
	}

	// A tile main.js hides as a repeat stays hidden: the tile rule’s `display` would otherwise outrank core.css.
	@Test func aHiddenTileStaysHidden() {
		#expect(ArticleRenderer.galleryCSS.contains("\(ArticleRenderer.gallerySelector) > .wl-gallery-tile.wl-repeat { display: none !important; }"))
	}
}
