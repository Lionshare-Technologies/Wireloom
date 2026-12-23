//
//  TimelineStoryRow.swift
//  Wireloom
//
//  What a row of the Stories and Coverage Gaps lists shows of the reading
//  model (Technotes/Wireloom12Design.md 6, ReadingModel.md):
//
//  - The leading dot, where other lists show the unread dot, marks a story
//    that is new since the reader's last visit. The star is never shown
//    there: in these lists the row is a story, and the bookmark shows its save.
//  - A saved story has a small filled bookmark at the row's trailing bottom
//    corner, in the row's bottom padding, where nothing else is drawn in
//    any of the row's layouts.
//  - A saved story that gained a source has the Updated tag on the date's
//    line, directly before the date. The coverage line ends before it.
//  - An opened story is dimmed (TimelineViewController.applyReadFading).
//
//  Nothing here changes a row's height.
//

import AppKit
import Articles
import StoryKit

/// The reading model's marks for one story row.
struct TimelineStoryRowState: Equatable {
	/// New since the reader's last visit to the list.
	var isNew = false
	var isOpened = false
	var isSaved = false
	/// Saved, and it gained a source since the reader last opened it.
	var hasUpdate = false
}

extension TimelineCellData {

	/// The dot in the leading slot: unread and not starred, or in a story list a new story.
	var showsLeadingIndicator: Bool {
		if let storyRow {
			return storyRow.isNew
		}
		return !read && !starred
	}

	/// The star in the leading slot. Story lists show the saved bookmark instead.
	var showsStar: Bool {
		storyRow == nil && starred
	}
}

extension TimelineViewController {

	/// Which story list the timeline shows alone, if it does.
	var storyListKind: StoryFeedKind? {
		guard representedObjects?.count == 1 else {
			return nil
		}
		return SmartFeedsController.shared.storyFeedKind(of: representedObjects?.first)
	}

	/// The story an article's row stands for in a story list.
	func storyForRow(_ article: Article) -> Story? {
		guard isStoryList else {
			return nil
		}
		return StoryCoordinator.shared.story(for: article)
	}

	/// The marks for an article's row. Nil outside Stories and Coverage Gaps.
	func storyRowState(for article: Article) -> TimelineStoryRowState? {
		guard let kind = storyListKind else {
			return nil
		}
		// The row's article is its story's lead article, so its own read status is what `isOpened` means,
		// and it is current the moment the status changes. `StoryCoordinator.isOpened` keeps its answer
		// until it has heard of the change, which can be after this row is drawn again: a story marked
		// unread stayed dimmed.
		var state = TimelineStoryRowState(isOpened: article.status.read)
		guard let story = StoryCoordinator.shared.story(for: article) else {
			return state
		}
		state.isNew = !state.isOpened && StoryListVisits.shared.newStoryIDs(in: kind).contains(story.id)
		state.isSaved = SavedStories.shared.isSaved(story)
		state.hasUpdate = state.isSaved && SavedStories.shared.hasUpdate(story)
		return state
	}

	/// True when the row is drawn dimmed: in a story list an opened story, always; elsewhere a read
	/// article while Fade Read Articles is on.
	func rowIsDimmed(_ article: Article, fadesReadArticles: Bool) -> Bool {
		if isStoryList {
			return storyRowState(for: article)?.isOpened ?? article.status.read
		}
		return fadesReadArticles && article.status.read
	}
}

// MARK: - Layout

@MainActor extension TimelineCellLayout {

	static let savedMarkDimension: CGFloat = 10.0
	static let updatedTagMarginRight: CGFloat = 6.0
	static let updatedTagMarginLeft: CGFloat = 8.0
	/// The coverage line keeps at least this much of the date's line; otherwise the row shows no tag.
	static let coverageLineMinimumWidthBesideTag: CGFloat = 64.0

