//
//  AISummariesSettingsView.swift
//  Wireloom
//
//  The AI Summaries screen in Settings: how summaries are written, the
//  automatic start, the Claude key and models, Use Reader View Text and
//  the Reading Limits (see StorySummaryChoiceSections.swift). Settings
//  opens on it from the AI Summary panel.
//

import SwiftUI

struct AISummariesSettingsView: View {

	@State private var summaryChoiceModel = StorySummaryChoiceModel()

	var body: some View {
		List {
			StorySummaryChoiceSections(model: summaryChoiceModel)
		}
		.settingsAccentTint()
		.onAppear {
			summaryChoiceModel.update()
		}
		.onDisappear {
			summaryChoiceModel.saveAPIKey()
		}
		.storySummaryAPIKeyAlert(summaryChoiceModel)
		.navigationTitle(Text(verbatim: StorySummaryStrings.sectionTitle))
	}
}
