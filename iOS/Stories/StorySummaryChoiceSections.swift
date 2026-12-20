//
//  StorySummaryChoiceSections.swift
//  Wireloom
//
//  The list sections for AI summaries (design 10.4): how summaries are
//  written, with what the choice means under it; Use Reader View Text and
//  Warn About Limited Source Text (Technotes/PrePublishDesign.md 1.3 and
//  5.2); the switch that makes the Summarize button start at once; for
//  Claude the API key and the two models; and for the cloud providers the
//  Reading Limits. Used by the
//  AI Summaries settings and, with the choices and the API key only, by the
//  summary screen of the introduction (design 10.6).
//
//  The choices are rows with a checkmark, as in the system's own settings,
//  and not a Picker, so that a choice that cannot be used is shown dimmed
//  with the reason under it. Which rows show comes from the model.
//

import SwiftUI
import StorySummarizer

struct StorySummaryChoiceSections: View {

	@Bindable var model: StorySummaryChoiceModel
	/// The introduction lists the choices and the API key only.
	var isIntroduction = false

	var body: some View {
		StorySummaryChoiceSection(model: model)
		if !isIntroduction && model.showsReaderViewText {
			StorySummaryReaderViewTextSection(model: model)
		}
		if !isIntroduction && model.showsLimitedSourceTextWarning {
			StorySummaryLimitedTextWarningSection(model: model)
		}
		if !isIntroduction && model.showsStartsImmediately {
			StorySummaryStartSection(model: model)
		}
		if model.showsClaudeSettings {
			StorySummaryClaudeSection(model: model, showsModels: !isIntroduction)
		}
		if !isIntroduction && model.showsReadingLimits {
			StorySummaryReadingLimitsSection(model: model)
		}
	}
}

// MARK: - Choices

/// AI Summaries: one row for each choice this build offers.
private struct StorySummaryChoiceSection: View {

	let model: StorySummaryChoiceModel

	var body: some View {
		Section {
			ForEach(model.choices, id: \.self) { option in
				StorySummaryChoiceRow(model: model, option: option)
			}
		} header: {
			Text(verbatim: StorySummaryStrings.sectionTitle)
		} footer: {
			Text(verbatim: StorySummaryStrings.explanation(for: model.choice))
		}
	}
}

/// A choice: its name, its subtitle under it, and a checkmark when it is
/// selected. A choice that cannot be used is dimmed, with the reason as its subtitle.
private struct StorySummaryChoiceRow: View {

	let model: StorySummaryChoiceModel
	let option: SummaryProviderChoice

	var body: some View {
		Button {
			withAnimation {
				model.choose(option)
			}
		} label: {
			label
		}
		.disabled(!canChoose)
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	private var isSelected: Bool {
		option == model.choice
	}

	private var canChoose: Bool {
		model.canChoose(option)
	}

	private var subtitle: String {
		model.unavailableText(for: option) ?? StorySummaryStrings.subtitle(for: option)
	}

	private var label: some View {
		HStack {
			VStack(alignment: .leading, spacing: 2.0) {
				Text(verbatim: StorySummaryStrings.name(for: option))
					.foregroundStyle(canChoose ? Color.primary : Color.secondary)
				Text(verbatim: subtitle)
					.font(Font.footnote)
					.foregroundStyle(Color.secondary)
			}
			Spacer()
			if isSelected {
				Image(systemName: "checkmark")
					.fontWeight(.semibold)
					.foregroundStyle(.tint)
					.accessibilityHidden(true)
			}
		}
		.contentShape(Rectangle())
	}
}

// MARK: - Use Reader View Text

/// "Use Reader View Text" (Technotes/PrePublishDesign.md 1.3). Turning it on
/// shows the disclaimer first, and Cancel leaves it off; turning it off is immediate.
private struct StorySummaryReaderViewTextSection: View {

	let model: StorySummaryChoiceModel
	@State private var isShowingDisclaimer = false

	var body: some View {
		Section {
			Toggle(isOn: usesReaderViewText) {
				Text(verbatim: StorySummaryStrings.readerViewTextSettingLabel)
			}
			.alert(Text(verbatim: StorySummaryStrings.readerViewTextDisclaimerTitle), isPresented: $isShowingDisclaimer) {
				disclaimerButtons
			} message: {
				Text(verbatim: StorySummaryStrings.readerViewTextDisclaimerMessage)
			}
		} footer: {
			Text(verbatim: StorySummaryStrings.readerViewTextSettingFooter)
		}
	}

