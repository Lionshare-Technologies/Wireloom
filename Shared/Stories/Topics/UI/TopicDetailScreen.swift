//
//  TopicDetailScreen.swift
//  Wireloom
//
//  A Wireloom topic, read-only (Technotes/Wireloom11Design.md, section 5):
//  a Follow switch, its notification setting while followed
//  (Technotes/Wireloom12Design.md, section 7), its keywords as chips,
//  Duplicate to My Topics, and the current stories that have the topic.
//  Pushed from the Topics screen.
//

#if os(iOS)

import SwiftUI
import StoryKit

struct TopicDetailScreen: View {

	let topic: StoryKit.Topic

	@Environment(\.topicStoryOpener) private var storyOpener
	@State private var showsAllKeywords = false
	@State private var editorRequest: TopicEditorRequest?
	@State private var followChangeCount = 0
	/// Goes up when the notification settings change, so the footer follows the topic's setting.
	@State private var notificationRevision = 0

	/// The keywords shown before the "N more" chip.
	private static let keywordsShownAtFirst = 14
	private static let maximumStoriesShown = 5

	var body: some View {
		List {
			Section {
				Toggle(TopicStrings.follow, isOn: isFollowed)
				if TopicStore.shared.isFollowed(topic) {
					TopicNotificationLevelRow(title: TopicStrings.notifications, topicID: topic.id)
				}
			} footer: {
				if TopicStore.shared.isFollowed(topic) {
					Text(TopicStrings.notificationLevelFooter(notificationLevel))
				}
			}
			Section {
				keywordChips
					.listRowInsets(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
			} header: {
				Text(TopicStrings.keywordsHeader)
			} footer: {
				Text(TopicStrings.builtInFooter(minimumMatches: topic.effectiveMinimumMatches))
			}
			Section {
				Button {
					editorRequest = .duplicate(topic)
				} label: {
					Label(TopicStrings.duplicateToMyTopics, systemImage: "plus.square.on.square")
				}
			}
			Section {
				storyRows
			} header: {
				Text(TopicStrings.storiesNowHeader)
			}
		}
		.listStyle(.insetGrouped)
		.navigationTitle(topic.name)
		.navigationBarTitleDisplayMode(.large)
		.sheet(item: $editorRequest) { request in
			TopicEditorScreen(request: request)
		}
		.sensoryFeedback(.impact(weight: .light), trigger: followChangeCount)
		.settingsAccentTint()
		.onReceive(NotificationCenter.default.publisher(for: .StoryNotificationsDidChange)) { _ in
			notificationRevision += 1
		}
	}
}

// MARK: - Private

private extension TopicDetailScreen {

	var isFollowed: Binding<Bool> {
		Binding {
			TopicStore.shared.isFollowed(topic)
		} set: { newValue in
			followChangeCount += 1
			TopicStore.shared.setFollowed(newValue, for: topic)
		}
	}

	var notificationLevel: TopicNotificationLevel {
		_ = notificationRevision
		return StoryNotificationCenter.shared.notificationLevel(forTopicID: topic.id)
	}

	var shownKeywords: [String] {
		let keywords = topic.keywords
		// "1 more" would take the room of the keyword it hides.
		if showsAllKeywords || keywords.count <= Self.keywordsShownAtFirst + 1 {
			return keywords
		}
		return Array(keywords.prefix(Self.keywordsShownAtFirst))
	}

	@ViewBuilder var keywordChips: some View {
		let keywords = shownKeywords
		let hiddenCount = topic.keywords.count - keywords.count
		TopicChipFlowLayout(spacing: 8) {
			ForEach(Array(keywords.enumerated()), id: \.offset) { _, keyword in
				TopicKeywordChip(text: keyword)
			}
			if hiddenCount > 0 {
				Button {
					withAnimation {
						showsAllKeywords = true
					}
				} label: {
					TopicKeywordChip(text: TopicStrings.moreKeywords(hiddenCount), isOutlined: true)
				}
				.buttonStyle(.plain)
				.accessibilityHint(TopicStrings.moreKeywordsAccessibilityHint)
			}
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}

	var currentStories: [Story] {
		let store = TopicStore.shared
		// The assignments are not observable themselves; the revision goes up when they change.
		_ = store.assignmentRevision
		return store.currentStories(for: topic, limit: Self.maximumStoriesShown)
	}

	@ViewBuilder var storyRows: some View {
		let stories = currentStories
		if stories.isEmpty {
			Text(TopicStrings.noStoriesNow)
				.foregroundStyle(Color.secondary)
		} else {
			ForEach(stories) { story in
				if let storyOpener {
					Button {
						storyOpener.open(story)
					} label: {
						HStack(spacing: 8) {
							headline(of: story)
								.frame(maxWidth: .infinity, alignment: .leading)
							Image(systemName: "chevron.forward")
								.font(.footnote.weight(.semibold))
								.foregroundStyle(Color(uiColor: .tertiaryLabel))
								.accessibilityHidden(true)
						}
						.contentShape(Rectangle())
					}
					.buttonStyle(.plain)
				} else {
					headline(of: story)
				}
			}
		}
	}

	func headline(of story: Story) -> some View {
		Text(verbatim: story.listHeadline)
			.foregroundStyle(Color.primary)
			.multilineTextAlignment(.leading)
			.lineLimit(3)
	}
}

#endif
