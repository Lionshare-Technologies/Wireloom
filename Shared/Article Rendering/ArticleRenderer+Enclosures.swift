//
//  ArticleRenderer+Enclosures.swift
//  NetNewsWire
//
//  Created by Brent Simmons on 10/23/26.
//

import Foundation
import RSCore
import RSParser
import Articles

/// HTML for the `[[enclosures]]` substitution: players for audio and video, and images.
/// Styled with classes, since inline styles get stripped.
extension ArticleRenderer {

	private static let secondsPerMinute = 60
	private static let secondsPerHour = 3600
	/// A WordPress resized copy’s suffix, as in `heron-1024x683.jpg`, or a large upload’s scaled copy, as in `heron-scaled.jpg`.
	private static let wordPressSizeSuffix = #/-(?:\d+x\d+|scaled)(?=\.[A-Za-z0-9]+$)/#
	/// A high-resolution copy’s suffix, as in xkcd’s `home_advice_2x.png` or `icon@2x.png`.
	private static let highResolutionSuffix = #/[_@]([23])x(?=\.[A-Za-z0-9]+$)/#
	/// A smaller or cropped copy’s suffix, as in Hardware & Co’s `intel-core-logo_thumb.webp` and `intel-core-logo_preview.webp`.
	private static let thumbnailSuffix = #/_(?:thumb|preview)(?=\.[A-Za-z0-9]+$)/#

	/// Empty when there’s nothing to show. Skips attachments already in the body, including resized copies,
	/// since feeds often embed the same image they list as an enclosure.
	/// `posterURL` is the poster for video enclosures.
	///
	/// Wireloom: two or more pictures are shown as one photo gallery (`attachedGalleryHTML`), where the first
	/// of them was. Players and a single picture are shown as they always were, in the feed’s order.
	static func enclosuresHTML(attachments: [Attachment]?, body: String, bodyImageIdentities: Set<String>, posterURL: String?) -> String {
		let shownAttachments = (attachments ?? []).filter { !bodyContains($0.url, body: body, bodyImageIdentities: bodyImageIdentities) }
		let pictures = shownAttachments.filter { isPicture($0) }
		let showsGallery = pictures.count >= galleryMinimumAttachedPictureCount

		var enclosures = [String]()
		var hasGallery = false
		for attachment in shownAttachments {
			if showsGallery && isPicture(attachment) {
				if !hasGallery {
					enclosures.append(attachedGalleryHTML(pictures))
					hasGallery = true
				}
			} else if let html = enclosureHTML(attachment, posterURL: posterURL) {
				enclosures.append(html)
			}
		}
		guard !enclosures.isEmpty else {
			return ""
		}
		return "<div class=\"nnw-enclosures\">\n\(enclosures.joined(separator: "\n"))\n</div>"
	}

	/// True for an attachment `enclosureHTML` shows as an image.
	static func isPicture(_ attachment: Attachment) -> Bool {
		attachment.displayMedium == .image && ArticleRenderingSpecialCases.youTubeEmbedURL(forAttachmentURL: attachment.url) == nil
	}

	static func dimensionAttributes(_ attachment: Attachment) -> String {
		guard let width = attachment.width, let height = attachment.height else {
			return ""
		}
		return " width=\"\(width)\" height=\"\(height)\""
	}

	/// The `imageIdentity` of each of the body’s images, for spotting resized copies.
	static func bodyImageIdentities(_ body: String, baseURL: URL?) -> Set<String> {
		Set(HTMLImageParser.significantImageURLStrings(html: body, baseURL: baseURL, maximumCount: Int.max).compactMap(imageIdentity))
	}

	/// True when the body has `url`, a resized copy of the image at `url`, the YouTube video the image at `url` is a still of,
	/// or the top image that the Substack cover image at `url` duplicates.
	static func bodyContains(_ url: String, body: String, bodyImageIdentities: Set<String>) -> Bool {
		if bodyContainsURL(body, url) {
			return true
		}
		if ArticleRenderingSpecialCases.bodyEmbedsYouTubeVideo(stillImageURL: url, body: body) {
			return true
		}
		if ArticleRenderingSpecialCases.bodyHasSubstackTopImage(imageURL: url, body: body) {
			return true
		}
		guard let identity = imageIdentity(url) else {
			return false
		}
		return bodyImageIdentities.contains(identity)
	}

