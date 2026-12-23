//
//  StoryTopicsIntroductionPage.swift
//  Wireloom
//
//  The introduction's Follow Topics page on Mac
//  (`StoryIntroduction.Page.topics`; Technotes/Wireloom12Design.md, section
//  6): a sheet in the style of the AI Summaries one, with Wireloom's topics
//  as chips that wrap, in a scroll view. Clicking a chip follows or unfollows
//  its topic at once (`TopicStore`), so the page has nothing to save: its
//  button just goes on. The page on iPhone and iPad is
//  StoryIntroductionTopicsPage.swift; the wording is the same.
//  See StoryIntroductionSheet.swift for how it is presented.
//

#if os(macOS)
import SwiftUI
import StoryKit

struct StoryTopicsIntroductionPage: View {

	let done: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: Self.title)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				Text(verbatim: Self.text)
					.fixedSize(horizontal: false, vertical: true)
				chips
				Text(verbatim: Self.noteText)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
			.padding(20.0)
			Divider()
			HStack {
				Spacer()
				Button(action: done) {
					Text(verbatim: buttonTitle)
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 480.0)
		.onExitCommand {
			done()
		}
	}
}

private extension StoryTopicsIntroductionPage {

	static let chipSpacing: CGFloat = 8.0
	/// The chips scroll in this much room, so the sheet keeps one size.
	static let chipsHeight: CGFloat = 260.0

	static var title: String {
		NSLocalizedString("Follow Topics", comment: "Introduction: title of the page where the reader picks topics to follow")
	}

	static var text: String {
		NSLocalizedString("Pick the subjects you care about. Stories can then be filtered to just these.", comment: "Introduction, Follow Topics: the text under the title")
	}

	static var noteText: String {
		NSLocalizedString("You can follow more, make your own, and choose which ones notify you, in Settings › Topics.", comment: "Introduction, Follow Topics: note under the topics, naming where topics are in Settings")
	}

	/// "Follow 1 Topic", "Follow 4 Topics".
	static func followButtonTitle(count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Follow 1 Topic", comment: "Introduction, Follow Topics: the button when one topic is followed")
		}
		let format = NSLocalizedString("Follow %d Topics", comment: "Introduction, Follow Topics: the button; %d is the number of topics followed")
		return String.localizedStringWithFormat(format, count)
	}

	var store: TopicStore {
		TopicStore.shared
	}

	/// How many of the topics on the page are followed.
	var followedCount: Int {
		store.builtInTopics.filter { store.isFollowed($0) }.count
	}

	var buttonTitle: String {
		let count = followedCount
		if count > 0 {
			return Self.followButtonTitle(count: count)
		}
		return NSLocalizedString("Done", comment: "Done")
	}

	var chips: some View {
		ScrollView {
			TopicChipFlowLayout(spacing: Self.chipSpacing) {
				ForEach(store.builtInTopics) { topic in
					StoryTopicsIntroductionChip(name: topic.name, isFollowed: store.isFollowed(topic)) {
						store.setFollowed(!store.isFollowed(topic), for: topic)
					}
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			// Room for the keyboard focus ring.
			.padding(3.0)
		}
		.frame(height: Self.chipsHeight)
	}
}

/// A topic: a capsule with its name, filled with the accent colour and with
/// a checkmark before the name when the topic is followed.
private struct StoryTopicsIntroductionChip: View {

	let name: String
	let isFollowed: Bool
	let toggle: () -> Void

	var body: some View {
		Button(action: toggle) {
			label
		}
		.buttonStyle(.plain)
		.accessibilityAddTraits(isFollowed ? .isSelected : [])
	}

	private var label: some View {
		HStack(spacing: 4.0) {
			if isFollowed {
				Image(systemName: "checkmark")
					.font(.caption.weight(.bold))
					.accessibilityHidden(true)
			}
			Text(verbatim: name)
				.fontWeight(.medium)
		}
		.foregroundStyle(isFollowed ? Color.white : Color.primary)
		.padding(.horizontal, 11.0)
		.padding(.vertical, 5.0)
		.background(Capsule(style: .continuous).fill(isFollowed ? Color.accentColor : Color(nsColor: .tertiarySystemFill)))
		.contentShape(Capsule(style: .continuous))
	}
}
#endif
