//
//  StoryNotificationStrings.swift
//  Wireloom
//
//  Every user-facing string of story notifications: what a notification
//  and its row in the Notifications list say. StoryKit decides what to say
//  (StoryNotificationWording); this file says it.
//

import Foundation
import StoryKit

enum StoryNotificationStrings {

	/// The notification's title, subtitle and body, which are also the record's why line, headline and context line.
	static func text(for wording: StoryNotificationWording) -> (title: String, headline: String, detail: String?) {
		(title(wording.title), headline(wording.headline), wording.detail.map(detail))
	}

	// MARK: - Titles

	static func title(_ title: StoryNotificationWording.Title) -> String {
		switch title {
		case .followedTopic(let name):
			if let name, !name.isEmpty {
				return name
			}
			return NSLocalizedString("Followed Topics", comment: "Story notification title: a story in a followed topic, when the topic's name is not known")
		case .coverageGap:
			return NSLocalizedString("Coverage Gap", comment: "Story notification title: a story's coverage gap reached Strong")
		case .bigStory:
			return NSLocalizedString("Big Story", comment: "Story notification title: a story most of the reader's sources are covering")
		case .savedStory(let newSourceCount):
			return savedStoryTitle(newSourceCount: newSourceCount)
		case .topicCombined(let name, let storyCount):
			return topicCombinedTitle(topicName: name, storyCount: storyCount)
		case .combined(let kind, let storyCount):
			return combinedTitle(kind: kind, storyCount: storyCount)
		case .digest:
			return NSLocalizedString("Morning Digest", comment: "Story notification title: the daily digest")
		}
	}

	/// "Saved Story · 1 More Source", "Saved Story · 4 More Sources".
	static func savedStoryTitle(newSourceCount: Int) -> String {
		if newSourceCount == 1 {
			return NSLocalizedString("Saved Story · 1 More Source", comment: "Story notification title: a saved story gained one source")
		}
		let format = NSLocalizedString("Saved Story · %d More Sources", comment: "Story notification title: a saved story gained sources; %d is how many")
		return String.localizedStringWithFormat(format, newSourceCount)
	}

	/// "Economy · 1 New Story", "Economy · 3 New Stories": several stories in one followed topic.
	static func topicCombinedTitle(topicName: String, storyCount: Int) -> String {
		guard !topicName.isEmpty else {
			return combinedTitle(kind: .followedTopics, storyCount: storyCount)
		}
		if storyCount == 1 {
			let format = NSLocalizedString("%@ · 1 New Story", comment: "Story notification title: one story in a followed topic, sent with others held during the topic's waiting time; %@ is the topic's name")
			return String.localizedStringWithFormat(format, topicName)
		}
		let format = NSLocalizedString("%1$@ · %2$d New Stories", comment: "Story notification title: several stories in one followed topic in one notification; %1$@ is the topic's name, %2$d is how many stories")
		return String.localizedStringWithFormat(format, topicName, storyCount)
	}

	/// "Big Stories · 3 New Stories", and the same for the other kinds. For
	/// Followed Topics, only a notification held by 1.2's one waiting time
	/// for every topic, delivered once after updating.
	static func combinedTitle(kind: StoryNotificationKind, storyCount: Int) -> String {
		switch kind {
		case .followedTopics:
			if storyCount == 1 {
				return NSLocalizedString("Followed Topics · 1 New Story", comment: "Story notification title: one story in followed topics, sent with others held during the cooldown")
			}
			let format = NSLocalizedString("Followed Topics · %d New Stories", comment: "Story notification title: several stories in followed topics in one notification; %d is how many")
			return String.localizedStringWithFormat(format, storyCount)
		case .coverageGap:
			if storyCount == 1 {
				return NSLocalizedString("Coverage Gaps · 1 New Story", comment: "Story notification title: one story with a strong coverage gap, sent with others held during the cooldown")
			}
			let format = NSLocalizedString("Coverage Gaps · %d New Stories", comment: "Story notification title: several stories with strong coverage gaps in one notification; %d is how many")
			return String.localizedStringWithFormat(format, storyCount)
		case .bigStory:
			if storyCount == 1 {
				return NSLocalizedString("Big Stories · 1 New Story", comment: "Story notification title: one big story, sent with others held during the cooldown")
			}
			let format = NSLocalizedString("Big Stories · %d New Stories", comment: "Story notification title: several big stories in one notification; %d is how many")
			return String.localizedStringWithFormat(format, storyCount)
		case .savedStoryUpdate:
			if storyCount == 1 {
				return NSLocalizedString("Saved Stories · 1 Update", comment: "Story notification title: one saved story updated")
			}
			let format = NSLocalizedString("Saved Stories · %d Updates", comment: "Story notification title: several saved stories updated in one notification; %d is how many")
			return String.localizedStringWithFormat(format, storyCount)
		case .digest:
			return title(.digest)
		}
	}

	// MARK: - Headlines

	static func headline(_ headline: StoryNotificationWording.Headline) -> String {
		switch headline {
		case .headline(let text):
			return text
		case .topics(let names):
			return ListFormatter.localizedString(byJoining: names)
		case .digestStoryCount(let count):
			return digestStoryCount(count)
		}
	}

