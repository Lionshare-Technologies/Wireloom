//
//  StorySummaryIntroductionSheet.swift
//  Wireloom
//
//  The introduction's screen for AI summaries on Mac (design 10.6): a
//  sheet that lists the choices this build offers with their subtitles,
//  what the selected one means, and the API key field when Claude is
//  chosen. The two Claude models and the Reading Limits keep their
//  defaults here; they are in Settings > Stories. The sheet follows the
//  introduction's first sheet, and is shown once by itself to people who
//  saw the introduction before it had this screen. See
//  StoryIntroductionSheet.swift for how it is presented.
//

import SwiftUI
import StorySummarizer

struct StorySummaryIntroductionSheetView: View {

	@Bindable var model: StorySummaryChoiceModel
	let done: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: StorySummaryStrings.introductionTitle)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				Text(verbatim: StorySummaryStrings.introductionText)
					.fixedSize(horizontal: false, vertical: true)
				choiceList
				chosenDetails
				Text(verbatim: StorySummaryStrings.introductionSettingsNote)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
			.padding(20.0)
			Divider()
			HStack {
				Spacer()
				Button {
					finish()
				} label: {
					Text("Done", comment: "Done")
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 480.0)
		.onExitCommand {
			finish()
		}
		.alert(Text("Could Not Save the API Key", comment: "Stories settings: title of the alert shown when the Anthropic API key cannot be saved"), isPresented: apiKeyErrorBinding) {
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

private extension StorySummaryIntroductionSheetView {

	/// The choices, each with its subtitle. A choice that cannot be used is
	/// dimmed, with the reason as its subtitle; the model also refuses it.
	var choiceList: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			ForEach(model.choices, id: \.self) { option in
				StorySummaryIntroductionChoiceRow(model: model, option: option)
			}
		}
	}

	/// What goes with each choice. All of them are laid out, and only the
	/// chosen one shows, so the sheet keeps one size whatever is chosen.
	var chosenDetails: some View {
		ZStack(alignment: .topLeading) {
			ForEach(model.choices, id: \.self) { option in
				let isChosen = option == model.choice
				details(for: option)
					.opacity(isChosen ? 1.0 : 0.0)
					.disabled(!isChosen)
					.allowsHitTesting(isChosen)
					.accessibilityHidden(!isChosen)
			}
		}
	}

	@ViewBuilder func details(for option: SummaryProviderChoice) -> some View {
		switch option {
		case .local, .privateCloudCompute, .disabled:
			explanation(StorySummaryStrings.explanation(for: option))
		case .claude:
			VStack(alignment: .leading, spacing: 12.0) {
				explanation(StorySummaryStrings.explanation(for: option))
				Form {
					SecureField(text: $model.apiKey, prompt: Text(verbatim: StorySummaryStrings.macAPIKeyPlaceholder)) {
						Text(verbatim: StorySummaryStrings.macAPIKeyLabel)
					}
					.onSubmit {
						model.saveAPIKey()
					}
				}
			}
		}
	}

	func explanation(_ text: String) -> some View {
		Text(verbatim: text)
			.font(.callout)
			.foregroundStyle(.secondary)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	var apiKeyErrorBinding: Binding<Bool> {
		Binding {
			model.apiKeyErrorMessage != nil
		} set: { isPresented in
			if !isPresented {
				model.apiKeyErrorMessage = nil
			}
		}
	}

	/// Stores the key, if one was typed, and the choice, then closes the
	/// sheet. The sheet stays open when the key could not be stored. No key
	/// is needed to finish.
	func finish() {
		model.saveAPIKey()
		guard model.apiKeyErrorMessage == nil else {
			return
		}
		model.confirmChoice()
		done()
	}
}

/// One choice: a radio mark, its name, and its subtitle under the name.
private struct StorySummaryIntroductionChoiceRow: View {

	let model: StorySummaryChoiceModel
	let option: SummaryProviderChoice

	var body: some View {
		Button {
			model.choose(option)
		} label: {
			label
		}
		.buttonStyle(.plain)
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
		HStack(alignment: .firstTextBaseline, spacing: 8.0) {
			Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
				.foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
				.accessibilityHidden(true)
			VStack(alignment: .leading, spacing: 1.0) {
				Text(verbatim: StorySummaryStrings.name(for: option))
					.foregroundStyle(canChoose ? Color.primary : Color.secondary)
				Text(verbatim: subtitle)
					.font(.callout)
					.foregroundStyle(.secondary)
			}
		}
		.contentShape(Rectangle())
	}
}
