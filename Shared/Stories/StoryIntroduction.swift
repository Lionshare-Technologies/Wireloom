//
//  StoryIntroduction.swift
//  Wireloom
//
//  The introduction shown at launch: four pages, in this order (design 6):
//  Welcome (what stories, coverage gaps and feeds are), AI Summaries (see
//  `StorySummaryIntroduction`), iCloud (see `CloudIntroductionModel`) and
//  Choose Your Sources (the source picker). Each page has its own "was
//  shown" flag, so someone who has seen some of them is shown only the
//  others, in order, as one flow, once. The wording of the Welcome page and
//  the row that shows one topic are here, for both apps. Each app presents
//  the pages its own way: sheets on the main window on Mac, a form sheet on
//  iOS.
//

import SwiftUI

@MainActor enum StoryIntroduction {

	/// One thing the introduction explains.
	struct Topic: Identifiable, Hashable, Sendable {
		let id: Int
		let symbolName: String
		let title: String
		let text: String
	}

	private static let wasShownKey = "storyIntroductionWasShown"

	/// True once the Welcome page has been shown. It is shown only once.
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
	static var leanLabelsTopic: Topic {
		Topic(id: 3,
			  symbolName: "tag.fill",
			  title: NSLocalizedString("Lean Labels", comment: "Introduction: title of the part that explains lean labels"),
			  text: NSLocalizedString("A feed can carry a label from Left to Right. Wireloom suggests labels for some well-known outlets, but they are only suggestions. You decide: confirm, change or clear any label.", comment: "Introduction: explains lean labels"))
	}

	/// The Welcome page's three topics, in order.
	static var topics: [Topic] {
		[
			Topic(id: 0,
				  symbolName: "square.stack.3d.up.fill",
				  title: NSLocalizedString("Stories", comment: "Stories smart feed title"),
				  text: NSLocalizedString("When several of your sources report the same event, Wireloom groups their articles into one story, so you can see who is covering it and how.", comment: "Introduction: explains stories")),
			Topic(id: 1,
				  symbolName: "circle.lefthalf.filled",
				  title: NSLocalizedString("Coverage Gaps", comment: "Coverage Gaps smart feed title"),
				  text: NSLocalizedString("A coverage gap is a story that sources from one lean are covering and sources from another are not. Wireloom points them out, so you can see what you might be missing.", comment: "Introduction: explains coverage gaps")),
			Topic(id: 2,
				  symbolName: "list.bullet",
				  title: NSLocalizedString("Feeds", comment: "Introduction: title of the part that explains feeds"),
				  text: NSLocalizedString("Feeds are the sources you follow. You choose them, and Wireloom shows how each one is doing.", comment: "Introduction: explains feeds"))
		]
	}
}

// MARK: - Pages

extension StoryIntroduction {

	/// One page of the introduction. `allCases` is the order they are shown in.
	enum Page: CaseIterable, Hashable, Sendable {
		case welcome
		case summaries
		case cloud
		case sources
	}

	/// The pages still to show, in order: those not in `shownPages`, and the
	/// iCloud page only when `showsCloudPage` is true.
	static func pendingPages(shownPages: Set<Page>, showsCloudPage: Bool) -> [Page] {
		Page.allCases.filter { page in
			!shownPages.contains(page) && (page != .cloud || showsCloudPage)
		}
	}

	/// The page that follows `page` in `pages`. Nil when `page` is the last.
	static func page(after page: Page, in pages: [Page]) -> Page? {
		guard let index = pages.firstIndex(of: page), index + 1 < pages.count else {
			return nil
		}
		return pages[index + 1]
	}

	/// Every page, for Settings > How Stories Work and Debug > Show
	/// Introduction. The iCloud page is left out when it would not be shown.
	static var allPages: [Page] {
		pendingPages(shownPages: [], showsCloudPage: CloudIntroductionModel.shouldShowPage)
	}

	/// The pages to show at launch: those not shown yet, in order. When the
	/// iCloud page is not needed (an iCloud account exists), it is recorded
	/// as shown and left out.
	static func pagesForLaunch() -> [Page] {
		let showsCloudPage = CloudIntroductionModel.shouldShowPage
		if !showsCloudPage {
			CloudIntroduction.wasShown = true
		}
		let shownPages = Set(Page.allCases.filter { wasPageShown($0) })
		return pendingPages(shownPages: shownPages, showsCloudPage: showsCloudPage)
	}

	static func wasPageShown(_ page: Page) -> Bool {
		switch page {
		case .welcome:
			Self.wasShown
		case .summaries:
			StorySummaryIntroduction.wasShown
		case .cloud:
			CloudIntroduction.wasShown
		case .sources:
			SourcePickerIntroduction.wasShown
		}
	}

	/// Records that `page` was shown. Each page calls this when it appears.
	static func markPageShown(_ page: Page) {
		switch page {
		case .welcome:
			Self.wasShown = true
		case .summaries:
			StorySummaryIntroduction.wasShown = true
		case .cloud:
			CloudIntroduction.wasShown = true
		case .sources:
			SourcePickerIntroduction.wasShown = true
		}
	}
}

/// The introduction's screen for AI summaries, where the user chooses
/// Local, Claude or Disabled. Its wording is in `StorySummaryStrings` and
/// its state in `StorySummaryChoiceModel`.
@MainActor enum StorySummaryIntroduction {

	private static let wasShownKey = "storySummaryIntroductionWasShown"

	/// True once the summary screen has been shown, with the rest of the
	/// introduction or by itself. It is shown only once.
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

	/// True once the iCloud page has been shown, or skipped because an
	/// iCloud account exists. It is shown only once.
	static var wasShown: Bool {
		get {
			UserDefaults.standard.bool(forKey: wasShownKey)
		}
		set {
			UserDefaults.standard.set(newValue, forKey: wasShownKey)
		}
	}
}

/// One topic of the introduction: a symbol, a title and a short paragraph.
struct StoryIntroductionTopicView: View {

	let topic: StoryIntroduction.Topic

	@ScaledMetric private var symbolWidth: CGFloat = 32.0

	var body: some View {
		HStack(alignment: .top, spacing: 12.0) {
			Image(systemName: topic.symbolName)
				.font(.title2)
				.foregroundStyle(.tint)
				.frame(width: symbolWidth)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 2.0) {
				Text(verbatim: topic.title)
					.font(.headline)
				Text(verbatim: topic.text)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
		.accessibilityElement(children: .combine)
	}
}
