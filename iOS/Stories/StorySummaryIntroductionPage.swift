//
//  StorySummaryIntroductionPage.swift
//  Wireloom
//
//  The introduction's AI Summaries page on iPhone and iPad
//  (Technotes/Wireloom11Design.md 1, page 2): the header, one card for each
//  choice this build offers, the API key field under Claude's card while
//  Claude is chosen, and where the same settings can be changed later. The
//  two models and the Reading Limits keep their defaults here. A choice
//  tapped is stored at once; `done` (Continue) stores the typed key and
//  confirms the choice showing (`StoryIntroductionScreen.applyPendingChoice`).
//

import UIKit
import SwiftUI
import StorySummarizer

struct StorySummaryIntroductionPage: View {

	@Bindable var model: StorySummaryChoiceModel
	/// True when another page follows: the button reads Continue, not Done.
	var continues = false
	let done: () -> Void

	@Environment(\.accessibilityReduceMotion) private var reduceMotion

	var body: some View {
		StoryIntroductionPageLayout {
			VStack(spacing: 0.0) {
				StoryIntroductionPageHeader(symbolName: "sparkles", title: StorySummaryStrings.introductionTitle, text: StorySummaryStrings.introductionText)
				cards
				settingsNote
			}
		} buttons: {
			StoryIntroductionPrimaryButton(title: buttonTitle, action: done)
		}
		.onAppear {
			model.update()
		}
		.onDisappear {
			// Back to the page before, or the Welcome Tour swiped away: a typed
			// key is kept. The choice is confirmed only by Continue (`done`).
			model.saveAPIKey()
		}
		.onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
			// The app may be ended in the background: a typed key is kept.
			model.saveAPIKey()
		}
		.storySummaryAPIKeyAlert(model)
	}
}

private extension StorySummaryIntroductionPage {

	static let cardSpacing: CGFloat = 10.0
	static let noteTopPadding: CGFloat = 8.0

	var buttonTitle: String {
		if continues {
			return NSLocalizedString("Continue", comment: "Introduction: button that goes on to the next screen")
		}
		return NSLocalizedString("Done", comment: "Done")
	}

	var cards: some View {
		VStack(spacing: StorySummaryIntroductionPage.cardSpacing) {
			ForEach(model.choices, id: \.self) { option in
				StorySummaryChoiceCard(model: model, option: option) {
					choose(option)
				}
				if option == .claude && model.showsClaudeSettings {
					StorySummaryAPIKeyCard(model: model)
						.transition(.opacity)
				}
			}
		}
	}

	var settingsNote: some View {
		Text(verbatim: StorySummaryStrings.introductionSettingsNote)
			.font(.footnote)
			.foregroundStyle(.secondary)
			.multilineTextAlignment(.center)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity)
			.padding(.top, StorySummaryIntroductionPage.cardSpacing + StorySummaryIntroductionPage.noteTopPadding)
	}

	func choose(_ option: SummaryProviderChoice) {
		guard !reduceMotion else {
			model.choose(option)
			return
		}
		withAnimation {
			model.choose(option)
		}
	}
}

// MARK: - Cards

/// What the page's cards share: the shape, the padding and the fill.
private enum StorySummaryCardMetrics {

	static let cornerRadius: CGFloat = 20.0
	static let verticalPadding: CGFloat = 14.0
	static let horizontalPadding: CGFloat = 16.0
	static let circleSize: CGFloat = 26.0
	static let circleSpacing: CGFloat = 12.0
	static let selectedLineWidth: CGFloat = 2.0
	static let selectedFillOpacity: Double = 0.11
	static let subtitleSize: CGFloat = 14.0

	static var shape: RoundedRectangle {
		RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
	}
}

/// A choice: its name and subtitle, and a circle that is a filled check when
/// the choice is selected. The selected card has an accent outline and tint.
/// A choice that cannot be used is dimmed, with the reason as its subtitle.
private struct StorySummaryChoiceCard: View {

	let model: StorySummaryChoiceModel
	let option: SummaryProviderChoice
	let choose: () -> Void

	@ScaledMetric(relativeTo: .subheadline) private var subtitleSize: CGFloat = StorySummaryCardMetrics.subtitleSize

	var body: some View {
		Button(action: choose) {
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
		HStack(alignment: .center, spacing: StorySummaryCardMetrics.circleSpacing) {
			texts
				.frame(maxWidth: .infinity, alignment: .leading)
			circle
		}
		.padding(.vertical, StorySummaryCardMetrics.verticalPadding)
		.padding(.horizontal, StorySummaryCardMetrics.horizontalPadding)
		.background(StorySummaryCardMetrics.shape.fill(fill))
		.overlay {
			if isSelected {
				StorySummaryCardMetrics.shape
					.strokeBorder(SummaryPanelColors.accent, lineWidth: StorySummaryCardMetrics.selectedLineWidth)
			}
		}
		.contentShape(StorySummaryCardMetrics.shape)
	}

	private var texts: some View {
		VStack(alignment: .leading, spacing: 2.0) {
			Text(verbatim: StorySummaryStrings.name(for: option))
				.font(.body.weight(.semibold))
				.foregroundStyle(canChoose ? Color.primary : Color.secondary)
			Text(verbatim: subtitle)
				.font(.system(size: subtitleSize))
				.foregroundStyle(Color.secondary)
		}
		.multilineTextAlignment(.leading)
		.fixedSize(horizontal: false, vertical: true)
	}

	private var circle: some View {
		Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
			.resizable()
			.scaledToFit()
			.frame(width: StorySummaryCardMetrics.circleSize, height: StorySummaryCardMetrics.circleSize)
			.foregroundStyle(isSelected ? SummaryPanelColors.accent : Color(uiColor: UIColor.tertiaryLabel))
			.accessibilityHidden(true)
	}

	private var fill: Color {
		if isSelected {
			return SummaryPanelColors.accent.opacity(StorySummaryCardMetrics.selectedFillOpacity)
		}
		return SummaryPanelColors.cardFill
	}
}

/// The Anthropic API key, in a field shaped like the cards, with what
/// choosing Claude means under it.
private struct StorySummaryAPIKeyCard: View {

	@Bindable var model: StorySummaryChoiceModel

	var body: some View {
		VStack(alignment: .leading, spacing: 8.0) {
			field
			Text(verbatim: StorySummaryStrings.explanation(for: .claude))
				.font(.footnote)
				.foregroundStyle(.secondary)
				.fixedSize(horizontal: false, vertical: true)
				.padding(.horizontal, 4.0)
		}
	}

	private var field: some View {
		SecureField(text: $model.apiKey, prompt: Text(verbatim: StorySummaryStrings.apiKeyLabel)) {
			Text(verbatim: StorySummaryStrings.apiKeyLabel)
		}
		.textInputAutocapitalization(.never)
		.autocorrectionDisabled()
		.submitLabel(.done)
		.onSubmit {
			model.saveAPIKey()
		}
		.padding(.vertical, StorySummaryCardMetrics.verticalPadding)
		.padding(.horizontal, StorySummaryCardMetrics.horizontalPadding)
		.background(StorySummaryCardMetrics.shape.fill(SummaryPanelColors.cardFill))
	}
}
