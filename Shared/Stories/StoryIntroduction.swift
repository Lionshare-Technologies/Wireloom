//
//  StoryIntroduction.swift
//  Wireloom
//
//  The introduction shown at launch: its pages, in this order: Welcome (what
//  stories, coverage gaps and feeds are), AI Summaries (see
//  `StorySummaryIntroduction`), iCloud (see `CloudIntroductionModel`),
//  Choose Your Sources (the source picker) and, on iPhone and iPad only,
//  Follow Topics (`includesTopicsPage`). Each page has its
//  own flag, recorded when the reader leaves the page forwards through its
//  own button, so a page is never lost by quitting, and someone who has
//  completed some pages is shown only the others, in order, as one flow.
//  The wording of the Welcome page and the row that shows one point are
//  here, for both apps. Each app presents the pages its own way: sheets on
//  the main window on Mac, a full-screen cover (iPhone) or a tall sheet
//  that cannot be swiped away (iPad) on iOS (StoryIntroductionScreen.swift).
//

import SwiftUI

@MainActor enum StoryIntroduction {

	/// One thing the introduction explains. (Not a topic to follow: that is `StoryKit.Topic`.)
	struct Point: Identifiable, Hashable, Sendable {
		let id: Int
		let symbolName: String
		let title: String
		let text: String
	}

	private static let wasShownKey = "storyIntroductionWasShown"

	/// True once the Welcome page has been completed. The key keeps its old
	/// name: in 1.0.x it was set when the page appeared.
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}

	static var title: String {
		NSLocalizedString("Welcome to Wireloom", comment: "Title of the introduction shown the first time the app runs")
	}

	static var subtitle: String {
		NSLocalizedString("Your news, woven together.", comment: "Introduction: the line under the title of the Welcome page")
	}

	/// What lean labels are, and that they are suggestions the user controls.
	/// Shown by the question mark in the source picker.
	static var leanLabelsPoint: Point {
		Point(id: 3,
			  symbolName: "tag.fill",
			  title: NSLocalizedString("Lean Labels", comment: "Introduction: title of the part that explains lean labels"),
			  text: NSLocalizedString("A feed can carry a label from Left to Right. Wireloom suggests labels for some well-known outlets, but they are only suggestions. You decide: confirm, change or clear any label.", comment: "Introduction: explains lean labels"))
	}

	/// The Welcome page's three points, in order.
	static var points: [Point] {
		[
			Point(id: 0,
				  symbolName: "square.stack.3d.up.fill",
				  title: NSLocalizedString("Stories", comment: "Stories smart feed title"),
				  text: NSLocalizedString("When several of your sources report the same event, Wireloom groups their articles into one story, so you can see who is covering it and how.", comment: "Introduction: explains stories")),
			Point(id: 1,
				  symbolName: "circle.lefthalf.filled",
				  title: NSLocalizedString("Coverage Gaps", comment: "Coverage Gaps smart feed title"),
				  text: NSLocalizedString("A coverage gap is a story that sources from one lean are covering and sources from another are not. Wireloom points them out, so you can see what you might be missing.", comment: "Introduction: explains coverage gaps")),
			Point(id: 2,
				  symbolName: "list.bullet",
				  title: NSLocalizedString("Feeds", comment: "Introduction: title of the part that explains feeds"),
				  text: NSLocalizedString("Feeds are the sources you follow. You choose them, and Wireloom shows how each one is doing.", comment: "Introduction: explains feeds"))
		]
	}
}

// MARK: - Pages

extension StoryIntroduction {

	/// One page of the introduction. `allCases` is the order they are shown in.
	/// A new page goes at the end, with its own completed flag (see `Page.topics`).
	enum Page: CaseIterable, Hashable, Sendable {
		case welcome
		case summaries
		case cloud
		case sources
		/// Follow Topics: left out while `includesTopicsPage` is false (on Mac).
		case topics

		/// True for pages the reader may skip without making a choice. Welcome
		/// is not; the iCloud page has its own Not Now.
		var isOptional: Bool {
			switch self {
			case .welcome, .cloud:
				false
			case .summaries, .sources, .topics:
				true
			}
		}
	}

	/// The one switch for the Follow Topics page. While false it is never
	/// shown, at launch or in the Welcome Tour. The page is for iPhone and
	/// iPad; the Mac's introduction does not have it.
	#if os(iOS)
	static let includesTopicsPage = true
	#else
	static let includesTopicsPage = false
	#endif

