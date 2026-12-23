//
//  TopicsPreferencesModel.swift
//  Wireloom
//
//  The state of the Topics pane in Settings (Technotes/Wireloom12Design.md,
//  section 6): which topic is selected, the draft of the reader's topic being
//  edited, and what waits on the Save / Discard / Cancel question. The topics
//  themselves are `TopicStore`'s; nothing is saved there until Save, except
//  following, which every checkbox changes at once.
//

import Foundation
import Observation
import StoryKit

@MainActor @Observable final class TopicsPreferencesModel {

	/// The selection while a topic not saved yet is being edited. Wireloom's
	/// IDs start with `wl.` and the reader's with `user.`.
	static let newTopicID = "wireloom.topics.new"

	/// One row of the list: a topic, or the topic not saved yet.
	struct Row: Identifiable, Hashable {
		let id: String
		let name: String
		/// Nil for the topic not saved yet.
		let topic: StoryKit.Topic?
	}

	/// Something that leaves the topic being edited.
	enum Action: Equatable {
		case select(String?)
		case newTopic
		case duplicate(StoryKit.Topic)
		case closeWindow
	}

	/// What the delete confirmation is about. `topic` is nil for the topic not saved yet.
	struct DeletionRequest: Equatable {
		let name: String
		let topic: StoryKit.Topic?
	}

	/// What Save would save.
	struct Draft: Equatable {
		var name: String
		var keywords: [String]
		var minimumMatches: Int
	}

	/// What the count of matching stories depends on.
	struct PreviewInput: Equatable {
		let topicID: String?
		let keywords: [String]
		let minimumMatches: Int
	}

	// MARK: - List

	var searchText = ""
	private(set) var selectedTopicID: String?
	/// Goes up when the list should scroll to the selection.
	private(set) var scrollRequestCount = 0

	// MARK: - Draft

	/// True while one of the reader's topics, or a new one, is in the editor.
	private(set) var isEditing = false
	/// The saved topic in the editor. Nil for a new topic.
	private(set) var editedTopic: StoryKit.Topic?
	/// A copy of another topic can be saved as it is.
	private(set) var isDuplicate = false
	private(set) var name = ""
	private(set) var keywords = [String]()
	var pendingKeyword = ""
	var selectedKeywords = Set<String>()
	private(set) var minimumMatches = 1
	private(set) var hasEditedName = false
	private(set) var hasEditedKeywords = false
	private(set) var matchCount: Int?
	private(set) var isCounting = false
	/// Goes up when the name field should take the keyboard.
	private(set) var nameFocusRequestCount = 0
	private var originalDraft = Draft(name: "", keywords: [], minimumMatches: 1)

	// MARK: - Questions

	/// Set while the Save / Discard / Cancel alert is up.
	private(set) var pendingAction: Action?
	/// Set while the delete confirmation is up.
	private(set) var deletionRequest: DeletionRequest?

	/// Closes the Settings window. Set by the pane's view controller.
	@ObservationIgnored var closeWindow: (() -> Void)?

	/// The pop-up offers Any keyword, At least 2 and At least 3.
	private static let maximumMinimumMatches = 3
	private static let previewDelay = Duration.milliseconds(300)

	private var store: TopicStore {
		TopicStore.shared
	}
}

// MARK: - List

extension TopicsPreferencesModel {

	var isSearching: Bool {
		!trimmedSearchText.isEmpty
	}

	/// The reader's topics, with the one not saved yet first.
	var myTopicRows: [Row] {
		var rows = [Row]()
		if isNewTopic {
			let draftName = name.trimmingCharacters(in: .whitespacesAndNewlines)
			rows.append(Row(id: Self.newTopicID, name: draftName.isEmpty ? TopicStrings.newTopic : draftName, topic: nil))
		}
		rows.append(contentsOf: filtered(store.customTopics).map { Row(id: $0.id, name: $0.name, topic: $0) })
		return rows
	}

	var wireloomTopicRows: [Row] {
		filtered(store.builtInTopics).map { Row(id: $0.id, name: $0.name, topic: $0) }
	}

