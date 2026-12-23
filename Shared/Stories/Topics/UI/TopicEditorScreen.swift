//
//  TopicEditorScreen.swift
//  Wireloom
//
//  The editor for one of the reader's topics, and for a new one
//  (Technotes/Wireloom11Design.md, section 5). A sheet with Cancel and Save:
//  the name, the keywords, how many of them an article must mention with a
//  live count of matching stories, and, for an existing topic, Follow, its
//  notification setting while followed (Technotes/Wireloom12Design.md,
//  section 7) and Delete Topic. Nothing is saved until Save.
//

#if os(iOS)

import SwiftUI
import StoryKit

struct TopicEditorScreen: View {

	/// The topic being edited. Nil for a new topic.
	private let existingTopic: StoryKit.Topic?
	/// The draft the editor opened with, to tell whether anything changed.
	private let originalDraft: Draft
	/// A copy of another topic can be saved as it is.
	private let isDuplicate: Bool

	@Environment(\.dismiss) private var dismiss
	@State private var name: String
	@State private var keywords: [String]
	@State private var pendingKeyword = ""
	@State private var minimumMatches: Int
	@State private var isFollowed: Bool
	@State private var notificationLevel: TopicNotificationLevel
	@State private var hasEditedName = false
	@State private var hasEditedKeywords = false
	@State private var matchCount: Int?
	@State private var isCounting = false
	@State private var isConfirmingDiscard = false
	@State private var isConfirmingDelete = false
	@FocusState private var focusedField: Field?

	fileprivate enum Field: Hashable {
		case name
		case addKeyword
	}

	/// What Save would save.
	fileprivate struct Draft: Equatable {
		var name: String
		var keywords: [String]
		var minimumMatches: Int
		var isFollowed: Bool
		/// The topic's notification setting. None while the draft is not followed.
		var notificationLevel: TopicNotificationLevel
	}

	/// What the count of matching stories depends on.
	fileprivate struct PreviewInput: Equatable {
		let keywords: [String]
		let minimumMatches: Int
	}

	/// The picker offers Any keyword, At least 2 and At least 3.
	private static let maximumMinimumMatches = 3
	private static let previewDelay = Duration.milliseconds(300)

	init(request: TopicEditorRequest) {
		let draft: Draft
		switch request {
		case .new:
			existingTopic = nil
			isDuplicate = false
			draft = Draft(name: "", keywords: [], minimumMatches: 1, isFollowed: true, notificationLevel: .none)
		case .edit(let topic):
			existingTopic = topic
			isDuplicate = false
			let isTopicFollowed = TopicStore.shared.isFollowed(topic)
			draft = Draft(name: topic.name, keywords: topic.keywords, minimumMatches: min(topic.effectiveMinimumMatches, Self.maximumMinimumMatches), isFollowed: isTopicFollowed, notificationLevel: isTopicFollowed ? StoryNotificationCenter.shared.notificationLevel(forTopicID: topic.id) : .none)
		case .duplicate(let topic):
			existingTopic = nil
			isDuplicate = true
			let copiedKeywords = Array(topic.keywords.prefix(TopicStore.maximumKeywordsPerTopic))
			draft = Draft(name: TopicStrings.copyName(topic.name), keywords: copiedKeywords, minimumMatches: min(topic.effectiveMinimumMatches, Self.maximumMinimumMatches), isFollowed: true, notificationLevel: .none)
		}
		originalDraft = draft
		_name = State(initialValue: draft.name)
		_keywords = State(initialValue: draft.keywords)
		_minimumMatches = State(initialValue: draft.minimumMatches)
		_isFollowed = State(initialValue: draft.isFollowed)
		_notificationLevel = State(initialValue: draft.notificationLevel)
	}

