//
//  TopicsPreferencesDetailViews.swift
//  Wireloom
//
//  The right side of the Topics pane in Settings
//  (Technotes/Wireloom12Design.md, section 6): a Wireloom topic, read-only,
//  and the editor for one of the reader's topics or a new one.
//

import SwiftUI
import StoryKit

// MARK: - A Wireloom topic

/// A Wireloom topic: its name, Follow and its notification setting, its
/// keywords as chips, Duplicate to My Topics, and the current stories that
/// have it.
struct TopicsPreferencesWireloomTopicView: View {

	let model: TopicsPreferencesModel
	let topic: StoryKit.Topic

	private static let maximumStoriesShown = 5

	var body: some View {
		ScrollView {
			VStack(alignment: .leading, spacing: 14.0) {
				Text(verbatim: topic.name)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				Toggle(TopicStrings.follow, isOn: isFollowed)
					.toggleStyle(.checkbox)
					.accessibilityLabel(Text(verbatim: TopicStrings.followAccessibilityLabel(topic.name)))
				TopicNotificationDetailControl(topic: topic)
				VStack(alignment: .leading, spacing: 8.0) {
					TopicsPreferencesHeading(title: TopicStrings.keywordsHeader)
					keywordChips
					Text(verbatim: TopicStrings.builtInFooter(minimumMatches: topic.effectiveMinimumMatches))
						.font(.callout)
						.foregroundStyle(.secondary)
						.fixedSize(horizontal: false, vertical: true)
				}
				Button(TopicStrings.duplicateToMyTopics) {
					model.request(.duplicate(topic))
				}
				Divider()
				VStack(alignment: .leading, spacing: 8.0) {
					TopicsPreferencesHeading(title: TopicStrings.storiesNowHeader)
					storyRows
				}
			}
			.padding(20.0)
			.frame(maxWidth: .infinity, alignment: .leading)
		}
	}
}

private extension TopicsPreferencesWireloomTopicView {

	var isFollowed: Binding<Bool> {
		Binding {
			TopicStore.shared.isFollowed(topic)
		} set: { newValue in
			TopicStore.shared.setFollowed(newValue, for: topic)
		}
	}

	var keywordChips: some View {
		TopicChipFlowLayout(spacing: 6.0) {
			ForEach(Array(topic.keywords.enumerated()), id: \.offset) { _, keyword in
				TopicsPreferencesKeywordChip(text: keyword)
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
			Text(verbatim: TopicStrings.noStoriesNow)
				.foregroundStyle(.secondary)
		} else {
			ForEach(stories) { story in
				Text(verbatim: story.listHeadline)
					.lineLimit(2)
					.fixedSize(horizontal: false, vertical: true)
					.frame(maxWidth: .infinity, alignment: .leading)
			}
		}
	}
}

// MARK: - Editor

/// The editor for one of the reader's topics, or a new one: the name, the
/// keywords, how many of them an article must mention with a live count of
/// matching stories, Follow and the notification setting, Delete Topic, and
/// Revert and Save. Nothing but Follow and the notification setting is saved
/// until Save.
struct TopicsPreferencesEditorView: View {

	@Bindable var model: TopicsPreferencesModel

	@FocusState private var focusedField: Field?

	private enum Field: Hashable {
		case name
		case addKeyword
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 14.0) {
				nameSection
				keywordsSection
				mustMentionSection
				if let editedTopic = model.editedTopic {
					Toggle(TopicStrings.follow, isOn: isFollowed(editedTopic))
						.toggleStyle(.checkbox)
						.accessibilityLabel(Text(verbatim: TopicStrings.followAccessibilityLabel(editedTopic.name)))
					TopicNotificationDetailControl(topic: editedTopic)
				}
			}
			.padding(20.0)
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
			Divider()
			buttons
				.padding(.horizontal, 20.0)
				.padding(.vertical, 12.0)
		}
		.onChange(of: model.pendingKeyword) {
			// A pasted list, or Return taken as a line break.
			if model.pendingKeywordHasSeparator() {
				model.commitPendingKeyword()
			}
		}
		.onChange(of: model.nameFocusRequestCount) {
			focusedField = .name
		}
		.onAppear {
			if model.isNewTopic {
				focusedField = .name
			}
		}
		.task(id: model.previewInput) {
			await model.updateMatchCount()
		}
	}
}

private extension TopicsPreferencesEditorView {

