//
//  TimelineRowLayout.swift
//  Wireloom
//
//  Which of nine layouts a row of the article list has. It follows from
//  the Thumbnails and Feed Icons settings, from whether the list is
//  Stories or Coverage Gaps, and from whether the row has a picture.
//  This is the one place that is decided, for the Mac and for iOS. The
//  cell layouts read the answer; they don’t look at the settings.
//
//  Ordinary lists (Today, All Unread, Starred, folders, search results, a
//  single feed):
//
//    A  logo at the top left, text beside it
//    B  text only
//    C  small picture at the left, where a logo would be, text beside it
//    I  logo at the top left, small picture at the right under the date
//    D  A, then a large picture below the text
//    E  B, then a large picture below the text
//
//  Stories and Coverage Gaps, which show no feed name and no logo, and have
//  the coverage line on the date’s line:
//
//    F  text only
//    G  small picture at the left, text beside it
//    H  F, then a large picture below the text
//
//    Thumbnails  Feed Icons  Ordinary lists  Stories, Coverage Gaps
//    None        Automatic   A               F
//    None        Always      A               F
//    None        Never       B               F
//    Small       Automatic   C               G
//    Small       Always      I               G
//    Small       Never       C               G
//    Large       Automatic   E               H
//    Large       Always      D               H
//    Large       Never       E               H
//
//  So a logo is at the top left only when Feed Icons is Always, or when it
//  is Automatic and Thumbnails is None. A single feed’s list is treated
//  like any other ordinary list.
//
//  A row with no picture has the layout its row of the table has without
//  the picture: I and D become A, E becomes B, G and H become F. C becomes
//  B when Feed Icons is Never; otherwise it stays C, with the feed’s logo
//  standing in for the picture in the same slot, so the text’s edge is the
//  same on every row.
//

import Foundation
import CoreGraphics

struct TimelineRowLayout: Equatable, Sendable {

	enum Name: String, Sendable {
		case a, b, c, d, e, f, g, h, i
	}

	/// Where a row’s picture is.
	enum Picture: Sendable {
		case noPicture
		/// Small, at the left from the top of the row, with all of the text beside it.
		case leading
		/// Small, at the right, directly below the feed name and date line.
		case trailing
		/// Large, below the text.
		case below
	}

	let name: Name
	/// True for a C row with no picture whose slot shows the feed’s logo instead.
	let pictureSlotShowsLogo: Bool

	init(_ name: Name, pictureSlotShowsLogo: Bool = false) {
		self.name = name
		self.pictureSlotShowsLogo = pictureSlotShowsLogo
	}

	/// Whether the row has the feed’s logo at its top left, at the Feed Icon Size.
	var showsLogo: Bool {
		switch name {
		case .a, .d, .i:
			true
		case .b, .c, .e, .f, .g, .h:
			false
		}
	}

	var picture: Picture {
		switch name {
		case .a, .b, .f:
			.noPicture
		case .c, .g:
			.leading
		case .i:
			.trailing
		case .d, .e, .h:
			.below
		}
	}

	/// Whether the row makes room for a picture, including the slot a stand-in logo is drawn in.
	var showsPictureSlot: Bool {
		picture != .noPicture
	}

	var pictureIsLeading: Bool {
		picture == .leading
	}

	/// False for a row of Stories or Coverage Gaps, which has the coverage line where the feed name would be.
	var showsFeedName: Bool {
		switch name {
		case .f, .g, .h:
			false
		case .a, .b, .c, .d, .e, .i:
			true
		}
	}

	// MARK: - The Decision