	var body: some View {
		NavigationStack {
			Form {
				nameSection
				keywordsSection
				mustMentionSection
				if existingTopic != nil {
					Section {
						Toggle(TopicStrings.follow, isOn: $isFollowed)
						if isFollowed {
							TopicNotificationLevelPicker(title: TopicStrings.notifications, selection: $notificationLevel)
						}
					} footer: {
						if isFollowed {
							Text(TopicStrings.notificationLevelFooter(notificationLevel))
						}
					}
					Section {
						Button(TopicStrings.deleteTopic, role: .destructive) {
							isConfirmingDelete = true
						}
						.frame(maxWidth: .infinity)
					}
				}
			}
			.navigationTitle(existingTopic == nil ? TopicStrings.newTopic : TopicStrings.editTopic)
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button(TopicStrings.cancel) {
						cancel()
					}
				}
				ToolbarItem(placement: .confirmationAction) {
					Button(TopicStrings.save) {
						save()
					}
					.disabled(!canSave)
				}
			}
			.confirmationDialog(TopicStrings.discardChangesTitle, isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
				Button(TopicStrings.discardChanges, role: .destructive) {
					dismiss()
				}
				Button(TopicStrings.keepEditing, role: .cancel) {
				}
			}
			.alert(Text(deleteConfirmationTitle), isPresented: $isConfirmingDelete) {
				Button(TopicStrings.deleteTopic, role: .destructive) {
					deleteTopic()
				}
				Button(TopicStrings.cancel, role: .cancel) {
				}
			}
		}
		.interactiveDismissDisabled(isChanged)
		.settingsAccentTint()
		.onChange(of: name) {
			hasEditedName = true
		}
		.onChange(of: pendingKeyword) { _, newValue in
			// Return in the field, and pasted lists.
			if newValue.contains(where: { Self.isKeywordSeparator($0) }) {
				commitPendingKeyword()
			}
		}
		.task(id: PreviewInput(keywords: draftKeywords, minimumMatches: effectiveMinimumMatches)) {
			await updateMatchCount()
		}
		.onAppear {
			if existingTopic == nil && !isDuplicate {
				focusedField = .name
			}
		}
	}
}

// MARK: - Sections

private extension TopicEditorScreen {

	var nameSection: some View {
		Section {
			TextField(TopicStrings.nameHeader, text: $name)
				.focused($focusedField, equals: .name)
				.submitLabel(.next)
				.onSubmit {
					focusedField = .addKeyword
				}
		} header: {
			Text(TopicStrings.nameHeader)
		} footer: {
			if let nameError {
				errorText(nameError)
			}
		}
	}

	var keywordsSection: some View {
		Section {
			ForEach(keywords, id: \.self) { keyword in
				HStack(spacing: 10) {
					Button {
						remove(keyword)
					} label: {
						Image(systemName: "minus.circle.fill")
							.font(.title3)
							.foregroundStyle(Color.red)
					}
					.buttonStyle(.borderless)
					.accessibilityLabel(TopicStrings.removeKeywordAccessibilityLabel(keyword))
					Text(verbatim: keyword)
				}
			}
			if keywords.count < TopicStore.maximumKeywordsPerTopic {
				// A field that grows takes Return as a line break, which adds the keyword
				// (`onChange` of `pendingKeyword`) and leaves the keyboard up; a pasted list keeps its line breaks.
				TextField(TopicStrings.addKeywordPlaceholder, text: $pendingKeyword, axis: .vertical)
					.lineLimit(1...4)
					.focused($focusedField, equals: .addKeyword)
					.textInputAutocapitalization(.never)
					.onSubmit {
						commitPendingKeyword()
						focusedField = .addKeyword
					}
			}
		} header: {
			Text(TopicStrings.keywordsHeader)
		} footer: {
			VStack(alignment: .leading, spacing: 6) {
				Text(TopicStrings.keywordsFooter)
				if let keywordsError {
					errorText(keywordsError)
				}
			}
		}
	}

	var mustMentionSection: some View {
		Section {
			Picker(TopicStrings.mustMentionTitle, selection: minimumMatchesSelection) {
				ForEach(minimumMatchesOptions, id: \.self) { option in
					Text(TopicStrings.mustMentionOption(option))
						.tag(option)
				}
			}
			.pickerStyle(.menu)
		} footer: {
			if !draftKeywords.isEmpty {
				HStack(spacing: 6) {
					if isCounting {
						ProgressView()
							.controlSize(.small)
							.accessibilityLabel(TopicStrings.countingMatchesAccessibilityLabel)
					}
					if let matchCount {
						Text(TopicStrings.matchesCurrentStories(matchCount))
					}
				}
			}
		}
	}

	func errorText(_ error: TopicValidationError) -> some View {
		Text(error.errorDescription ?? "")
			.foregroundStyle(Color.red)
	}
}

// MARK: - Draft

private extension TopicEditorScreen {

