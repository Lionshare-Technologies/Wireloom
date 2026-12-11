//
//  TimelineCellLayoutTests.swift
//  NetNewsWireTests
//
//  Created by Brent Simmons on 11/7/26.
//

import AppKit
import Articles
import Images
import Testing

@testable import NetNewsWire

@MainActor struct TimelineCellLayoutTests {

	@Test func feedNameAndDateAboveTitle() {
		let appearance = TimelineCellAppearance(showIcon: true, textSize: .medium, iconSize: .large, numberOfLines: 3, showsFullTitles: false, feedNameAndDateAboveTitle: true, showsLargeThumbnails: false)
		let cellData = TimelineCellData(article: makeArticle(), showFeedName: .feed, feedName: "Daring Fireball", byline: nil, iconImage: nil, showIcon: true, thumbnail: nil, showThumbnail: false)

		let layout = TimelineCellLayout(width: 400.0, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.dateRect.maxY <= layout.titleRect.minY)
		#expect(layout.feedNameRect.minY == layout.dateRect.minY)
	}

	@Test func smallThumbnailAlignsWithTitleWhenFeedNameAndDateAboveTitle() {
		let appearance = TimelineCellAppearance(showIcon: true, textSize: .medium, iconSize: .large, numberOfLines: 3, showsFullTitles: false, feedNameAndDateAboveTitle: true, showsLargeThumbnails: false)
		let cellData = TimelineCellData(article: makeArticle(), showFeedName: .feed, feedName: "Daring Fireball", byline: nil, iconImage: nil, showIcon: true, thumbnail: nil, showThumbnail: true)
		let width: CGFloat = 400.0

		let layout = TimelineCellLayout(width: width, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.thumbnailRect.minY == layout.titleRect.minY)
		#expect(layout.dateRect.maxX == width - appearance.cellPadding.right)
		#expect(layout.dateRect.maxY <= layout.thumbnailRect.minY)
	}

	// MARK: - Row Layouts (Wireloom)
	//
	// Tests for each of the nine layouts of TimelineRowLayout.swift, at a row width of 400.
	// The unread indicator takes x 4 to 12, so a row’s content starts at x 20 and ends at x 396.