	/// A player or image for one attachment. Nil when it’s not something that can be shown.
	static func enclosureHTML(_ attachment: Attachment, posterURL: String?) -> String? {
		if let youTubeEmbedURL = ArticleRenderingSpecialCases.youTubeEmbedURL(forAttachmentURL: attachment.url) {
			let iframe = "<iframe src=\"\(youTubeEmbedURL)\"" + dimensionAttributes(attachment) + " allowfullscreen></iframe>"
			return "<div class=\"nnw-enclosure nnw-enclosure-video\">\(iframe)</div>"
		}

		guard let displayMedium = attachment.displayMedium else {
			return nil
		}

		let src = attachment.url.escapingSpecialXMLCharacters
		let mediaElement: String
		let captionHTML: String?

		switch displayMedium {
		case .audio:
			mediaElement = "<audio controls preload=\"none\" src=\"\(src)\"></audio>"
			captionHTML = audioCaptionHTML(attachment)
		case .video:
			var attributes = "controls preload=\"metadata\" playsinline src=\"\(src)\"" + dimensionAttributes(attachment)
			if let posterURL, !posterURL.isEmpty {
				attributes += " poster=\"\(posterURL.escapingSpecialXMLCharacters)\""
			}
			mediaElement = "<video \(attributes)></video>"
			captionHTML = attachment.title?.escapingSpecialXMLCharacters
		case .image:
			mediaElement = "<img src=\"\(src)\" alt=\"\"" + dimensionAttributes(attachment) + ">"
			captionHTML = attachment.title?.escapingSpecialXMLCharacters
		case .document, .executable:
			return nil
		}

		var html = "<div class=\"nnw-enclosure nnw-enclosure-\(displayMedium.rawValue)\">\(mediaElement)"
		if let captionHTML, !captionHTML.isEmpty {
			html += "<div class=\"nnw-enclosure-caption\">\(captionHTML)</div>"
		}
		html += "</div>"
		return html
	}

	/// When the article image is a high-resolution copy of a body image, as in xkcd’s `home_advice_2x.png`,
	/// the body image gets it as its `srcset`, so Retina displays show the sharper copy at the same size.
	static func addingHighResolutionSource(_ body: String, imageURL: String?, baseURL: URL?) -> String {
		guard let imageURL, let scale = imageURL.firstMatch(of: highResolutionSuffix)?.output.1, let identity = imageIdentity(imageURL) else {
			return body
		}
		let bodyImageURLs = HTMLImageParser.significantImageURLStrings(html: body, baseURL: baseURL, maximumCount: Int.max)
		guard let bodyImageURL = bodyImageURLs.first(where: { $0 != imageURL && imageIdentity($0) == identity }) else {
			return body
		}
		let srcset = " srcset=\"\(imageURL.escapingSpecialXMLCharacters) \(scale)x\""
		return HTMLImageAttributeInserter.insertingAttributes(srcset, intoImagesWithSource: bodyImageURL, html: body, baseURL: baseURL)
	}

	/// Wireloom: what makes two image URLs the same picture. Two URLs with the same identity are one picture:
	/// the article shows the first and leaves out the rest. main.js has the same rule (`wlImageIdentity`)
	/// for the images in the page.
	///
	/// 1. A resizing service that takes the picture’s address as a query parameter (`url`, `src`, `u`, `image`,
	///    `img` or `source`, as in `/_next/image?url=…photo.jpg&w=800`) stands for the address it wraps.
	/// 2. The scheme, host, port and fragment are ignored: copies are often served by a CDN or a resizing proxy
	///    that puts the original address in its path (`i0.wp.com/example.com/uploads/photo.jpg`).
	/// 3. The identity is the last two path components (the folder and the file name), lowercased.
	///    Two components, since some sites name every image `original.jpg` in its own folder.
	///    Different file names in one folder are always different pictures.
	/// 4. These are taken off the end of the file name, before its extension: a second extension an image
	///    optimizer adds (`photo.jpg.webp`), a WordPress size (`photo-1024x683.jpg`) or `-scaled`, a WordPress
	///    edit stamp (`photo-e1699999999999.jpg`), a high-resolution mark (`photo_2x.png`, `photo@2x.png`),
	///    and `_thumb` or `_preview`. Also an Engadget size prefix and a Brett Terpstra version number and crop marker.
	/// 5. When the file name has an image extension, the query is ignored (`?w=1024`, `?quality=75&strip=all&w=744`,
	///    `?resize=…`, `?fit=…`). When it has none (`/image.php?id=12`, `/photo/12345?w=800`), the query
	///    is part of the identity, without the parameters in `sizeQueryParameters`, since there the query may
	///    be what says which picture it is.
	///
	/// Nil when the string isn’t a URL or has no path.
	static func imageIdentity(_ urlString: String) -> String? {
		resolvedImageIdentity(urlString, unwrappingDepth: maximumUnwrappingDepth)
	}

