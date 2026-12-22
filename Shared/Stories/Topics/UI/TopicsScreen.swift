//
//  TopicsScreen.swift
//  Wireloom
//
//  The Topics screen (Technotes/Wireloom11Design.md, section 5): the reader's
//  own topics and Wireloom's, each with its follow control. It is pushed from
//  Settings and shown as a sheet from the filter menu and from a topic on an
//  article, so it expects to be inside a NavigationStack and makes none.
//
//  A Wireloom topic opens pushed (TopicDetailScreen); one of the reader's
//  opens in the editor, a sheet (TopicEditorScreen).
//

#if os(iOS)

import SwiftUI
import StoryKit

// MARK: - Opening a story

/// Opens a story from a topic's Stories Now rows. Whoever shows the Topics
/// screen supplies it where a story can be opened; without it the rows are plain.
struct TopicStoryOpener: Sendable {
	let open: @MainActor @Sendable (Story) -> Void
}

private struct TopicStoryOpenerKey: EnvironmentKey {
	static let defaultValue: TopicStoryOpener? = nil
}

extension EnvironmentValues {

	var topicStoryOpener: TopicStoryOpener? {
		get { self[TopicStoryOpenerKey.self] }
		set { self[TopicStoryOpenerKey.self] = newValue }
	}
}

extension View {

	/// What a tap on a Stories Now row does in the Topics screens under this view. Nil leaves the rows plain.
	func topicStoryOpener(_ open: (@MainActor @Sendable (Story) -> Void)?) -> some View {
		environment(\.topicStoryOpener, open.map { TopicStoryOpener(open: $0) })
	}
}

// MARK: - The editor's subject

/// What the topic editor is opened on.
enum TopicEditorRequest: Identifiable, Hashable {
	case new
	case edit(StoryKit.Topic)
	/// A new topic that starts as a copy of this one.
	case duplicate(StoryKit.Topic)

	var id: String {
		switch self {
		case .new:
			return "new"
		case .edit(let topic):
			return "edit." + topic.id
		case .duplicate(let topic):
			return "duplicate." + topic.id
		}
	}
}

// MARK: - Topics

struct TopicsScreen: View {

	private let initialTopicID: String?
	private let showsDoneButton: Bool

	@Environment(\.dismiss) private var dismiss
	@State private var searchText = ""
	@State private var shownBuiltInTopicID: String?
	@State private var editorRequest: TopicEditorRequest?
	@State private var topicPendingDeletion: StoryKit.Topic?
	@State private var didOpenInitialTopic = false

	/// `initialTopicID` opens that topic at once, over the list. `showsDoneButton` is for the screen shown as a sheet.
	init(initialTopicID: String? = nil, showsDoneButton: Bool = false) {
		self.initialTopicID = initialTopicID
		self.showsDoneButton = showsDoneButton
	}

	var body: some View {
		List {
			if showsMyTopics {
				Section {
					if !isSearching {
						Button {
							editorRequest = .new
						} label: {
							Label(TopicStrings.newTopic, systemImage: "plus")
						}
					}
					ForEach(myTopics) { topic in
						TopicRow(topic: topic) {
							open(topic)
						}
						.swipeActions(edge: .trailing, allowsFullSwipe: false) {
							Button {
								topicPendingDeletion = topic
							} label: {
								Label(TopicStrings.delete, systemImage: "trash")
							}
							.tint(.red)
						}
					}
				} header: {
					Text(TopicStrings.myTopicsHeader)
				}
			}
			if !wireloomTopics.isEmpty {
				Section {
					ForEach(wireloomTopics) { topic in
						TopicRow(topic: topic) {
							open(topic)
						}
					}
				} header: {
					Text(TopicStrings.wireloomTopicsHeader)
				}
			}
		}
		.listStyle(.insetGrouped)
		.overlay {
			if isSearching && myTopics.isEmpty && wireloomTopics.isEmpty {
				ContentUnavailableView.search(text: searchText)
			}
		}
		.searchable(text: $searchText)
		.navigationTitle(TopicStrings.title)
		.navigationBarTitleDisplayMode(.large)
		.toolbar {
			if showsDoneButton {
				ToolbarItem(placement: .confirmationAction) {
					doneButton
				}
			}
		}
		.navigationDestination(item: $shownBuiltInTopicID) { topicID in
			if let topic = store.topic(withID: topicID) {
				TopicDetailScreen(topic: topic)
			}
		}
		.sheet(item: $editorRequest) { request in
			TopicEditorScreen(request: request)
		}
		.alert(Text(deleteConfirmationTitle), isPresented: isConfirmingDeletion, presenting: topicPendingDeletion) { topic in
			Button(TopicStrings.deleteTopic, role: .destructive) {
				store.deleteCustomTopic(topic)
			}
			Button(TopicStrings.cancel, role: .cancel) {
			}
		}
		.settingsAccentTint()
		.task {
			openInitialTopicIfNeeded()
		}
	}
}

