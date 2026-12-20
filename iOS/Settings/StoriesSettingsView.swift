//
//  StoriesSettingsView.swift
//  Wireloom
//
//  The Stories screen in Settings: how long a story stays open to new
//  articles. Coverage gaps, topics and AI summaries have their own screens
//  (CoverageGapsSettingsView.swift, AISummariesSettingsView.swift).
//

import SwiftUI

struct StoriesSettingsView: View {

	@State private var clusteringWindow = StorySettings.clusteringWindow

	var body: some View {
		List {
			clusteringWindowSection
		}
		.settingsAccentTint()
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

	var clusteringWindowBinding: Binding<StoryClusteringWindow> {
		Binding {
			clusteringWindow
		} set: { newValue in
			clusteringWindow = newValue
			StorySettings.clusteringWindow = newValue
		}
	}
}