	/// "1 story since yesterday", "12 stories since yesterday".
	static func digestStoryCount(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 story since yesterday", comment: "Morning Digest subtitle: one story since yesterday")
		}
		let format = NSLocalizedString("%d stories since yesterday", comment: "Morning Digest subtitle; %d is the number of stories")
		return String.localizedStringWithFormat(format, count)
	}

	// MARK: - Context lines

	static func detail(_ detail: StoryNotificationWording.Detail) -> String {
		switch detail {
		case .sourcesCovering(let count):
			return sourcesCovering(count)
		case .notCovered(let side):
			return notCovered(side)
		case .partlyCovered(let side, let covering, let active):
			return partlyCovered(side, covering: covering, active: active)
		case .sourceNames(let names, let moreCount):
			return sourceNames(names, moreCount: moreCount)
		case .headline(let text):
			return text
		case .moreStories(let count):
			return moreStories(count)
		case .headlines(let headlines):
			return headlines.joined(separator: "\n")
		}
	}

	/// "6 of your sources are covering this."
	static func sourcesCovering(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("1 of your sources is covering this.", comment: "Story notification body: how many of the reader's sources cover the story (one)")
		}
		let format = NSLocalizedString("%d of your sources are covering this.", comment: "Story notification body: how many of the reader's sources cover the story; %d is the number")
		return String.localizedStringWithFormat(format, count)
	}

	/// "Not covered by your Right sources."
	static func notCovered(_ side: LeanSide) -> String {
		switch side {
		case .left:
			return NSLocalizedString("Not covered by your Left sources.", comment: "Coverage Gap notification body: none of the reader's Left sources covers the story")
		case .center:
			return NSLocalizedString("Not covered by your Center sources.", comment: "Coverage Gap notification body: none of the reader's Center sources covers the story")
		case .right:
			return NSLocalizedString("Not covered by your Right sources.", comment: "Coverage Gap notification body: none of the reader's Right sources covers the story")
		}
	}

	/// "Only 1 of your 5 Right sources is covering this."
	static func partlyCovered(_ side: LeanSide, covering: Int, active: Int) -> String {
		let format: String
		switch side {
		case .left:
			format = covering == 1
				? NSLocalizedString("Only 1 of your %d Left sources is covering this.", comment: "Coverage Gap notification body: one of the reader's Left sources covers the story; %d is how many Left sources they have")
				: NSLocalizedString("Only %1$d of your %2$d Left sources are covering this.", comment: "Coverage Gap notification body: %1$d of the reader's %2$d Left sources cover the story")
		case .center:
			format = covering == 1
				? NSLocalizedString("Only 1 of your %d Center sources is covering this.", comment: "Coverage Gap notification body: one of the reader's Center sources covers the story; %d is how many Center sources they have")
				: NSLocalizedString("Only %1$d of your %2$d Center sources are covering this.", comment: "Coverage Gap notification body: %1$d of the reader's %2$d Center sources cover the story")
		case .right:
			format = covering == 1
				? NSLocalizedString("Only 1 of your %d Right sources is covering this.", comment: "Coverage Gap notification body: one of the reader's Right sources covers the story; %d is how many Right sources they have")
				: NSLocalizedString("Only %1$d of your %2$d Right sources are covering this.", comment: "Coverage Gap notification body: %1$d of the reader's %2$d Right sources cover the story")
		}
		if covering == 1 {
			return String.localizedStringWithFormat(format, active)
		}
		return String.localizedStringWithFormat(format, covering, active)
	}

	/// "Capitol Ledger.", "Capitol Ledger and Harbor Standard.", "Capitol Ledger, Harbor Standard and 2 more."
	static func sourceNames(_ names: [String], moreCount: Int) -> String {
		guard let first = names.first else {
			return ""
		}
		if names.count == 1 {
			switch moreCount {
			case 0:
				let format = NSLocalizedString("%@.", comment: "Saved story notification body: the one source the story gained")
				return String.localizedStringWithFormat(format, first)
			case 1:
				let format = NSLocalizedString("%@ and 1 more.", comment: "Saved story notification body: one source named, and one more")
				return String.localizedStringWithFormat(format, first)
			default:
				let format = NSLocalizedString("%1$@ and %2$d more.", comment: "Saved story notification body: one source named (%1$@), and how many more (%2$d)")
				return String.localizedStringWithFormat(format, first, moreCount)
			}
		}
		let second = names[1]
		switch moreCount {
		case 0:
			let format = NSLocalizedString("%1$@ and %2$@.", comment: "Saved story notification body: the two sources the story gained")
			return String.localizedStringWithFormat(format, first, second)
		case 1:
			let format = NSLocalizedString("%1$@, %2$@ and 1 more.", comment: "Saved story notification body: two sources named, and one more")
			return String.localizedStringWithFormat(format, first, second)
		default:
			let format = NSLocalizedString("%1$@, %2$@ and %3$d more.", comment: "Saved story notification body: two sources named (%1$@, %2$@), and how many more (%3$d)")
			return String.localizedStringWithFormat(format, first, second, moreCount)
		}
	}

	/// "Plus 1 more story.", "Plus 2 more stories."
	static func moreStories(_ count: Int) -> String {
		if count == 1 {
			return NSLocalizedString("Plus 1 more story.", comment: "Combined story notification body, after the leading story's headline: one more story")
		}
		let format = NSLocalizedString("Plus %d more stories.", comment: "Combined story notification body, after the leading story's headline; %d is how many more stories")
		return String.localizedStringWithFormat(format, count)
	}
}