	/// Cancel is the default action; it changes nothing.
	@ViewBuilder private var disclaimerButtons: some View {
		Button {
			withAnimation {
				model.acceptReaderViewTextDisclaimer()
			}
		} label: {
			Text(verbatim: StorySummaryStrings.readerViewTextDisclaimerAcceptTitle)
		}
		Button(role: .cancel) {
		} label: {
			Text(verbatim: StorySummaryStrings.readerViewTextDisclaimerCancelTitle)
		}
		.keyboardShortcut(.defaultAction)
	}

	/// The switch shows the setting itself, so it stays off until the disclaimer is accepted.
	private var usesReaderViewText: Binding<Bool> {
		Binding {
			model.usesReaderViewText
		} set: { isOn in
			if isOn {
				isShowingDisclaimer = true
			} else {
				withAnimation {
					model.turnOffReaderViewText()
				}
			}
		}
	}
}

/// "Warn About Limited Source Text", directly under Use Reader View Text
/// (Technotes/PrePublishDesign.md 5.2). This is how the warning is brought back.
private struct StorySummaryLimitedTextWarningSection: View {

	let model: StorySummaryChoiceModel

	var body: some View {
		Section {
			Toggle(isOn: warnsAboutLimitedSourceText) {
				Text(verbatim: StorySummaryStrings.limitedSourceTextWarningSettingLabel)
			}
		} footer: {
			Text(verbatim: StorySummaryStrings.limitedSourceTextWarningSettingFooter)
		}
	}

	private var warnsAboutLimitedSourceText: Binding<Bool> {
		Binding {
			model.warnsAboutLimitedSourceText
		} set: { isOn in
			model.setWarnsAboutLimitedSourceText(isOn)
		}
	}
}

// MARK: - Starting

/// “Start Summarizing Immediately when the AI Summary button is pressed.”
private struct StorySummaryStartSection: View {

	let model: StorySummaryChoiceModel

	var body: some View {
		Section {
			Toggle(isOn: startsImmediately) {
				Text(verbatim: StorySummaryStrings.startsImmediatelyLabel)
			}
		} footer: {
			Text(verbatim: StorySummaryStrings.startsImmediatelyFooter)
		}
	}

	private var startsImmediately: Binding<Bool> {
		Binding {
			model.startsImmediately
		} set: { isOn in
			model.setStartsImmediately(isOn)
		}
	}
}

// MARK: - Claude

/// The Anthropic API key and, in Settings, Model for Stories and Model for Articles.
private struct StorySummaryClaudeSection: View {

	@Bindable var model: StorySummaryChoiceModel
	let showsModels: Bool

	var body: some View {
		Section {
			apiKeyField
			if showsModels {
				StorySummaryModelPicker(title: StorySummaryStrings.storyModelLabel, selection: storyModel)
				StorySummaryModelPicker(title: StorySummaryStrings.articleModelLabel, selection: articleModel)
			}
		} header: {
			Text(verbatim: StorySummaryStrings.claudeSectionTitle)
		} footer: {
			if showsModels {
				Text(verbatim: StorySummaryStrings.modelExplanation)
			}
		}
	}

	private var apiKeyField: some View {
		SecureField(text: $model.apiKey, prompt: Text(verbatim: StorySummaryStrings.apiKeyLabel)) {
			Text(verbatim: StorySummaryStrings.apiKeyLabel)
		}
		.textInputAutocapitalization(.never)
		.autocorrectionDisabled()
		.onSubmit {
			model.saveAPIKey()
		}
	}

	private var storyModel: Binding<SummaryModel> {
		Binding {
			model.storyModel
		} set: { newModel in
			model.chooseStoryModel(newModel)
		}
	}

	private var articleModel: Binding<SummaryModel> {
		Binding {
			model.articleModel
		} set: { newModel in
			model.chooseArticleModel(newModel)
		}
	}
}

/// A menu of the Claude models, with the current one at the trailing edge.
private struct StorySummaryModelPicker: View {

	let title: String
	let selection: Binding<SummaryModel>