	nonisolated static func isKeywordSeparator(_ character: Character) -> Bool {
		character == "," || character.isNewline
	}

	/// The keywords in `text`: split on commas and line breaks, trimmed, without empty ones.
	nonisolated static func keywordPieces(of text: String) -> [String] {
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

	/// The keyword rows and whatever is typed in the add field, which Save takes too.
	var draftKeywords: [String] {
		Self.keywords(keywords, adding: Self.keywordPieces(of: pendingKeyword))
	}

	/// Any keyword, then At least 2 and At least 3 while there are that many keywords.
	var minimumMatchesOptions: [Int] {
		Array(1...max(1, min(Self.maximumMinimumMatches, draftKeywords.count)))
	}

	/// The chosen minimum, never more than the options offered.
	var effectiveMinimumMatches: Int {
		max(1, min(minimumMatches, minimumMatchesOptions.last ?? 1))
	}

	var minimumMatchesSelection: Binding<Int> {
		Binding {
			effectiveMinimumMatches
		} set: { newValue in
			minimumMatches = newValue
		}
	}

	var currentDraft: Draft {
		let keywords = draftKeywords
		// With no keywords left the choice cannot be shown; it is not a change by itself.
		let draftMinimum = keywords.isEmpty ? min(minimumMatches, Self.maximumMinimumMatches) : effectiveMinimumMatches
		return Draft(name: name.trimmingCharacters(in: .whitespacesAndNewlines), keywords: keywords, minimumMatches: draftMinimum, isFollowed: isFollowed, notificationLevel: isFollowed ? notificationLevel : .none)
	}

	var isChanged: Bool {
		currentDraft != originalDraft
	}

	var validationError: TopicValidationError? {
		TopicStore.shared.validate(name: name, keywords: draftKeywords, editing: existingTopic)
	}

	var canSave: Bool {
		validationError == nil && (isChanged || isDuplicate)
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

	var deleteConfirmationTitle: String {
		TopicStrings.deleteConfirmationTitle(existingTopic?.name ?? name)
	}
}

// MARK: - Actions

private extension TopicEditorScreen {

	func commitPendingKeyword() {
		let pieces = Self.keywordPieces(of: pendingKeyword)
		if !pieces.isEmpty {
			keywords = Self.keywords(keywords, adding: pieces)
			hasEditedKeywords = true
		}
		pendingKeyword = ""
	}

	func remove(_ keyword: String) {
		keywords.removeAll { $0 == keyword }
		hasEditedKeywords = true
	}

	func cancel() {
		if isChanged {
			isConfirmingDiscard = true
		} else {
			dismiss()
		}
	}

	func save() {
		let draft = currentDraft
		let store = TopicStore.shared
		do {
			if let existingTopic {
				let updatedTopic = StoryKit.Topic(id: existingTopic.id, name: draft.name, keywords: draft.keywords, minimumMatches: draft.minimumMatches, isBuiltIn: false)
				try store.updateCustomTopic(updatedTopic)
				store.setFollowed(draft.isFollowed, for: updatedTopic)
				// Unfollowing forgets the setting; a followed topic gets the draft's.
				if draft.isFollowed && (draft.notificationLevel != originalDraft.notificationLevel || !originalDraft.isFollowed) {
					TopicNotificationLevelChoice.set(draft.notificationLevel, forTopicID: updatedTopic.id)
				}
			} else {
				// A new topic is followed when saved.
				try store.addCustomTopic(name: draft.name, keywords: draft.keywords, minimumMatches: draft.minimumMatches)
			}
			dismiss()
		} catch {
			// The store refused it: show why under the field.
			hasEditedName = true
			hasEditedKeywords = true
		}
	}

	func deleteTopic() {
		if let existingTopic {
			TopicStore.shared.deleteCustomTopic(existingTopic)
		}
		dismiss()
	}

	/// Counts the current stories the draft would match, after a pause in the changes.
	/// A newer change cancels this one (`task(id:)`).
	func updateMatchCount() async {
		let keywords = draftKeywords
		guard !keywords.isEmpty else {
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
		let count = await TopicStore.shared.previewMatchCount(name: name, keywords: keywords, minimumMatches: minimum)
		guard !Task.isCancelled else {
			return
		}
		matchCount = count
		isCounting = false
	}
}

#endif