// MARK: - Private

private extension TopicsScreen {

	var store: TopicStore {
		TopicStore.shared
	}

	var isSearching: Bool {
		!trimmedSearchText.isEmpty
	}

	var trimmedSearchText: String {
		searchText.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	/// My Topics always shows while not searching, for its New Topic row.
	var showsMyTopics: Bool {
		!isSearching || !myTopics.isEmpty
	}

	var myTopics: [StoryKit.Topic] {
		filtered(store.customTopics)
	}

	var wireloomTopics: [StoryKit.Topic] {
		filtered(store.builtInTopics)
	}

	func filtered(_ topics: [StoryKit.Topic]) -> [StoryKit.Topic] {
		guard isSearching else {
			return topics
		}
		let text = trimmedSearchText
		return topics.filter { $0.name.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
	}

	var deleteConfirmationTitle: String {
		guard let topicPendingDeletion else {
			return TopicStrings.deleteTopic
		}
		return TopicStrings.deleteConfirmationTitle(topicPendingDeletion.name)
	}

	var isConfirmingDeletion: Binding<Bool> {
		Binding {
			topicPendingDeletion != nil
		} set: { isPresented in
			if !isPresented {
				topicPendingDeletion = nil
			}
		}
	}

	@ViewBuilder var doneButton: some View {
		if #available(iOS 26, *) {
			Button(TopicStrings.done, systemImage: "checkmark") {
				dismiss()
			}
		} else {
			Button(TopicStrings.done) {
				dismiss()
			}
		}
	}

	func open(_ topic: StoryKit.Topic) {
		if topic.isBuiltIn {
			shownBuiltInTopicID = topic.id
		} else {
			editorRequest = .edit(topic)
		}
	}

	func openInitialTopicIfNeeded() {
		guard !didOpenInitialTopic else {
			return
		}
		didOpenInitialTopic = true
		guard let initialTopicID, let topic = store.topic(withID: initialTopicID) else {
			return
		}
		open(topic)
	}
}

// MARK: - Row

/// A topic in the list: its name, what it has, the bell of a followed topic
/// (its notification setting, Technotes/Wireloom12Design.md, section 7) and
/// the follow control. The controls act at once; the rest of the row opens the topic.
private struct TopicRow: View {

	let topic: StoryKit.Topic
	let open: () -> Void

	@State private var followTapCount = 0

	var body: some View {
		let store = TopicStore.shared
		let isFollowed = store.isFollowed(topic)
		HStack(spacing: 12) {
			Button(action: open) {
				VStack(alignment: .leading, spacing: 2) {
					Text(verbatim: topic.name)
						.font(.body)
						.foregroundStyle(Color.primary)
					Text(verbatim: detailText(store: store))
						.font(.footnote)
						.foregroundStyle(Color.secondary)
				}
				.multilineTextAlignment(.leading)
				.frame(maxWidth: .infinity, alignment: .leading)
				.contentShape(Rectangle())
			}
			.buttonStyle(.plain)

			// The bell and the follow control, each a 44 pt target, side by side without overlapping.
			HStack(spacing: 0) {
				if isFollowed {
					TopicNotificationLevelMenu(topic: topic)
				}
				Button {
					followTapCount += 1
					store.setFollowed(!isFollowed, for: topic)
				} label: {
					Image(systemName: isFollowed ? "checkmark.circle.fill" : "plus.circle")
						.font(.system(size: 26))
						.foregroundStyle(isFollowed ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
						.frame(width: 44, height: 44)
						.contentShape(Rectangle())
				}
				.buttonStyle(.borderless)
				.accessibilityLabel(isFollowed ? TopicStrings.unfollowAccessibilityLabel(topic.name) : TopicStrings.followAccessibilityLabel(topic.name))
				.sensoryFeedback(.impact(weight: .light), trigger: followTapCount)
			}
			// 44 pt targets in a row no taller than its text needs.
			.padding(.vertical, -7)
			.padding(.trailing, -9)
		}
	}

	private func detailText(store: TopicStore) -> String {
		// The counts are not observable themselves; the revision goes up when they change.
		_ = store.assignmentRevision
		let storyCount = store.matchCount(for: topic)
		if topic.isBuiltIn {
			return TopicStrings.storiesText(storyCount)
		}
		return TopicStrings.customTopicDetail(keywordCount: topic.keywords.count, storyCount: storyCount)
	}
}

#endif