	/// The layout with the saved bookmark and the Updated tag placed. Nothing else moves, except that
	/// the coverage line, when it shares the date's line, ends before the tag.
	func addingStoryMarks(cellData: TimelineCellData, appearance: TimelineCellAppearance) -> TimelineCellLayout {
		guard let storyRow = cellData.storyRow, height > 0.1 else {
			return self
		}
		var layout = self

		if storyRow.isSaved {
			let dimension = Self.savedMarkDimension
			layout.savedMarkRect = NSRect(x: floor(width - appearance.cellPadding.right - dimension), y: floor(height - dimension - 1.0), width: dimension, height: dimension)
		}

		guard storyRow.hasUpdate, dateRect.height > 0.0 else {
			return layout
		}
		let tagFont = TimelineUpdatedTagView.font(for: appearance)
		let tagSize = TimelineUpdatedTagView.size(font: tagFont)
		let tagHeight = min(tagSize.height, dateRect.height)
		let tagOriginX = floor(dateRect.minX - Self.updatedTagMarginRight - tagSize.width)
		let lineOriginX = titleRect.minX

		let coverageSharesLine = coverageRect.width > 0.0 && coverageRect.minY < dateRect.maxY && coverageRect.maxY > dateRect.minY
		let coverageMaxX = tagOriginX - Self.updatedTagMarginLeft
		if coverageSharesLine {
			guard coverageMaxX - coverageRect.minX >= Self.coverageLineMinimumWidthBesideTag else {
				return layout
			}
			layout.coverageRect.size.width = min(coverageRect.width, coverageMaxX - coverageRect.minX)
		} else if feedNameRect.width > 0.0 || tagOriginX < lineOriginX {
			// A feed name has the line, or the line is too short.
			return layout
		}
		layout.updatedTagRect = NSRect(x: tagOriginX, y: floor(dateRect.midY - (tagHeight / 2.0)), width: tagSize.width, height: tagHeight)
		return layout
	}
}

// MARK: - TimelineUpdatedTagView

/// The Updated tag: small bold capitals in the accent colour on the accent colour at 14%, rounded.
/// On a selected, emphasized row: white on white at 22%.
final class TimelineUpdatedTagView: NSView {

	var font = NSFont.systemFont(ofSize: 11.0, weight: .bold) {
		didSet {
			if font != oldValue {
				needsDisplay = true
			}
		}
	}

	var isOnEmphasizedSelection = false {
		didSet {
			if isOnEmphasizedSelection != oldValue {
				needsDisplay = true
			}
		}
	}

	private static let horizontalPadding: CGFloat = 6.0
	private static let verticalPadding: CGFloat = 1.0
	private static let maximumFontSize: CGFloat = 11.0
	private static let kern: CGFloat = 0.2

	static var text: String {
		MacStoryListStrings.updatedTagTitle.localizedUppercase
	}

	/// No larger than the date beside it.
	static func font(for appearance: TimelineCellAppearance) -> NSFont {
		NSFont.systemFont(ofSize: min(maximumFontSize, appearance.dateFont.pointSize), weight: .bold)
	}

	static func size(font: NSFont) -> NSSize {
		let textSize = (text as NSString).size(withAttributes: [.font: font, .kern: kern])
		return NSSize(width: ceil(textSize.width) + (horizontalPadding * 2.0), height: ceil(textSize.height) + (verticalPadding * 2.0))
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	nonisolated override var isFlipped: Bool {
		return true
	}

	override func draw(_ dirtyRect: NSRect) {
		guard bounds.width > 0.0, bounds.height > 0.0 else {
			return
		}
		let textColor = isOnEmphasizedSelection ? NSColor.white : NSColor.controlAccentColor
		let fillColor = isOnEmphasizedSelection ? NSColor.white.withAlphaComponent(0.22) : NSColor.controlAccentColor.withAlphaComponent(0.14)
		let radius = bounds.height / 2.0
		fillColor.setFill()
		NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()

		let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor, .kern: Self.kern]
		let text = Self.text as NSString
		let textSize = text.size(withAttributes: attributes)
		let origin = NSPoint(x: floor((bounds.width - textSize.width) / 2.0), y: floor((bounds.height - textSize.height) / 2.0))
		text.draw(at: origin, withAttributes: attributes)
	}

	private func commonInit() {
		setAccessibilityElement(true)
		setAccessibilityRole(.staticText)
		setAccessibilityLabel(MacStoryListStrings.updatedTagTitle)
	}
}

// MARK: - Saved mark

@MainActor enum TimelineSavedMark {

	static let symbolName = "bookmark.fill"

	static func image(pointSize: CGFloat) -> NSImage? {
		let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
		return NSImage(systemSymbolName: symbolName, accessibilityDescription: StorySavingStrings.savedTitle)?.withSymbolConfiguration(configuration)
	}

	/// An image view for the row's bookmark, in the accent colour.
	static func makeImageView() -> NSImageView {
		let imageView = NSImageView()
		imageView.image = image(pointSize: 9.0)
		imageView.imageScaling = .scaleProportionallyDown
		imageView.imageAlignment = .alignCenter
		imageView.contentTintColor = NSColor.controlAccentColor
		imageView.setAccessibilityElement(true)
		imageView.setAccessibilityRole(.image)
		imageView.setAccessibilityLabel(StorySavingStrings.savedTitle)
		return imageView
	}
}