	/// Attachments without the pictures a publisher names as crops (`crop-42679305.jpg`, `harbor-cropped.jpg`,
	/// `harbor_crop.jpg`), when the article has another attached picture too. Such a crop is cut from one of the
	/// article’s other pictures (the New York Post’s feed gives a crop as the enclosure and the whole picture
	/// as `media:content`), and showing both shows the picture twice. The whole picture is the one kept.
	/// When every attached picture is named as a crop, nothing is left out.
	static func removingCropsOfOtherPictures(_ attachments: [Attachment]) -> [Attachment] {
		let pictures = attachments.filter { $0.displayMedium == .image }
		let cropURLs = Set(pictures.filter { isNamedAsCrop($0.url) }.map { $0.url })
		guard !cropURLs.isEmpty, cropURLs.count < pictures.count else {
			return attachments
		}
		return attachments.filter { !cropURLs.contains($0.url) }
	}

	/// True when a word of the picture’s file name is `crop` or `cropped`.
	static func isNamedAsCrop(_ urlString: String) -> Bool {
		guard let identity = imageIdentity(urlString), let fileName = identity.split(separator: "/").last else {
			return false
		}
		let name = fileName.split(separator: ".").first ?? fileName
		let words = name.split { $0 == "-" || $0 == "_" }
		return words.contains { $0 == "crop" || $0 == "cropped" }
	}

	/// Image attachments, without the second and later copies of the same picture, and without copies of the pictures
	/// at `shownURLs`. Feeds often list one picture at two or three sizes (an enclosure, `media:content` and `media:thumbnail`).
	/// Attachments that aren’t images are all kept.
	static func removingRepeatedImages(_ attachments: [Attachment], shownURLs: Set<String> = []) -> [Attachment] {
		var shownIdentities = Set(shownURLs.compactMap { imageIdentity($0) })
		var result = [Attachment]()
		for attachment in attachments {
			if attachment.displayMedium == .image, let identity = imageIdentity(attachment.url) {
				if shownIdentities.contains(identity) {
					continue
				}
				shownIdentities.insert(identity)
			}
			result.append(attachment)
		}
		return result
	}

}

private extension ArticleRenderer {

	static let maximumUnwrappingDepth = 2
	/// A WordPress edited copy’s stamp, as in `heron-e1699999999999.jpg`.
	static let wordPressEditSuffix = #/-e\d{10,13}(?=\.[A-Za-z0-9]+$)/#
	static let imageExtensions: Set<String> = ["jpg", "jpeg", "jpe", "jfif", "png", "gif", "webp", "avif", "heic", "heif", "bmp", "tif", "tiff", "svg", "ico"]
	/// The extensions an image optimizer adds after the original one, as in `heron.jpg.webp`.
	static let addedImageExtensions = ["webp", "avif"]
	/// Query parameters with which a resizing service takes the address of the picture to resize.
	static let wrappedURLQueryParameters: Set<String> = ["url", "src", "u", "image", "img", "source"]
	/// Query parameters that ask for a size, crop, quality or format of the same picture.
	static let sizeQueryParameters: Set<String> = ["w", "h", "width", "height", "q", "quality", "fit", "crop", "resize", "zoom", "dpr", "auto", "fm", "format", "strip", "ssl", "name", "size"]

	static func resolvedImageIdentity(_ urlString: String, unwrappingDepth: Int) -> String? {
		guard let url = URL(string: urlString) else {
			return nil
		}
		let queryItems = URLComponents(string: urlString)?.queryItems ?? []
		if unwrappingDepth > 0, let wrappedURLString = wrappedImageURLString(queryItems) {
			return resolvedImageIdentity(wrappedURLString, unwrappingDepth: unwrappingDepth - 1)
		}

		// A component can hold a whole percent-encoded address (`…/fetch/w_1456/https%3A%2F%2Fexample.com%2Fphoto.jpg`),
		// or a path's slashes can themselves be encoded (`/wp-content%2Fuploads%2Fphoto.jpg`). The encoded path is
		// split, each part decoded, and split again, as `wlImageIdentity` in main.js does, so the result doesn't
		// depend on how Foundation decodes `%2F` in `URL.pathComponents`.
		let encodedPath = URLComponents(string: urlString)?.percentEncodedPath ?? url.path
		let pathComponents = encodedPath.split(separator: "/").flatMap { component in
			(component.removingPercentEncoding ?? String(component)).split(separator: "/").map { String($0) }
		}
		guard let lastPathComponent = pathComponents.last else {
			return nil
		}
		let engadgetFileName = ArticleRenderingSpecialCases.removingEngadgetImagePrefix(lastPathComponent, imageURL: urlString)
		let fileName = removingAddedImageExtension(ArticleRenderingSpecialCases.removingBrettTerpstraImageSuffixes(engadgetFileName, imageURL: urlString)).replacing(wordPressSizeSuffix, with: "").replacing(wordPressEditSuffix, with: "").replacing(highResolutionSuffix, with: "").replacing(thumbnailSuffix, with: "")
		let folderName = pathComponents.dropLast().suffix(1)
		let identity = (folderName + [fileName]).joined(separator: "/").lowercased()

		guard !hasImageExtension(fileName) else {
			return identity
		}
		let query = queryItems.filter { !sizeQueryParameters.contains($0.name.lowercased()) }.map { "\($0.name)=\($0.value ?? "")" }.sorted().joined(separator: "&")
		return query.isEmpty ? identity : identity + "?" + query
	}