	var body: some View {
		Picker(selection: selection) {
			ForEach(SummaryModel.allCases, id: \.self) { summaryModel in
				Text(verbatim: summaryModel.displayName)
					.tag(summaryModel)
			}
		} label: {
			Text(verbatim: title)
		}
		.pickerStyle(.menu)
	}
}

// MARK: - Reading Limits

/// Sources per Story, Text per Source, Article Length and Reset to Defaults.
private struct StorySummaryReadingLimitsSection: View {

	let model: StorySummaryChoiceModel

	var body: some View {
		Section {
			sourcesPerStoryRow
			StorySummaryLengthPicker(title: StorySummaryStrings.textPerSourceLabel, options: textPerSourceOptions, selection: textPerSource)
			StorySummaryLengthPicker(title: StorySummaryStrings.articleLengthLabel, options: articleLengthOptions, selection: articleLength)
			resetButton
		} header: {
			Text(verbatim: StorySummaryStrings.readingLimitsTitle)
		} footer: {
			Text(verbatim: StorySummaryStrings.readingLimitsFooter(for: model.choice) ?? "")
		}
	}

	private var sourcesPerStoryRow: some View {
		Stepper(value: sourcesPerStory, in: SummaryReadingLimits.sourcesPerStoryRange) {
			HStack {
				Text(verbatim: StorySummaryStrings.sourcesPerStoryLabel)
				Spacer()
				Text(verbatim: sourcesPerStoryText)
					.monospacedDigit()
			}
		}
		.accessibilityValue(Text(verbatim: sourcesPerStoryText))
	}

	private var resetButton: some View {
		Button {
			model.resetReadingLimits()
		} label: {
			Text(verbatim: StorySummaryStrings.resetToDefaultsTitle)
		}
		.disabled(!model.canResetReadingLimits)
	}

	private var sourcesPerStoryText: String {
		model.readingLimits.sourcesPerStory.formatted()
	}

	private var textPerSourceOptions: [StorySummaryLengthOption] {
		SummaryReadingLimits.textPerSourceOptions.map { characters in
			StorySummaryLengthOption(characters: characters, title: StorySummaryStrings.textPerSourceOptionTitle(characters))
		}
	}

	private var articleLengthOptions: [StorySummaryLengthOption] {
		SummaryReadingLimits.articleLengthOptions.map { characters in
			StorySummaryLengthOption(characters: characters, title: StorySummaryStrings.articleLengthOptionTitle(characters))
		}
	}

	private var sourcesPerStory: Binding<Int> {
		Binding {
			model.readingLimits.sourcesPerStory
		} set: { count in
			model.setSourcesPerStory(count)
		}
	}

	private var textPerSource: Binding<Int> {
		Binding {
			model.readingLimits.textPerSource
		} set: { characters in
			model.setTextPerSource(characters)
		}
	}

	private var articleLength: Binding<Int> {
		Binding {
			model.readingLimits.articleLength
		} set: { characters in
			model.setArticleLength(characters)
		}
	}
}

/// An item of a Reading Limits menu: a length in characters, named in words.
private struct StorySummaryLengthOption: Hashable {
	let characters: Int
	let title: String
}

private struct StorySummaryLengthPicker: View {

	let title: String
	let options: [StorySummaryLengthOption]
	let selection: Binding<Int>

	var body: some View {
		Picker(selection: selection) {
			ForEach(options, id: \.characters) { option in
				Text(verbatim: option.title)
					.tag(option.characters)
			}
		} label: {
			Text(verbatim: title)
		}
		.pickerStyle(.menu)
	}
}

extension View {

	/// Tells the user when the Anthropic API key could not be stored.
	func storySummaryAPIKeyAlert(_ model: StorySummaryChoiceModel) -> some View {
		let isPresented = Binding {
			model.apiKeyErrorMessage != nil
		} set: { isPresented in
			if !isPresented {
				model.apiKeyErrorMessage = nil
			}
		}
		return alert(Text("Could Not Save the API Key", comment: "Stories settings: title of the alert shown when the Anthropic API key cannot be saved"), isPresented: isPresented) {
			Button {
				model.apiKeyErrorMessage = nil
			} label: {
				Text("OK", comment: "OK button")
			}
		} message: {
			Text(verbatim: model.apiKeyErrorMessage ?? "")
		}
	}
}