	/// The saved topic that is selected.
	var selectedTopic: StoryKit.Topic? {
		guard let selectedTopicID else {
			return nil
		}
		return store.topic(withID: selectedTopicID)
	}

	/// True while a topic not saved yet is in the editor.
	var isNewTopic: Bool {
		isEditing && editedTopic == nil
	}

	/// The reader's topics can be deleted; Wireloom's cannot.
	var canDeleteSelection: Bool {
		isEditing
	}

	/// Opens the pane on a topic: the search is cleared so that it shows, and
	/// the list scrolls to it. Unsaved changes are asked about first.
	func show(topicID: String) {
		guard store.topic(withID: topicID) != nil else {
			return
		}
		searchText = ""
		request(.select(topicID))
	}

	/// Does `action`, after asking about unsaved changes when there are any.
	func request(_ action: Action) {
		if case .select(let topicID) = action, topicID == selectedTopicID {
			scrollRequestCount += 1
			return
		}
		guard !hasUnsavedChanges else {
			pendingAction = action
			return
		}
		perform(action)
	}

	/// The answer to the Save / Discard / Cancel alert: Save or Discard.
	/// When the topic cannot be saved, it stays in the editor with the reason showing.
	func resolvePendingAction(saving: Bool) {
		guard let action = pendingAction else {
			return
		}
		pendingAction = nil
		if saving {
			guard save() else {
				return
			}
		}
		perform(action)
	}

	func cancelPendingAction() {
		pendingAction = nil
	}

	/// The store's topics changed, here or on another device.
	func storeDidChange() {
		guard let selectedTopicID, selectedTopicID != Self.newTopicID else {
			return
		}
		guard let current = store.topic(withID: selectedTopicID) else {
			// Deleted on another device.
			pendingAction = nil
			deletionRequest = nil
			select(nil)
			return
		}
		guard isEditing, let editedTopic, current != editedTopic else {
			return
		}
		if isChanged {
			// The draft stays; Save writes it over the other device's change.
			self.editedTopic = current
		} else {
			beginEditing(current)
		}
	}
}

// MARK: - Draft

extension TopicsPreferencesModel {

	/// The name of the topic in the editor, for the alerts.
	var draftDisplayName: String {
		let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
		if !trimmedName.isEmpty {
			return trimmedName
		}
		return editedTopic?.name ?? TopicStrings.newTopic
	}

	/// The keyword rows and whatever is typed in the add field, which Save takes too.
	var draftKeywords: [String] {
		Self.keywords(keywords, adding: Self.keywordPieces(of: pendingKeyword))
	}

	var canAddKeywords: Bool {
		keywords.count < TopicStore.maximumKeywordsPerTopic
	}

	/// Any keyword, then At least 2 and At least 3 while there are that many keywords.
	var minimumMatchesOptions: [Int] {
		Array(1...max(1, min(Self.maximumMinimumMatches, draftKeywords.count)))
	}

	/// The chosen minimum, never more than the options offered.
	var effectiveMinimumMatches: Int {
		max(1, min(minimumMatches, minimumMatchesOptions.last ?? 1))
	}

	var isChanged: Bool {
		isEditing && currentDraft != originalDraft
	}

	/// True when leaving the editor would lose something.
	var hasUnsavedChanges: Bool {
		isChanged
	}

	var validationError: TopicValidationError? {
		store.validate(name: name, keywords: draftKeywords, editing: editedTopic)
	}

	var canSave: Bool {
		isEditing && validationError == nil && (isChanged || isDuplicate)
	}

	/// The message under the name: a repeated name at once, an empty one after the name was edited.
	var nameError: TopicValidationError? {
		switch validationError {
		case .duplicateName:
			return .duplicateName
		case .emptyName:
			return hasEditedName ? .emptyName : nil
		default:
			return nil
		}
	}

	/// The message under the keywords, after a keyword was added or removed.
	var keywordsError: TopicValidationError? {
		guard hasEditedKeywords, draftKeywords.isEmpty else {
			return nil
		}
		return .noKeywords
	}

