//
//  StoryIntroduction.swift
//  Wireloom
//
//  The short introduction shown once, the first time the app runs with
//  stories: what a story is, that lean labels are suggestions the user
//  controls, and what a coverage gap is. The wording and the row that
//  shows one topic are here, for both apps. Each app presents them its own
//  way: a sheet on the main window on Mac, a form sheet on iOS.
//
//  After the three topics comes a screen where the user chooses how AI
//  summaries are written (see `StorySummaryIntroduction`). It was added
//  later and has its own flag, so people who had already seen the
//  introduction are shown that screen once, by itself.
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

	/// True once the introduction has been shown. It is shown only once.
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

	/// What lean labels are, and that they are suggestions the user controls.
	/// Also shown by the question mark in the source picker.
	static var leanLabelsTopic: Topic {
		Topic(id: 1,
			  symbolName: "tag.fill",
			  title: NSLocalizedString("Lean Labels", comment: "Introduction: title of the part that explains lean labels"),
			  text: NSLocalizedString("A feed can carry a label from Left to Right. Wireloom suggests labels for some well-known outlets, but they are only suggestions. You decide: confirm, change or clear any label.", comment: "Introduction: explains lean labels"))
	}

	static var topics: [Topic] {
		[
			Topic(id: 0,
				  symbolName: "square.stack.3d.up.fill",
				  title: NSLocalizedString("Stories", comment: "Stories smart feed title"),
				  text: NSLocalizedString("When several of your feeds report the same event, Wireloom groups their articles into one story. The article list shows how many sources cover it, and each article has a Coverage section that lists the others.", comment: "Introduction: explains stories")),
			leanLabelsTopic,
			Topic(id: 2,
				  symbolName: "circle.lefthalf.filled",
				  title: NSLocalizedString("Coverage Gaps", comment: "Coverage Gaps smart feed title"),
				  text: NSLocalizedString("A coverage gap is a story that your feeds on one side have covered and your feeds on the other side have not. Wireloom flags these stories and lists them under Coverage Gaps.", comment: "Introduction: explains coverage gaps"))
		]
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
