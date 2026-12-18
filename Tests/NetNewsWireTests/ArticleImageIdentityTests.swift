//
//  ArticleImageIdentityTests.swift
//  NetNewsWireTests
//
//  Tests for showing a picture once: which addresses are the same picture,
//  and which of a feed's image attachments are left out as repeats.
//

import Foundation
import Testing
import Articles

@testable import NetNewsWire

@MainActor @Suite struct ArticleImageIdentityTests {

	private let imageURL = "https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg"

	@Test func theIdentityIsTheFolderAndTheFileName() {
		#expect(ArticleRenderer.imageIdentity(imageURL) == "12/harbor-fire.jpg")
		#expect(ArticleRenderer.imageIdentity("https://nypress.example/Uploads/Harbor-Fire.JPG") == "uploads/harbor-fire.jpg")
		#expect(ArticleRenderer.imageIdentity("https://nypress.example/") == nil)
	}

	@Test func copiesOfOnePictureHaveOneIdentity() {
		let copies = [
			"http://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg",
			imageURL + "?w=1024",
			imageURL + "?quality=75&strip=all&w=744",
			imageURL + "?resize=300%2C200",
			imageURL + "?fit=1200%2C800&ssl=1",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-1024x683.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-scaled.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-e1699999999999.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-e1699999999999-1024x683.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-1024x683.jpg.webp",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg.avif",
			"https://i0.wp.com/nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg?resize=640%2C427&ssl=1",
			"https://nypress.example/cdn-cgi/image/width=800,quality=80/https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg",
			"https://cdn.example/image/fetch/w_1456,c_limit,f_auto/https%3A%2F%2Fnypress.example%2Fwp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fharbor-fire.jpg",
			"https://nypress.example/_next/image?url=https%3A%2F%2Fnypress.example%2Fwp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fharbor-fire.jpg&w=828&q=75",
			"https://nypress.example/_next/image?url=%2Fwp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fharbor-fire.jpg&w=828",
			"https://images.proxy.example/?url=nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.jpg&w=600"
		]

		let identity = ArticleRenderer.imageIdentity(imageURL)
		for copy in copies {
			#expect(ArticleRenderer.imageIdentity(copy) == identity, "Not the same picture: \(copy)")
		}
	}

	@Test func differentPicturesHaveDifferentIdentities() {
		let others = [
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-2.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-crowd.jpg",
			"https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire.png",
			"https://nypress.example/wp-content/uploads/sites/2/2026/11/harbor-fire.jpg",
			"https://nypress.example/_next/image?url=%2Fwp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fharbor-crowd.jpg&w=828"
		]

		let identity = ArticleRenderer.imageIdentity(imageURL)
		for other in others {
			#expect(ArticleRenderer.imageIdentity(other) != identity, "Taken for the same picture: \(other)")
		}
	}

	// With no image extension, the query may be what says which picture it is.
	@Test func anAddressWithNoImageExtensionKeepsItsQuery() {
		#expect(ArticleRenderer.imageIdentity("https://x.example/image.php?id=12") != ArticleRenderer.imageIdentity("https://x.example/image.php?id=13"))
		#expect(ArticleRenderer.imageIdentity("https://x.example/image.php?id=12&w=300") == ArticleRenderer.imageIdentity("https://x.example/image.php?w=600&id=12"))
		#expect(ArticleRenderer.imageIdentity("https://x.example/image.php?id=12&w=300") == "image.php?id=12")
		#expect(ArticleRenderer.imageIdentity("https://pbs.example/media/GabcDEF?format=jpg&name=large") == ArticleRenderer.imageIdentity("https://pbs.example/media/GabcDEF?format=jpg&name=small"))
		#expect(ArticleRenderer.imageIdentity("https://x.example/photo/123") != ArticleRenderer.imageIdentity("https://x.example/photo/124"))
	}

	// A feed that lists its lead picture as an enclosure, as media:content and as media:thumbnail, each at its own size.
	@Test func anAttachmentThatRepeatsAnEarlierOneIsLeftOut() throws {
		let enclosure = try #require(Attachment(url: imageURL + "?quality=75&strip=all", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let mediaContent = try #require(Attachment(url: imageURL + "?quality=75&strip=all&w=1024", mimeType: nil, title: nil, sizeInBytes: nil, durationInSeconds: nil, width: 1024, height: 683, medium: .image))
		let otherImage = try #require(Attachment(url: "https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-crowd.jpg", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let audio = try #require(Attachment(url: "https://nypress.example/audio/harbor-fire.mp3", mimeType: "audio/mpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))

		let attachments = ArticleRenderer.removingRepeatedImages([enclosure, mediaContent, otherImage, audio, audio])

		#expect(attachments.map(\.url) == [enclosure.url, otherImage.url, audio.url, audio.url])
	}

