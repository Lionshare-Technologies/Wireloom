//
//  TopicsPreferencesView.swift
//  Wireloom
//
//  The Topics pane in Settings (Technotes/Wireloom12Design.md, section 6):
//  at the left a search field and the list of topics, the reader's and
//  Wireloom's, each with its follow checkbox, and + and − under the list;
//  at the right the selected topic (TopicsPreferencesDetailViews.swift).
//

import SwiftUI
import StoryKit

struct TopicsPreferencesView: View {

	@Bindable var model: TopicsPreferencesModel

	private static let margin: CGFloat = 20.0
	private static let listColumnWidth: CGFloat = 260.0

	var body: some View {
		HStack(alignment: .top, spacing: 0.0) {
			TopicsPreferencesListColumn(model: model)
				.frame(width: Self.listColumnWidth)
				.padding(.leading, Self.margin)
				.padding(.vertical, Self.margin)
			detail
				.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
		.onChange(of: TopicStore.shared.customTopics) {
			model.storeDidChange()
		}
		.alert(Text(verbatim: TopicStrings.unsavedChangesTitle(model.draftDisplayName)), isPresented: isAskingAboutChanges) {
			Button(TopicStrings.save) {
				model.resolvePendingAction(saving: true)
			}
			Button(TopicStrings.discardChanges, role: .destructive) {
				model.resolvePendingAction(saving: false)
			}
			Button(TopicStrings.cancel, role: .cancel) {
				model.cancelPendingAction()
			}
		} message: {
			Text(verbatim: TopicStrings.unsavedChangesMessage)
		}
		.alert(Text(verbatim: TopicStrings.deleteConfirmationTitle(model.deletionRequest?.name ?? model.draftDisplayName)), isPresented: isConfirmingDeletion) {
			Button(TopicStrings.deleteTopic, role: .destructive) {
				model.confirmDeletion()
			}
			Button(TopicStrings.cancel, role: .cancel) {
				model.cancelDeletion()
			}
		}
	}
}

private extension TopicsPreferencesView {

	@ViewBuilder var detail: some View {
		if model.isEditing {
			TopicsPreferencesEditorView(model: model)
		} else if let topic = model.selectedTopic {
			TopicsPreferencesWireloomTopicView(model: model, topic: topic)
				// A new topic starts scrolled to its top.
				.id(topic.id)
		} else {
			Text(verbatim: TopicStrings.selectTopic)
				.font(.title3)
				.foregroundStyle(.secondary)
				.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
	}

	var isAskingAboutChanges: Binding<Bool> {
		Binding {
			model.pendingAction != nil
		} set: { isPresented in
			if !isPresented {
				model.cancelPendingAction()
			}
		}
	}

	var isConfirmingDeletion: Binding<Bool> {
		Binding {
			model.deletionRequest != nil
		} set: { isPresented in
			if !isPresented {
				model.cancelDeletion()
			}
		}
	}
}

// MARK: - List column

/// The search field, the list of topics, and + and − under it.
private struct TopicsPreferencesListColumn: View {

	@Bindable var model: TopicsPreferencesModel

	var body: some View {
		VStack(spacing: 8.0) {
			TopicsPreferencesSearchField(text: $model.searchText)
			TopicsPreferencesListBox {
				list
			} bar: {
				TopicsPreferencesAddRemoveButtons(addLabel: TopicStrings.newTopic, removeLabel: TopicStrings.deleteTopic, canRemove: model.canDeleteSelection) {
					model.request(.newTopic)
				} remove: {
					model.requestDeletion()
				}
			}
		}
	}

	private var list: some View {
		let myTopicRows = model.myTopicRows
		let wireloomTopicRows = model.wireloomTopicRows
		return ScrollViewReader { proxy in
			List(selection: selection) {
				// My Topics shows while not searching even when empty: it is where + puts a topic.
				if !model.isSearching || !myTopicRows.isEmpty {
					Section {
						ForEach(myTopicRows) { row in
							TopicsPreferencesRow(row: row)
						}
					} header: {
						Text(verbatim: TopicStrings.myTopicsHeader)
					}
				}
				if !wireloomTopicRows.isEmpty {
					Section {
						ForEach(wireloomTopicRows) { row in
							TopicsPreferencesRow(row: row)
						}
					} header: {
						Text(verbatim: TopicStrings.wireloomTopicsHeader)
					}
				}
			}
			.listStyle(.inset)
			.accessibilityLabel(Text(verbatim: TopicStrings.title))
			.onDeleteCommand {
				if model.canDeleteSelection {
					model.requestDeletion()
				}
			}
			.onChange(of: model.scrollRequestCount) {
				if let selectedTopicID = model.selectedTopicID {
					proxy.scrollTo(selectedTopicID)
				}
			}
		}
	}

	/// Selecting another topic asks about unsaved changes first, so the list
	/// keeps its selection until the model changes it.
	private var selection: Binding<String?> {
		Binding {
			model.selectedTopicID
		} set: { topicID in
			model.request(.select(topicID))
		}
	}
}

// MARK: - Row

/// A topic in the list: its follow checkbox, which toggles at once, its name,
/// the bell with its notification setting while it is followed, and the
/// number of current stories that have it, when there are any.
private struct TopicsPreferencesRow: View {

	let row: TopicsPreferencesModel.Row

	var body: some View {
		HStack(spacing: 6.0) {
			Toggle(isOn: isFollowed) {
				Text(verbatim: TopicStrings.followAccessibilityLabel(row.name))
			}
			.toggleStyle(.checkbox)
			.labelsHidden()
			.disabled(row.topic == nil)
			Text(verbatim: row.name)
				.lineLimit(1)
				.truncationMode(.tail)
			Spacer(minLength: 4.0)
			if let topic = row.topic, TopicStore.shared.isFollowed(topic) {
				TopicNotificationBellMenu(topic: topic)
			}
			if storyCount > 0 {
				Text(verbatim: String.localizedStringWithFormat("%lld", storyCount))
					.monospacedDigit()
					.foregroundStyle(.secondary)
					.accessibilityLabel(Text(verbatim: TopicStrings.storyCount(storyCount)))
			}
		}
	}

	/// A topic not saved yet is followed when it is saved.
	private var isFollowed: Binding<Bool> {
		Binding {
			guard let topic = row.topic else {
				return true
			}
			return TopicStore.shared.isFollowed(topic)
		} set: { newValue in
			guard let topic = row.topic else {
				return
			}
			TopicStore.shared.setFollowed(newValue, for: topic)
		}
	}

	private var storyCount: Int {
		guard let topic = row.topic else {
			return 0
		}
		let store = TopicStore.shared
		// The counts are not observable themselves; the revision goes up when they change.
		_ = store.assignmentRevision
		return store.matchCount(for: topic)
	}
}