	var previewInput: PreviewInput {
		PreviewInput(topicID: selectedTopicID, keywords: draftKeywords, minimumMatches: effectiveMinimumMatches)
	}

	func setName(_ newName: String) {
		guard newName != name else {
			return
		}
		name = newName
		hasEditedName = true
	}

	func setMinimumMatches(_ newValue: Int) {
		minimumMatches = newValue
	}

	/// Adds what is typed in the add field: split on commas and line breaks,
	/// without repeats, up to the maximum.
	func commitPendingKeyword() {
		let pieces = Self.keywordPieces(of: pendingKeyword)
		if !pieces.isEmpty {
			keywords = Self.keywords(keywords, adding: pieces)
			hasEditedKeywords = true
		}
		pendingKeyword = ""
	}

	/// True when the add field holds a comma or a line break: a pasted list, or Return taken as text.
	func pendingKeywordHasSeparator() -> Bool {
		pendingKeyword.contains { Self.isKeywordSeparator($0) }
	}

	func removeSelectedKeywords() {
		guard !selectedKeywords.isEmpty else {
			return
		}
		let removed = selectedKeywords
		keywords.removeAll { removed.contains($0) }
		selectedKeywords = []
		hasEditedKeywords = true
	}

	/// Saves the draft. Returns false, with the reason showing under its field, when it cannot be saved.
	@discardableResult func save() -> Bool {
		guard isEditing else {
			return false
		}
		let draft = currentDraft
		do {
			if let editedTopic {
				let updatedTopic = StoryKit.Topic(id: editedTopic.id, name: draft.name, keywords: draft.keywords, minimumMatches: draft.minimumMatches, isBuiltIn: false)
				try store.updateCustomTopic(updatedTopic)
				if let savedTopic = store.topic(withID: editedTopic.id) {
					beginEditing(savedTopic)
				}
			} else {
				// A new topic is followed when saved.
				let newTopic = try store.addCustomTopic(name: draft.name, keywords: draft.keywords, minimumMatches: draft.minimumMatches)
				select(newTopic.id)
			}
			return true
		} catch {
			// The store refused it: show why under the field.
			hasEditedName = true
			hasEditedKeywords = true
			return false
		}
	}

	/// Puts the draft back as it was when the editor opened on it.
	func revert() {
		guard isEditing else {
			return
		}
		load(originalDraft)
	}

	/// Asks before deleting the topic in the editor. A new topic nothing was typed in just goes.
	func requestDeletion() {
		guard isEditing else {
			return
		}
		if let editedTopic {
			deletionRequest = DeletionRequest(name: editedTopic.name, topic: editedTopic)
		} else if isChanged {
			deletionRequest = DeletionRequest(name: draftDisplayName, topic: nil)
		} else {
			select(nil)
		}
	}

	func confirmDeletion() {
		guard let request = deletionRequest else {
			return
		}
		deletionRequest = nil
		select(nil)
		if let topic = request.topic {
			store.deleteCustomTopic(topic)
		}
	}

	func cancelDeletion() {
		deletionRequest = nil
	}

	/// Counts the current stories the draft would match, after a pause in the
	/// changes. The view runs it in a task keyed on `previewInput`, so a newer
	/// change cancels this one.
	func updateMatchCount() async {
		let keywords = draftKeywords
		guard isEditing, !keywords.isEmpty else {
			matchCount = nil
			isCounting = false
			return
		}
		let minimum = effectiveMinimumMatches
		isCounting = true
		try? await Task.sleep(for: Self.previewDelay)
		guard !Task.isCancelled else {
			return
		}
		let count = await store.previewMatchCount(name: name, keywords: keywords, minimumMatches: minimum)
		guard !Task.isCancelled else {
			return
		}
		matchCount = count
		isCounting = false
	}
}

// MARK: - Private

private extension TopicsPreferencesModel {

	var trimmedSearchText: String {
		searchText.trimmingCharacters(in: .whitespacesAndNewlines)
	}