	// The article image is shown as the primary image, and the feed lists a smaller copy of it as an enclosure.
	@Test func anAttachmentThatRepeatsAShownPictureIsLeftOut() throws {
		let resizedCopy = try #require(Attachment(url: "https://i0.wp.com/nypress.example/wp-content/uploads/sites/2/2026/12/harbor-fire-300x200.jpg", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let otherImage = try #require(Attachment(url: "https://nypress.example/wp-content/uploads/sites/2/2026/12/harbor-crowd.jpg", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))

		let attachments = ArticleRenderer.removingRepeatedImages([resizedCopy, otherImage], shownURLs: [imageURL])

		#expect(attachments.map(\.url) == [otherImage.url])
	}

	// The body has the picture at the size WordPress made after an edit, behind a resizing proxy.
	@Test func primaryImageSkippedWhenBodyHasEditedCopyBehindAProxy() {
		let body = "<p><img src=\"https://nypress.example/_next/image?url=https%3A%2F%2Fnypress.example%2Fwp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fharbor-fire-e1699999999999-1024x683.jpg&amp;w=828\"></p>"

		#expect(ArticleRenderer.primaryImage(imageLink: imageURL, thumbnailLink: nil, attachments: nil, body: body, bodyImageIdentities: ArticleRenderer.bodyImageIdentities(body, baseURL: nil)) == nil)
	}

	// New York Post on 2026-12-18 (host changed): every address has its path’s slashes, and its query’s `=` and `&`, percent-encoded.
	// One file is listed as the enclosure, as media:content at another size, and as media:thumbnail.
	@Test func copiesWithAPercentEncodedPathHaveOneIdentity() {
		let enclosureURL = "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F152538746.jpg?quality%3D90%26strip%3Dall"
		let copies = [
			"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F152538746.jpg?w%3D1024",
			"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F152538746.jpg?quality%3D90%26",
			"https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2F152538746.jpg?quality%3D90%26strip%3Dall%261797563321",
			"https://example.com/wp-content/uploads/sites/2/2026/12/152538746.jpg?quality=90&strip=all",
			"https://example.com/wp-content/uploads/sites/2/2026/12/152538746.jpg?w=1024"
		]

		#expect(ArticleRenderer.imageIdentity(enclosureURL) == "12/152538746.jpg")
		for copy in copies {
			#expect(ArticleRenderer.imageIdentity(copy) == "12/152538746.jpg", "Not the same picture: \(copy)")
		}
		#expect(ArticleRenderer.imageIdentity("https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Ffred-warner-54-san-francisco-152530399.jpg?w%3D1024") == "12/fred-warner-54-san-francisco-152530399.jpg")
	}

	// The New York Post's feed: the enclosure is a crop of the picture that media:content gives whole.
	@Test func aCropOfAnotherAttachedPictureIsLeftOut() throws {
		let crop = try #require(Attachment(url: "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fcrop-42679305.jpg?quality%3D90%26strip%3Dall", mimeType: "image/jpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))
		let whole = try #require(Attachment(url: "https://example.com/wp-content%2Fuploads%2Fsites%2F2%2F2026%2F12%2Fmayor-made-education-152358905.jpg?quality%3D90%26strip%3Dall", mimeType: nil, title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: .image))
		let audio = try #require(Attachment(url: "https://example.com/audio/crop-report.mp3", mimeType: "audio/mpeg", title: nil, sizeInBytes: nil, durationInSeconds: nil, width: nil, height: nil, medium: nil))

		#expect(ArticleRenderer.removingCropsOfOtherPictures([crop, whole, audio]) == [whole, audio])
		// With no other picture, the crop is the picture.
		#expect(ArticleRenderer.removingCropsOfOtherPictures([crop, audio]) == [crop, audio])

		#expect(ArticleRenderer.isNamedAsCrop("https://example.com/uploads/harbor-cropped.jpg"))
		#expect(ArticleRenderer.isNamedAsCrop("https://example.com/uploads/harbor_crop.jpg?w=800"))
		#expect(!ArticleRenderer.isNamedAsCrop("https://example.com/uploads/crops-fail-in-drought.jpg"))
		#expect(!ArticleRenderer.isNamedAsCrop("https://example.com/uploads/harbor.jpg"))
	}
}