	@Test func layoutAHasTheLogoAtTheTopLeftAndTextBesideIt() {
		for iconSize in IconSize.allCases {
			let appearance = makeAppearance(iconSize: iconSize)
			var cellData = makeCellData(TimelineRowLayout(.a))
			let plainLayout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)
			cellData.coverage = makeCoverage()
			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

			let textOriginX = contentOriginX + iconSize.size.width + appearance.iconMarginRight
			#expect(layout.iconImageRect == NSRect(x: contentOriginX, y: appearance.cellPadding.top, width: iconSize.size.width, height: iconSize.size.height))
			#expect(layout.iconImageRect.minY == layout.dateRect.minY)
			#expect(layout.thumbnailRect == NSRect.zero)
			#expect(layout.feedNameRect.minX == textOriginX)
			#expect(layout.titleRect.minX == textOriginX)
			#expect(layout.titleRect.maxX == contentMaxX)
			#expect(layout.dateRect.maxX == contentMaxX)
			// The coverage line is under the feed name and date, above the headline, across the text column.
			#expect(layout.coverageRect.minX == textOriginX)
			#expect(layout.coverageRect.maxX == contentMaxX)
			#expect(layout.coverageRect.minY >= layout.dateRect.maxY)
			#expect(layout.coverageRect.maxY <= layout.titleRect.minY)
			#expect(layout.iconImageRect == plainLayout.iconImageRect)
			#expect(layout.height >= layout.iconImageRect.maxY + appearance.cellPadding.bottom)
		}
	}

	@Test func layoutBIsTextOnly() {
		let appearance = makeAppearance()
		var cellData = makeCellData(TimelineRowLayout(.b))
		cellData.coverage = makeCoverage()

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.iconImageRect == NSRect.zero)
		#expect(layout.thumbnailRect == NSRect.zero)
		#expect(layout.feedNameRect.minX == contentOriginX)
		#expect(layout.titleRect.minX == contentOriginX)
		#expect(layout.titleRect.maxX == contentMaxX)
		#expect(layout.coverageRect.minX == contentOriginX)
		#expect(layout.coverageRect.maxX == contentMaxX)
		#expect(layout.coverageRect.minY >= layout.dateRect.maxY)
		#expect(layout.coverageRect.maxY <= layout.titleRect.minY)
	}

	@Test func layoutCHasTheSmallPictureAtTheLeftAndAllTextBesideIt() {
		for feedNameAndDateAboveTitle in [true, false] {
			let appearance = makeAppearance(feedNameAndDateAboveTitle: feedNameAndDateAboveTitle)
			var cellData = makeCellData(TimelineRowLayout(.c))
			cellData.coverage = makeCoverage()

			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

			let textOriginX = contentOriginX + appearance.thumbnailMaximumDimension + appearance.thumbnailMarginLeft
			#expect(layout.thumbnailRect == NSRect(x: contentOriginX, y: appearance.cellPadding.top, width: appearance.thumbnailMaximumDimension, height: appearance.thumbnailMaximumDimension))
			#expect(layout.iconImageRect == NSRect.zero)
			#expect(layout.feedNameRect.minX == textOriginX)
			#expect(layout.titleRect.minX == textOriginX)
			#expect(layout.titleRect.maxX == contentMaxX)
			#expect(layout.dateRect.maxX == contentMaxX)
			#expect(layout.coverageRect.minX == textOriginX)
			#expect(layout.coverageRect.maxX == contentMaxX)
			#expect(layout.height >= layout.thumbnailRect.maxY + appearance.cellPadding.bottom)
		}
	}

	@Test func layoutCTextNeverOverlapsThePicture() {
		for feedNameAndDateAboveTitle in [true, false] {
			let appearance = makeAppearance(feedNameAndDateAboveTitle: feedNameAndDateAboveTitle)
			var cellData = makeCellData(TimelineRowLayout(.c))
			cellData.coverage = makeCoverage()

			for width in stride(from: CGFloat(220.0), through: CGFloat(400.0), by: 20.0) {
				let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: width, height: 0.0, cellData: cellData, appearance: appearance)
				for textRect in [layout.feedNameRect, layout.dateRect, layout.titleRect, layout.summaryRect, layout.coverageRect] where textRect.width > 0.0 && textRect.height > 0.0 {
					#expect(textRect.minX >= layout.thumbnailRect.maxX)
				}
			}
		}
	}

	@Test func layoutCWithAStandInLogoHasTheSameGeometry() {
		let appearance = makeAppearance()
		var cellData = makeCellData(TimelineRowLayout(.c))
		cellData.coverage = makeCoverage()
		var standInCellData = makeCellData(TimelineRowLayout(.c, pictureSlotShowsLogo: true))
		standInCellData.coverage = makeCoverage()

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)
		let standInLayout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: standInCellData, appearance: appearance)

		#expect(standInCellData.thumbnailSlotShowsIcon)
		#expect(standInLayout.thumbnailRect == layout.thumbnailRect)
		#expect(standInLayout.iconImageRect == NSRect.zero)
		#expect(standInLayout.titleRect == layout.titleRect)
		#expect(standInLayout.feedNameRect == layout.feedNameRect)
		#expect(standInLayout.coverageRect == layout.coverageRect)
		#expect(standInLayout.height == layout.height)
	}

	@Test func layoutIHasTheLogoAtTheTopLeftAndThePictureUnderTheDate() {
		for iconSize in IconSize.allCases {
			let appearance = makeAppearance(iconSize: iconSize)
			var cellData = makeCellData(TimelineRowLayout(.i))
			let plainLayout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)
			cellData.coverage = makeCoverage()
			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

			let textOriginX = contentOriginX + iconSize.size.width + appearance.iconMarginRight
			// The logo: at the Feed Icon Size, at the top of the row’s content.
			#expect(layout.iconImageRect == NSRect(x: contentOriginX, y: appearance.cellPadding.top, width: iconSize.size.width, height: iconSize.size.height))
			#expect(layout.feedNameRect.minX == textOriginX)
			#expect(layout.titleRect.minX == textOriginX)
			// The picture: at the right, directly below the feed name and date line, with or without a coverage line.
			#expect(layout.thumbnailRect.size == NSSize(width: appearance.thumbnailMaximumDimension, height: appearance.thumbnailMaximumDimension))
			#expect(layout.thumbnailRect.maxX == contentMaxX)
			#expect(layout.thumbnailRect.minY == layout.dateRect.maxY + appearance.feedNameAndDateBottomMargin)
			#expect(layout.thumbnailRect == plainLayout.thumbnailRect)
			#expect(layout.dateRect.maxX == contentMaxX)
			#expect(layout.titleRect.maxX <= layout.thumbnailRect.minX)
			// The coverage line ends before the picture.
			#expect(layout.coverageRect.minX == textOriginX)
			#expect(layout.coverageRect.maxX == layout.thumbnailRect.minX - appearance.thumbnailMarginLeft)
			#expect(layout.height >= layout.thumbnailRect.maxY + appearance.cellPadding.bottom)
			#expect(layout.height >= layout.iconImageRect.maxY + appearance.cellPadding.bottom)
		}
	}

	@Test func layoutITextNeverOverlapsTheLogoOrThePicture() {
		for feedNameAndDateAboveTitle in [true, false] {
			let appearance = makeAppearance(iconSize: .large, feedNameAndDateAboveTitle: feedNameAndDateAboveTitle)
			var cellData = makeCellData(TimelineRowLayout(.i))
			cellData.coverage = makeCoverage()

			for width in stride(from: CGFloat(280.0), through: CGFloat(400.0), by: 20.0) {
				let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: width, height: 0.0, cellData: cellData, appearance: appearance)
				for textRect in [layout.feedNameRect, layout.dateRect, layout.titleRect, layout.summaryRect, layout.coverageRect] where textRect.width > 0.0 && textRect.height > 0.0 {
					#expect(!textRect.intersects(layout.iconImageRect))
					#expect(!textRect.intersects(layout.thumbnailRect))
					#expect(textRect.minX >= layout.iconImageRect.maxX)
				}
			}
		}
	}

	@Test func layoutDHasTheLargePictureBelowFromTheLogosLeftEdge() {
		let appearance = makeAppearance(showsLargeThumbnails: true)
		var cellData = makeCellData(TimelineRowLayout(.d))
		cellData.coverage = makeCoverage()

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.iconImageRect.minX == contentOriginX)
		#expect(layout.iconImageRect.minY == appearance.cellPadding.top)
		#expect(layout.thumbnailRect.minX == layout.iconImageRect.minX)
		#expect(layout.thumbnailRect.maxX == contentMaxX)
		#expect(layout.thumbnailRect.height == appearance.largeThumbnailHeight)
		for rectAbovePicture in [layout.iconImageRect, layout.dateRect, layout.coverageRect, layout.titleRect, layout.summaryRect] {
			#expect(layout.thumbnailRect.minY >= rectAbovePicture.maxY)
		}
		#expect(layout.height >= layout.thumbnailRect.maxY + appearance.cellPadding.bottom)
	}

	@Test func layoutEHasTheLargePictureBelowAcrossTheRow() {
		let appearance = makeAppearance(showsLargeThumbnails: true)
		var cellData = makeCellData(TimelineRowLayout(.e))
		cellData.coverage = makeCoverage()

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.iconImageRect == NSRect.zero)
		#expect(layout.titleRect.minX == contentOriginX)
		#expect(layout.thumbnailRect.minX == contentOriginX)
		#expect(layout.thumbnailRect.maxX == contentMaxX)
		#expect(layout.thumbnailRect.height == appearance.largeThumbnailHeight)
		for rectAbovePicture in [layout.dateRect, layout.coverageRect, layout.titleRect, layout.summaryRect] {
			#expect(layout.thumbnailRect.minY >= rectAbovePicture.maxY)
		}
	}

	@Test func layoutFHasTheCoverageLineOnTheDatesLineAndNoPicture() {
		for feedNameAndDateAboveTitle in [true, false] {
			let appearance = makeAppearance(feedNameAndDateAboveTitle: feedNameAndDateAboveTitle)
			let plainCellData = makeCellData(TimelineRowLayout(.f))
			var cellData = plainCellData
			cellData.coverage = makeCoverage()

			let plainLayout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: plainCellData, appearance: appearance)
			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

			#expect(plainLayout.coverageRect == NSRect.zero)
			#expect(layout.iconImageRect == NSRect.zero)
			#expect(layout.thumbnailRect == NSRect.zero)
			#expect(layout.feedNameRect == NSRect.zero)
			#expect(layout.titleRect.minX == contentOriginX)
			#expect(layout.coverageRect.minX == contentOriginX)
			#expect(layout.coverageRect.width > 0.0)
			#expect(layout.coverageRect.minY == layout.dateRect.minY)
			#expect(layout.coverageRect.maxX <= layout.dateRect.minX)
			#expect(layout.titleRect == plainLayout.titleRect)
			#expect(layout.height == plainLayout.height)
			if feedNameAndDateAboveTitle {
				#expect(layout.coverageRect.maxY <= layout.titleRect.minY)
			} else {
				#expect(layout.coverageRect.minY >= layout.titleRect.maxY)
			}
		}
	}

	@Test func layoutFCoverageLineNeverOverlapsTheDateInANarrowRow() {
		let appearance = makeAppearance()
		var cellData = makeCellData(TimelineRowLayout(.f))
		cellData.coverage = makeCoverage()

		for width in stride(from: CGFloat(120.0), through: CGFloat(260.0), by: 20.0) {
			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: width, height: 0.0, cellData: cellData, appearance: appearance)
			#expect(layout.coverageRect.width == 0.0 || layout.coverageRect.maxX <= layout.dateRect.minX)
		}
	}

	@Test func layoutGHasTheStoryPictureAtTheLeftAndAllTextBesideIt() {
		for feedNameAndDateAboveTitle in [true, false] {
			let appearance = makeAppearance(feedNameAndDateAboveTitle: feedNameAndDateAboveTitle)
			var cellData = makeCellData(TimelineRowLayout(.g))
			cellData.coverage = makeCoverage()

			for width in stride(from: CGFloat(220.0), through: CGFloat(400.0), by: 20.0) {
				let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: width, height: 0.0, cellData: cellData, appearance: appearance)

				#expect(layout.thumbnailRect == NSRect(x: contentOriginX, y: appearance.cellPadding.top, width: appearance.thumbnailMaximumDimension, height: appearance.thumbnailMaximumDimension))
				#expect(layout.iconImageRect == NSRect.zero)
				#expect(layout.dateRect.maxX == width - appearance.cellPadding.right)
				#expect(layout.coverageRect.width == 0.0 || layout.coverageRect.maxX <= layout.dateRect.minX)
				#expect(layout.coverageRect.width == 0.0 || layout.coverageRect.minY == layout.dateRect.minY)
				for textRect in [layout.titleRect, layout.summaryRect, layout.dateRect, layout.coverageRect] where textRect.width > 0.0 && textRect.height > 0.0 {
					#expect(textRect.minX >= layout.thumbnailRect.maxX)
				}
				#expect(layout.height >= layout.thumbnailRect.maxY + appearance.cellPadding.bottom)
			}
		}
	}

	@Test func layoutHHasTheLargePictureBelowAcrossTheRow() {
		let appearance = makeAppearance(showsLargeThumbnails: true)
		var cellData = makeCellData(TimelineRowLayout(.h))
		cellData.coverage = makeCoverage()

		let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

		#expect(layout.iconImageRect == NSRect.zero)
		#expect(layout.feedNameRect == NSRect.zero)
		#expect(layout.coverageRect.minY == layout.dateRect.minY)
		#expect(layout.thumbnailRect.minX == contentOriginX)
		#expect(layout.thumbnailRect.maxX == contentMaxX)
		#expect(layout.thumbnailRect.height == appearance.largeThumbnailHeight)
		for rectAbovePicture in [layout.dateRect, layout.coverageRect, layout.titleRect, layout.summaryRect] {
			#expect(layout.thumbnailRect.minY >= rectAbovePicture.maxY)
		}
	}

	@Test func rowHeightIsTheHeightOfItsLayout() {
		let appearance = makeAppearance(iconSize: .large)
		for rowLayout in [TimelineRowLayout(.a), TimelineRowLayout(.b), TimelineRowLayout(.c), TimelineRowLayout(.i), TimelineRowLayout(.f), TimelineRowLayout(.g)] {
			var cellData = makeCellData(rowLayout)
			cellData.coverage = makeCoverage()

			let layout = TimelineCellLayout.layoutIncludingCoverageLine(width: rowWidth, height: 0.0, cellData: cellData, appearance: appearance)

			#expect(TimelineCellLayout.height(for: rowWidth, cellData: cellData, appearance: appearance) == layout.height)
			#expect(layout.height >= layout.iconImageRect.maxY + appearance.cellPadding.bottom)
			#expect(layout.height >= layout.thumbnailRect.maxY + appearance.cellPadding.bottom)
		}
	}
}