	static func fileExtension(_ fileName: String) -> String? {
		guard let dotIndex = fileName.lastIndex(of: "."), dotIndex != fileName.startIndex else {
			return nil
		}
		return fileName[fileName.index(after: dotIndex)...].lowercased()
	}

	static func hasImageExtension(_ fileName: String) -> Bool {
		guard let lastExtension = fileExtension(fileName) else {
			return false
		}
		return imageExtensions.contains(lastExtension)
	}

	/// `heron.jpg.webp` becomes `heron.jpg`. A file name with one extension is returned as it is.
	static func removingAddedImageExtension(_ fileName: String) -> String {
		guard let addedExtension = fileExtension(fileName), addedImageExtensions.contains(addedExtension) else {
			return fileName
		}
		let shortenedFileName = String(fileName.dropLast(addedExtension.count + 1))
		return hasImageExtension(shortenedFileName) ? shortenedFileName : fileName
	}

	/// The address of the picture a resizing service was asked for, when a query parameter holds one.
	/// An address with no scheme gets a stand-in host, which the identity ignores.
	static func wrappedImageURLString(_ queryItems: [URLQueryItem]) -> String? {
		for queryItem in queryItems where wrappedURLQueryParameters.contains(queryItem.name.lowercased()) {
			guard let value = queryItem.value, !value.isEmpty else {
				continue
			}
			let path = value.prefix { $0 != "?" && $0 != "#" }
			guard let fileName = path.split(separator: "/").last, hasImageExtension(String(fileName)) else {
				continue
			}
			if value.contains("://") {
				return value
			}
			return "https://wrapped.invalid/" + String(value.drop { $0 == "/" })
		}
		return nil
	}

	/// Title (or file name, linked to the audio file), duration, and size, such as “Episode 311 · 1:54:09 · 54.9 MB”.
	static func audioCaptionHTML(_ attachment: Attachment) -> String {
		var components = [String]()
		if let title = attachment.title, !title.isEmpty {
			components.append(title.escapingSpecialXMLCharacters)
		} else if let fileName = fileName(attachment.url) {
			components.append("<a href=\"\(attachment.url.escapingSpecialXMLCharacters)\">\(fileName.escapingSpecialXMLCharacters)</a>")
		}
		if let durationInSeconds = attachment.durationInSeconds {
			components.append(durationString(durationInSeconds))
		}
		if let sizeInBytes = attachment.sizeInBytes {
			components.append(ByteCountFormatter.string(fromByteCount: Int64(sizeInBytes), countStyle: .file))
		}
		return components.joined(separator: " · ")
	}

	static func durationString(_ durationInSeconds: Int) -> String {
		let hours = durationInSeconds / secondsPerHour
		let minutes = (durationInSeconds % secondsPerHour) / secondsPerMinute
		let seconds = durationInSeconds % secondsPerMinute
		if hours > 0 {
			return String(format: "%d:%02d:%02d", hours, minutes, seconds)
		}
		return String(format: "%d:%02d", minutes, seconds)
	}

	static func fileName(_ urlString: String) -> String? {
		guard let lastPathComponent = URL(string: urlString)?.lastPathComponent, !lastPathComponent.isEmpty, lastPathComponent != "/" else {
			return nil
		}
		return lastPathComponent.removingPercentEncoding ?? lastPathComponent
	}

	/// Body HTML escapes `&` in attributes, so check both forms of the URL.
	static func bodyContainsURL(_ body: String, _ url: String) -> Bool {
		body.contains(url) || body.contains(url.escapingSpecialXMLCharacters)
	}
}
