//
//  StoriesSettingsView.swift
//  Wireloom
//
//  The Stories screen in Settings: how long a story stays open to new
//  articles, how readily coverage gaps are flagged, the list of every
//  feed's lean label, and the AI summary settings (how summaries are
//  written, the automatic start, the Claude key and models, and the Reading
//  Limits; see StorySummaryChoiceSections.swift).
//

import SwiftUI

struct StoriesSettingsView: View {

	@State private var clusteringWindow = StorySettings.clusteringWindow
	@State private var sensitivity = StorySettings.coverageGapSensitivity
	@State private var includesClosedGaps = StorySettings.includesClosedCoverageGaps
	@State private var summaryChoiceModel = StorySummaryChoiceModel()
	@State private var isShowingIntroduction = false

	var body: some View {
		List {
			clusteringWindowSection
			sensitivitySection
			leanLabelsSection
			StorySummaryChoiceSections(model: summaryChoiceModel)
			introductionSection
		}
		.settingsAccentTint()
		.onAppear {
			summaryChoiceModel.update()
		}
		.onDisappear {
			summaryChoiceModel.saveAPIKey()
		}
		.storySummaryAPIKeyAlert(summaryChoiceModel)
		.navigationTitle(Text("Stories", comment: "Stories smart feed title"))
	}
}

private extension StoriesSettingsView {

	var clusteringWindowSection: some View {
		Section {
			Picker(selection: clusteringWindowBinding) {
				ForEach(StoryClusteringWindow.allCases, id: \.self) { window in
					Text(verbatim: window.name).tag(window)
				}
			} label: {
				Text("Group Articles Published Within", comment: "Stories settings: label of the story grouping window picker")
			}
		} footer: {
			Text("Articles about the same event become one story when they are published within this time of each other.", comment: "Stories preferences: explains the story grouping window")
		}
	}

	var sensitivitySection: some View {
		Section {
			Picker(selection: sensitivityBinding) {
				ForEach(CoverageGapSensitivity.allCases, id: \.self) { option in
					Text(verbatim: option.name).tag(option)
				}
			} label: {
				Text("Coverage Gap Sensitivity", comment: "Stories settings: label of the coverage gap sensitivity picker")
			}
			Toggle(isOn: includesClosedGapsBinding) {
				Text(verbatim: CoverageGapStrings.includeClosedGapsTitle)
			}
		} footer: {
			VStack(alignment: .leading, spacing: 8.0) {
				Text(verbatim: sensitivity.explanation)
				Text(verbatim: CoverageGapStrings.includeClosedGapsExplanation)
			}
		}
	}

	var leanLabelsSection: some View {
		Section {
			NavigationLink {
				FeedLeanLabelsView()
					.settingsAccentTint()
			} label: {
				Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
			}
		} footer: {
			Text("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button")
		}
	}

	/// Opens the introduction that was shown at first launch.
	var introductionSection: some View {
		Section {
			Button {
				isShowingIntroduction = true
			} label: {
				Text("How Stories Work", comment: "Stories settings: button that shows the introduction again")
			}
			.sheet(isPresented: $isShowingIntroduction) {
				StoryIntroductionScreen(pages: StoryIntroduction.allPages)
					// A tall sheet on iPad, as at first launch. On iPhone it is the usual sheet.
					.presentationSizing(.page)
			}
		}
	}

	var clusteringWindowBinding: Binding<StoryClusteringWindow> {
		Binding {
			clusteringWindow
		} set: { newValue in
			clusteringWindow = newValue
			StorySettings.clusteringWindow = newValue
		}
	}

	var includesClosedGapsBinding: Binding<Bool> {
		Binding {
			includesClosedGaps
		} set: { newValue in
			includesClosedGaps = newValue
			StorySettings.includesClosedCoverageGaps = newValue
		}
	}

	var sensitivityBinding: Binding<CoverageGapSensitivity> {
		Binding {
			sensitivity
		} set: { newValue in
			sensitivity = newValue
			StorySettings.coverageGapSensitivity = newValue
		}
	}
}
