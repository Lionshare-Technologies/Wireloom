//
//  TimelineRowLayoutTests.swift
//  NetNewsWireTests
//
//  Tests for which of the nine layouts a row of the article list has, and
//  for the size of the logo that stands in for a missing picture.
//

import Foundation
import CoreGraphics
import Testing

@testable import NetNewsWire

@MainActor struct TimelineRowLayoutTests {

	/// One row of the table in TimelineRowLayout.swift: the layout of a row that has a picture, by kind of list.
	private struct TableRow {
		let thumbnails: TimelineThumbnailsDisplay
		let feedIcons: TimelineFeedIconsDisplay
		let mixedLists: TimelineRowLayout.Name
		let singleFeed: TimelineRowLayout.Name
		let storyLists: TimelineRowLayout.Name
	}

	private static let noThumbnails = TimelineThumbnailsDisplay.none

	private static let table = [
		TableRow(thumbnails: noThumbnails, feedIcons: .automatic, mixedLists: .a, singleFeed: .a, storyLists: .f),
		TableRow(thumbnails: noThumbnails, feedIcons: .always, mixedLists: .a, singleFeed: .a, storyLists: .f),
		TableRow(thumbnails: noThumbnails, feedIcons: .never, mixedLists: .b, singleFeed: .b, storyLists: .f),
		TableRow(thumbnails: .small, feedIcons: .automatic, mixedLists: .c, singleFeed: .c, storyLists: .g),
		TableRow(thumbnails: .small, feedIcons: .always, mixedLists: .i, singleFeed: .i, storyLists: .g),
		TableRow(thumbnails: .small, feedIcons: .never, mixedLists: .c, singleFeed: .c, storyLists: .g),
		TableRow(thumbnails: .large, feedIcons: .automatic, mixedLists: .e, singleFeed: .e, storyLists: .h),
		TableRow(thumbnails: .large, feedIcons: .always, mixedLists: .d, singleFeed: .d, storyLists: .h),
		TableRow(thumbnails: .large, feedIcons: .never, mixedLists: .e, singleFeed: .e, storyLists: .h)
	]

	/// The layout a row has when it has no picture, given the layout it has with one.
	private static func nameWithoutPicture(_ name: TimelineRowLayout.Name, feedIcons: TimelineFeedIconsDisplay) -> TimelineRowLayout.Name {
		switch name {
		case .a, .b, .f:
			name
		case .c:
			feedIcons == .never ? .b : .c
		case .d, .i:
			.a
		case .e:
			.b
		case .g, .h:
			.f
		}
	}

	// MARK: - The Table

	@Test func tableCoversEveryCombinationOfTheTwoSettings() {
		#expect(Self.table.count == TimelineThumbnailsDisplay.allCases.count * TimelineFeedIconsDisplay.allCases.count)
		for thumbnails in TimelineThumbnailsDisplay.allCases {
			for feedIcons in TimelineFeedIconsDisplay.allCases {
				#expect(Self.table.filter { $0.thumbnails == thumbnails && $0.feedIcons == feedIcons }.count == 1)
			}
		}
	}