	var nameSection: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			TopicsPreferencesHeading(title: TopicStrings.nameHeader)
			TextField(TopicStrings.nameHeader, text: name)
				.textFieldStyle(.roundedBorder)
				.focused($focusedField, equals: .name)
				.accessibilityLabel(Text(verbatim: TopicStrings.nameHeader))
			if let nameError = model.nameError {
				errorText(nameError)
			}
		}
	}

	var keywordsSection: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			TopicsPreferencesHeading(title: TopicStrings.keywordsHeader)
			TopicsPreferencesListBox {
				List(selection: $model.selectedKeywords) {
					ForEach(model.keywords, id: \.self) { keyword in
						Text(verbatim: keyword)
					}
				}
				.listStyle(.inset)
				.frame(minHeight: 80.0, maxHeight: .infinity)
				.accessibilityLabel(Text(verbatim: TopicStrings.keywordsHeader))
				.onDeleteCommand {
					model.removeSelectedKeywords()
				}
			} bar: {
				HStack(spacing: 0.0) {
					TopicsPreferencesAddRemoveButtons(addLabel: TopicStrings.addKeyword, removeLabel: TopicStrings.removeKeyword, canAdd: model.canAddKeywords, canRemove: !model.selectedKeywords.isEmpty) {
						addKeyword()
					} remove: {
						model.removeSelectedKeywords()
					}
					Divider()
						.frame(height: 14.0)
					// A field that grows keeps the line breaks of a pasted list.
					TextField(TopicStrings.addKeywordPlaceholder, text: $model.pendingKeyword, axis: .vertical)
						.lineLimit(1...3)
						.textFieldStyle(.plain)
						.padding(.horizontal, 8.0)
						.padding(.vertical, 4.0)
						.focused($focusedField, equals: .addKeyword)
						.disabled(!model.canAddKeywords)
						.accessibilityLabel(Text(verbatim: TopicStrings.addKeywordPlaceholder))
						.onSubmit {
							model.commitPendingKeyword()
							focusedField = .addKeyword
						}
				}
			}
			Text(verbatim: TopicStrings.keywordsFooter)
				.font(.callout)
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
			if let keywordsError = model.keywordsError {
				errorText(keywordsError)
			}
		}
	}

	var mustMentionSection: some View {
		VStack(alignment: .leading, spacing: 4.0) {
			HStack(spacing: 8.0) {
				Text(verbatim: TopicStrings.mustMentionTitle)
				Picker(TopicStrings.mustMentionTitle, selection: minimumMatches) {
					ForEach(model.minimumMatchesOptions, id: \.self) { option in
						Text(verbatim: TopicStrings.mustMentionOption(option))
							.tag(option)
					}
				}
				.pickerStyle(.menu)
				.labelsHidden()
				.fixedSize()
			}
			// The line keeps its room, so the pane does not move while counting.
			HStack(spacing: 6.0) {
				if model.isCounting {
					ProgressView()
						.controlSize(.small)
						.accessibilityLabel(Text(verbatim: TopicStrings.countingMatchesAccessibilityLabel))
				}
				if let matchCount = model.matchCount {
					Text(verbatim: TopicStrings.matchesCurrentStories(matchCount))
						.font(.callout)
						.foregroundStyle(.secondary)
				}
			}
			.frame(height: 18.0, alignment: .leading)
		}
	}

	var buttons: some View {
		HStack(spacing: 12.0) {
			if model.editedTopic != nil {
				Button(TopicStrings.deleteTopicEllipsis) {
					model.requestDeletion()
				}
			}
			Spacer()
			Button(TopicStrings.revert) {
				model.revert()
			}
			.disabled(!model.isChanged)
			Button(TopicStrings.save) {
				model.save()
			}
			// Return in the add field adds the keyword; everywhere else it saves.
			.keyboardShortcut(focusedField == .addKeyword ? nil : KeyboardShortcut.defaultAction)
			.disabled(!model.canSave)
		}
	}

	var name: Binding<String> {
		Binding {
			model.name
		} set: { newValue in
			model.setName(newValue)
		}
	}

	var minimumMatches: Binding<Int> {
		Binding {
			model.effectiveMinimumMatches
		} set: { newValue in
			model.setMinimumMatches(newValue)
		}
	}

	/// Following is not part of the draft: it changes at once, as in the list.
	func isFollowed(_ topic: StoryKit.Topic) -> Binding<Bool> {
		Binding {
			TopicStore.shared.isFollowed(topic)
		} set: { newValue in
			TopicStore.shared.setFollowed(newValue, for: topic)
		}
	}

	/// The + button: adds what is typed, or goes to the field when nothing is.
	func addKeyword() {
		if model.pendingKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
			focusedField = .addKeyword
		} else {
			model.commitPendingKeyword()
		}
	}

	func errorText(_ error: TopicValidationError) -> some View {
		Text(verbatim: error.errorDescription ?? "")
			.font(.callout)
			.foregroundStyle(Color.red)
			.fixedSize(horizontal: false, vertical: true)
	}
}