	func filtered(_ topics: [StoryKit.Topic]) -> [StoryKit.Topic] {
		guard isSearching else {
			return topics
		}
		let text = trimmedSearchText
		return topics.filter { $0.name.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
	}

	var currentDraft: Draft {
		let keywords = draftKeywords
		// With no keywords left the choice cannot be shown; it is not a change by itself.
		let draftMinimum = keywords.isEmpty ? min(minimumMatches, Self.maximumMinimumMatches) : effectiveMinimumMatches
		return Draft(name: name.trimmingCharacters(in: .whitespacesAndNewlines), keywords: keywords, minimumMatches: draftMinimum)
	}

	/// Does `action` without asking. Whatever is in the editor is dropped.
	func perform(_ action: Action) {
		switch action {
		case .select(let topicID):
			select(topicID)
		case .newTopic:
			searchText = ""
			beginEditingNewTopic(Draft(name: "", keywords: [], minimumMatches: 1), isDuplicate: false)
		case .duplicate(let topic):
			searchText = ""
			let copiedKeywords = Array(topic.keywords.prefix(TopicStore.maximumKeywordsPerTopic))
			let draft = Draft(name: TopicStrings.copyName(topic.name), keywords: copiedKeywords, minimumMatches: min(topic.effectiveMinimumMatches, Self.maximumMinimumMatches))
			beginEditingNewTopic(draft, isDuplicate: true)
		case .closeWindow:
			// The window keeps the pane; it comes back as last saved.
			if isNewTopic {
				select(nil)
			} else {
				revert()
			}
			closeWindow?()
		}
	}

	/// Selects a saved topic, or nothing, and opens the editor on one of the reader's.
	func select(_ topicID: String?) {
		guard let topicID, let topic = store.topic(withID: topicID) else {
			selectedTopicID = nil
			endEditing()
			return
		}
		selectedTopicID = topic.id
		scrollRequestCount += 1
		if topic.isBuiltIn {
			endEditing()
		} else {
			beginEditing(topic)
		}
	}

	func beginEditing(_ topic: StoryKit.Topic) {
		isEditing = true
		editedTopic = topic
		isDuplicate = false
		load(Draft(name: topic.name, keywords: topic.keywords, minimumMatches: min(topic.effectiveMinimumMatches, Self.maximumMinimumMatches)))
	}

	func beginEditingNewTopic(_ draft: Draft, isDuplicate: Bool) {
		selectedTopicID = Self.newTopicID
		scrollRequestCount += 1
		isEditing = true
		editedTopic = nil
		self.isDuplicate = isDuplicate
		load(draft)
		nameFocusRequestCount += 1
	}

	func endEditing() {
		isEditing = false
		editedTopic = nil
		isDuplicate = false
		load(Draft(name: "", keywords: [], minimumMatches: 1))
	}

	/// Fills the editor from `draft`, which becomes what Revert goes back to.
	func load(_ draft: Draft) {
		originalDraft = draft
		name = draft.name
		keywords = draft.keywords
		minimumMatches = draft.minimumMatches
		pendingKeyword = ""
		selectedKeywords = []
		hasEditedName = false
		hasEditedKeywords = false
		matchCount = nil
		isCounting = false
	}

	static func isKeywordSeparator(_ character: Character) -> Bool {
		character == "," || character.isNewline
	}

	/// The keywords in `text`: split on commas and line breaks, trimmed, without empty ones.
	static func keywordPieces(of text: String) -> [String] {
		text.split(whereSeparator: { isKeywordSeparator($0) })
			.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
			.filter { !$0.isEmpty }
	}

	/// `keywords` with `pieces` added: none that is already there, ignoring case and accents, and no more than the maximum.
	static func keywords(_ keywords: [String], adding pieces: [String]) -> [String] {
		var result = keywords
		for piece in pieces {
			guard result.count < TopicStore.maximumKeywordsPerTopic else {
				break
			}
			let isRepeated = result.contains { $0.compare(piece, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
			if !isRepeated {
				result.append(piece)
			}
		}
		return result
	}
}