	@Test func rowsWithAPictureHaveTheLayoutInTheTable() {
		for row in Self.table {
			// A list of several feeds.
			let mixedLists = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: false, automaticShowsLogo: true, hasPicture: true)
			// A single feed’s list, which is treated the same.
			let singleFeed = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: false, automaticShowsLogo: false, hasPicture: true)
			let storyLists = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: true, automaticShowsLogo: false, hasPicture: true)

			// With Thumbnails at None no row has a picture slot, whatever the article has.
			#expect(mixedLists == TimelineRowLayout(row.mixedLists), "\(row.thumbnails) \(row.feedIcons) mixed lists")
			#expect(singleFeed == TimelineRowLayout(row.singleFeed), "\(row.thumbnails) \(row.feedIcons) single feed")
			#expect(storyLists == TimelineRowLayout(row.storyLists), "\(row.thumbnails) \(row.feedIcons) story lists")
		}
	}

	@Test func rowsWithoutAPictureHaveTheLayoutWithoutIt() {
		for row in Self.table {
			let mixedLists = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: false, automaticShowsLogo: true, hasPicture: false)
			let singleFeed = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: false, automaticShowsLogo: false, hasPicture: false)
			let storyLists = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: true, automaticShowsLogo: false, hasPicture: false)

			#expect(mixedLists.name == Self.nameWithoutPicture(row.mixedLists, feedIcons: row.feedIcons), "\(row.thumbnails) \(row.feedIcons) mixed lists")
			#expect(singleFeed.name == Self.nameWithoutPicture(row.singleFeed, feedIcons: row.feedIcons), "\(row.thumbnails) \(row.feedIcons) single feed")
			#expect(storyLists.name == Self.nameWithoutPicture(row.storyLists, feedIcons: row.feedIcons), "\(row.thumbnails) \(row.feedIcons) story lists")

			// Only a C row with no picture has a stand-in logo, and only when feed icons aren’t off.
			for rowLayout in [mixedLists, singleFeed, storyLists] {
				#expect(rowLayout.pictureSlotShowsLogo == (rowLayout.name == .c))
			}
		}
	}

	@Test func storyListsNeverShowALogoWhateverAutomaticDecides() {
		for row in Self.table {
			for hasPicture in [true, false] {
				let rowLayout = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: true, automaticShowsLogo: true, hasPicture: hasPicture)

				#expect(!rowLayout.showsLogo)
				#expect(!rowLayout.pictureSlotShowsLogo)
				#expect(!rowLayout.showsFeedName)
				#expect(rowLayout.name == (hasPicture ? row.storyLists : .f))
			}
		}
	}

	@Test func automaticDependsOnThumbnailsAlone() {
		// Automatic shows logos with no thumbnails and not with small ones, whatever kind of list it is.
		let withNoThumbnails = TimelineRowLayout.layout(thumbnails: Self.noThumbnails, feedIcons: .automatic, isStoryList: false, automaticShowsLogo: true, hasPicture: false)
		let withSmallThumbnails = TimelineRowLayout.layout(thumbnails: .small, feedIcons: .automatic, isStoryList: false, automaticShowsLogo: true, hasPicture: true)

		#expect(withNoThumbnails == TimelineRowLayout(.a))
		#expect(withSmallThumbnails == TimelineRowLayout(.c))
	}

	// MARK: - What a Layout Shows

	@Test func whatEachLayoutShows() {
		let logoLayouts: [TimelineRowLayout.Name] = [.a, .d, .i]
		let leadingPictureLayouts: [TimelineRowLayout.Name] = [.c, .g]
		let largePictureLayouts: [TimelineRowLayout.Name] = [.d, .e, .h]
		let storyLayouts: [TimelineRowLayout.Name] = [.f, .g, .h]

		for name in [TimelineRowLayout.Name.a, .b, .c, .d, .e, .f, .g, .h, .i] {
			let rowLayout = TimelineRowLayout(name)

			#expect(rowLayout.showsLogo == logoLayouts.contains(name))
			#expect(rowLayout.pictureIsLeading == leadingPictureLayouts.contains(name))
			#expect((rowLayout.picture == .below) == largePictureLayouts.contains(name))
			#expect((rowLayout.picture == .trailing) == (name == .i))
			#expect(rowLayout.showsPictureSlot == (leadingPictureLayouts.contains(name) || largePictureLayouts.contains(name) || name == .i))
			#expect(rowLayout.showsFeedName == !storyLayouts.contains(name))
			// A row never has both a logo at its top left and a picture where a logo would be.
			#expect(!(rowLayout.showsLogo && rowLayout.pictureIsLeading))
		}
	}

	@Test func listShowsLogosExactlyWhenItsRowsDo() {
		for row in Self.table {
			for isStoryList in [true, false] {
				for automaticShowsLogo in [true, false] {
					let listShowsLogos = TimelineRowLayout.showsLogo(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: isStoryList, automaticShowsLogo: automaticShowsLogo)
					var listUsesStandInLogos = false
					for hasPicture in [true, false] {
						let rowLayout = TimelineRowLayout.layout(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: isStoryList, automaticShowsLogo: automaticShowsLogo, hasPicture: hasPicture)
						#expect(rowLayout.showsLogo == listShowsLogos)
						listUsesStandInLogos = listUsesStandInLogos || rowLayout.pictureSlotShowsLogo
					}
					#expect(TimelineRowLayout.usesStandInLogo(thumbnails: row.thumbnails, feedIcons: row.feedIcons, isStoryList: isStoryList, automaticShowsLogo: automaticShowsLogo) == listUsesStandInLogos)
				}
			}
		}
	}

	// MARK: - The Stand-In Logo’s Size

	private let slotSize = CGSize(width: 76.0, height: 76.0)

	@Test func logoWithEnoughPixelsIsDrawnAtTheFeedIconSize() {
		let pixelSize = CGSize(width: 512.0, height: 512.0)

		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: slotSize, screenScale: 2.0) == slotSize)
		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: CGSize(width: 48.0, height: 48.0), screenScale: 2.0) == CGSize(width: 48.0, height: 48.0))
		#expect(TimelineRowLayout.standInLogoSize(pixelSize: CGSize(width: 152.0, height: 152.0), maximumSize: slotSize, screenScale: 2.0) == slotSize)
	}

	@Test func logoWithFewerPixelsIsDrawnAtItsSharpSize() {
		let pixelSize = CGSize(width: 96.0, height: 96.0)

		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: slotSize, screenScale: 2.0) == CGSize(width: 48.0, height: 48.0))
		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: slotSize, screenScale: 3.0) == CGSize(width: 32.0, height: 32.0))
	}

	@Test func logoThatIsNotSquareKeepsItsShape() {
		let wideSize = TimelineRowLayout.standInLogoSize(pixelSize: CGSize(width: 608.0, height: 304.0), maximumSize: slotSize, screenScale: 2.0)
		let smallWideSize = TimelineRowLayout.standInLogoSize(pixelSize: CGSize(width: 64.0, height: 32.0), maximumSize: slotSize, screenScale: 2.0)
		let tallSize = TimelineRowLayout.standInLogoSize(pixelSize: CGSize(width: 304.0, height: 608.0), maximumSize: slotSize, screenScale: 2.0)

		#expect(wideSize == CGSize(width: 76.0, height: 38.0))
		#expect(smallWideSize == CGSize(width: 32.0, height: 16.0))
		#expect(tallSize == CGSize(width: 38.0, height: 76.0))
	}

	@Test func nothingIsDrawnForAnEmptyLogoOrSlot() {
		let pixelSize = CGSize(width: 96.0, height: 96.0)

		#expect(TimelineRowLayout.standInLogoSize(pixelSize: CGSize.zero, maximumSize: slotSize, screenScale: 2.0) == CGSize.zero)
		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: CGSize.zero, screenScale: 2.0) == CGSize.zero)
		#expect(TimelineRowLayout.standInLogoSize(pixelSize: pixelSize, maximumSize: slotSize, screenScale: 0.0) == CGSize.zero)
	}
}