	/// The layout of a row.
	///
	/// - Parameters:
	///   - thumbnails: The Thumbnails setting. None where the list can’t show pictures, as in the Mac’s column layout.
	///   - feedIcons: The Feed Icons setting.
	///   - isStoryList: Whether the list is Stories or Coverage Gaps.
	///   - automaticShowsLogo: What NetNewsWire’s Automatic decides for this list: true for a list of several feeds,
	///     and for a single feed’s list only when its articles have author avatars. Not consulted any more: in
	///     Wireloom, Automatic depends on the Thumbnails setting alone. Kept so callers need not change.
	///   - hasPicture: Whether the row’s article (in a story list, its story) has a picture.
	static func layout(thumbnails: TimelineThumbnailsDisplay, feedIcons: TimelineFeedIconsDisplay, isStoryList: Bool, automaticShowsLogo: Bool, hasPicture: Bool) -> TimelineRowLayout {
		if isStoryList {
			switch thumbnails {
			case .none:
				return TimelineRowLayout(.f)
			case .small:
				return TimelineRowLayout(hasPicture ? .g : .f)
			case .large:
				return TimelineRowLayout(hasPicture ? .h : .f)
			}
		}

		let logoIsShown = showsLogo(thumbnails: thumbnails, feedIcons: feedIcons, isStoryList: isStoryList, automaticShowsLogo: automaticShowsLogo)
		switch thumbnails {
		case .none:
			return TimelineRowLayout(logoIsShown ? .a : .b)
		case .small:
			if logoIsShown {
				return TimelineRowLayout(hasPicture ? .i : .a)
			}
			if hasPicture {
				return TimelineRowLayout(.c)
			}
			if feedIcons != .never {
				return TimelineRowLayout(.c, pictureSlotShowsLogo: true)
			}
			return TimelineRowLayout(.b)
		case .large:
			if hasPicture {
				return TimelineRowLayout(logoIsShown ? .d : .e)
			}
			return TimelineRowLayout(logoIsShown ? .a : .b)
		}
	}

	/// Whether a list’s rows have the feed’s logo at their top left. The same for every row of a list.
	///
	/// Never: no. Always: yes. Automatic: only when Thumbnails is None, in every ordinary list, a single
	/// feed’s included. Stories and Coverage Gaps never show a logo.
	static func showsLogo(thumbnails: TimelineThumbnailsDisplay, feedIcons: TimelineFeedIconsDisplay, isStoryList: Bool, automaticShowsLogo: Bool) -> Bool {
		if isStoryList {
			return false
		}
		switch feedIcons {
		case .never:
			return false
		case .always:
			return true
		case .automatic:
			return thumbnails == TimelineThumbnailsDisplay.none
		}
	}

	/// Whether a list has rows whose picture slot shows the feed’s logo, so the list needs its feeds’ icons
	/// although no row has a logo at its top left.
	static func usesStandInLogo(thumbnails: TimelineThumbnailsDisplay, feedIcons: TimelineFeedIconsDisplay, isStoryList: Bool, automaticShowsLogo: Bool) -> Bool {
		layout(thumbnails: thumbnails, feedIcons: feedIcons, isStoryList: isStoryList, automaticShowsLogo: automaticShowsLogo, hasPicture: false).pictureSlotShowsLogo
	}

	// MARK: - The Stand-In Logo

	/// The size, in points, at which a logo is drawn in a picture slot.
	///
	/// It is drawn at the Feed Icon Size when it has the pixels to be sharp
	/// at that size, keeping its shape. With fewer, it is drawn at the
	/// largest size at which it is still sharp, which is its pixel size
	/// divided by the screen’s scale. It is never drawn larger than that.
	///
	/// - Parameters:
	///   - pixelSize: The logo’s size in pixels.
	///   - maximumSize: The Feed Icon Size, or the slot’s size if that is smaller, in points.
	///   - screenScale: Pixels per point on the screen the slot is on.
	static func standInLogoSize(pixelSize: CGSize, maximumSize: CGSize, screenScale: CGFloat) -> CGSize {
		guard pixelSize.width > 0.0, pixelSize.height > 0.0, maximumSize.width > 0.0, maximumSize.height > 0.0, screenScale > 0.0 else {
			return CGSize.zero
		}
		let sharpWidth = pixelSize.width / screenScale
		let sharpHeight = pixelSize.height / screenScale
		let factor = min(maximumSize.width / sharpWidth, maximumSize.height / sharpHeight, 1.0)
		return CGSize(width: sharpWidth * factor, height: sharpHeight * factor)
	}
}