	/// The pages still to show, in order: those not in `completedPages`, the
	/// iCloud page only when `showsCloudPage` is true, and the Topics page only
	/// when `includesTopicsPage` is true.
	///
	/// The Topics page is shown only together with at least one other page.
	/// Someone who completed the introduction before Topics existed is never
	/// shown it alone after updating. The cost: someone who quits on the Topics
	/// page itself, with every other page completed, is not shown it again.
	static func pendingPages(completedPages: Set<Page>, showsCloudPage: Bool, includesTopicsPage: Bool) -> [Page] {
		let pages = Page.allCases.filter { page in
			guard !completedPages.contains(page) else {
				return false
			}
			switch page {
			case .cloud:
				return showsCloudPage
			case .topics:
				return includesTopicsPage
			case .welcome, .summaries, .sources:
				return true
			}
		}
		if pages == [.topics] {
			return []
		}
		return pages
	}

	/// The page that follows `page` in `pages`. Nil when `page` is the last.
	static func page(after page: Page, in pages: [Page]) -> Page? {
		guard let index = pages.firstIndex(of: page), index + 1 < pages.count else {
			return nil
		}
		return pages[index + 1]
	}

	/// Every page, for the Welcome Tour in Settings and Debug > Show
	/// Introduction. The iCloud page is left out when it would not be shown.
	static var allPages: [Page] {
		pendingPages(completedPages: [], showsCloudPage: CloudIntroductionModel.shouldShowPage, includesTopicsPage: includesTopicsPage)
	}

	/// The pages to show at launch: those not completed yet, in order. When
	/// the iCloud page is not needed (an iCloud account exists), it is
	/// recorded as completed and left out, so it is never shown alone later.
	static func pagesForLaunch() -> [Page] {
		let showsCloudPage = CloudIntroductionModel.shouldShowPage
		if !showsCloudPage {
			CloudIntroduction.wasShown = true
		}
		let completedPages = Set(Page.allCases.filter { isPageCompleted($0) })
		return pendingPages(completedPages: completedPages, showsCloudPage: showsCloudPage, includesTopicsPage: includesTopicsPage)
	}

	/// True once the reader has left `page` forwards through its own button.
	/// The flags of the first four pages were set when the page appeared in
	/// 1.0.x; a flag already true stays true, so no one who finished the
	/// introduction then sees it again.
	static func isPageCompleted(_ page: Page) -> Bool {
		switch page {
		case .welcome:
			Self.wasShown
		case .summaries:
			StorySummaryIntroduction.wasShown
		case .cloud:
			CloudIntroduction.wasShown
		case .sources:
			SourcePickerIntroduction.wasShown
		case .topics:
			TopicsIntroduction.wasShown
		}
	}

	/// Records that the reader completed `page`: they left it forwards through
	/// its own button (Continue, Done, Use iCloud, Not Now, Skip for Now,
	/// Subscribe). Never called when a page merely appears.
	static func markPageCompleted(_ page: Page) {
		switch page {
		case .welcome:
			Self.wasShown = true
		case .summaries:
			StorySummaryIntroduction.wasShown = true
		case .cloud:
			CloudIntroduction.wasShown = true
		case .sources:
			SourcePickerIntroduction.wasShown = true
		case .topics:
			TopicsIntroduction.wasShown = true
		}
	}
}

/// The introduction's screen for AI summaries, where the user chooses
/// Local, Claude or Disabled. Its wording is in `StorySummaryStrings` and
/// its state in `StorySummaryChoiceModel`.
@MainActor enum StorySummaryIntroduction {

	private static let wasShownKey = "storySummaryIntroductionWasShown"

	/// True once the summary screen has been completed, with the rest of the
	/// introduction or by itself. (Set when it appeared, in 1.0.x.)
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}
}

/// The introduction's iCloud page. Its wording is in
/// `CloudIntroductionStrings` and its state in `CloudIntroductionModel`.
@MainActor enum CloudIntroduction {

	private static let wasShownKey = "cloudIntroductionWasShown"

	/// True once the iCloud page has been completed, or left out because an
	/// iCloud account exists. (Set when it appeared, in 1.0.x.)
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}
}

/// The introduction's Follow Topics page (`StoryIntroduction.Page.topics`).
@MainActor enum TopicsIntroduction {

	private static let wasShownKey = "topicsIntroductionWasShown"

	/// True once the Topics page has been completed.
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}
}

/// One point of the introduction: a symbol, a title and a short paragraph.
struct StoryIntroductionPointView: View {

	let point: StoryIntroduction.Point

	@ScaledMetric private var symbolWidth: CGFloat = 32.0

	var body: some View {
		HStack(alignment: .top, spacing: 12.0) {
			Image(systemName: point.symbolName)
				.font(.title2)
				.foregroundStyle(.tint)
				.frame(width: symbolWidth)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 2.0) {
				Text(verbatim: point.title)
					.font(.headline)
				Text(verbatim: point.text)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
		.accessibilityElement(children: .combine)
	}
}
