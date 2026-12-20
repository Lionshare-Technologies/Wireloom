//
//  CoverageGapsSettingsView.swift
//  Wireloom
//
//  The Coverage Gaps screen in Settings: how readily coverage gaps are
//  flagged, whether closed gaps stay listed, and the list of every feed's
//  lean label. Settings opens on it from the Coverage Gap panel.
//

import SwiftUI

struct CoverageGapsSettingsView: View {

	@State private var sensitivity = StorySettings.coverageGapSensitivity
	@State private var includesClosedGaps = StorySettings.includesClosedCoverageGaps

	var body: some View {
		List {
			sensitivitySection
			leanLabelsSection
		}
		.settingsAccentTint()
		.navigationTitle(Text("Coverage Gaps", comment: "Settings row and screen with the Coverage Gaps settings"))
	}
}

private extension CoverageGapsSettingsView {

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