// MARK: - Helpers

private let rowWidth: CGFloat = 400.0
/// Where a row’s content starts, past the unread indicator: the left padding (4), the indicator (8) and its margin (8).
private let contentOriginX: CGFloat = 20.0
/// Where a row’s content ends: the row width less the right padding (4).
private let contentMaxX: CGFloat = 396.0

@MainActor private func makeAppearance(iconSize: IconSize = .small, feedNameAndDateAboveTitle: Bool = true, showsLargeThumbnails: Bool = false) -> TimelineCellAppearance {
	TimelineCellAppearance(showIcon: true, textSize: .medium, iconSize: iconSize, numberOfLines: 3, showsFullTitles: false, feedNameAndDateAboveTitle: feedNameAndDateAboveTitle, showsLargeThumbnails: showsLargeThumbnails)
}

/// Cell data for a row with the given layout, made from it the way the timeline makes it.
@MainActor private func makeCellData(_ rowLayout: TimelineRowLayout) -> TimelineCellData {
	TimelineCellData(article: makeArticle(), showFeedName: rowLayout.showsFeedName ? .feed : .none, feedName: "Daring Fireball", byline: nil, iconImage: nil, showIcon: rowLayout.showsLogo, thumbnail: nil, showThumbnail: rowLayout.showsPictureSlot, thumbnailIsLeading: rowLayout.pictureIsLeading, thumbnailSlotShowsIcon: rowLayout.pictureSlotShowsLogo)
}

private func makeCoverage() -> CoverageSummary {
	CoverageSummary(countsByPosition: [.left: 2, .center: 1, .right: 1], unlabelledCount: 0, gapSide: nil)
}

@MainActor private func makeArticle() -> Article {
	let articleID = "article1"
	let status = ArticleStatus(articleID: articleID, read: false, starred: false, dateArrived: Date())
	return Article(accountID: "account1", articleID: articleID, feedID: "feed1", uniqueID: articleID, title: "Apple Announces New MacBook Pro Models", contentHTML: "<p>The new models are available to order today.</p>", contentText: nil, markdown: nil, url: nil, externalURL: nil, summary: nil, imageURL: nil, thumbnailURL: nil, datePublished: Date(), dateModified: nil, authors: nil, attachments: nil, status: status)
}
