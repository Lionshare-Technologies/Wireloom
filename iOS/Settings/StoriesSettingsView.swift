//
//  StoriesSettingsView.swift
//  Wireloom
//
//  The Stories screen in Settings: how long a story stays open to new
//  articles, and which new stories the tab's dot shows
//  (Technotes/Wireloom12Design.md, section 4). Coverage gaps, topics and AI summaries have their own screens
//  (CoverageGapsSettingsView.swift, AISummariesSettingsView.swift).
//

import SwiftUI
import StoryKit

struct StoriesSettingsView: View {

	@State private var clusteringWindow = StorySettings.clusteringWindow
	@State private var storyDotScope = StorySettings.storyDotScope

	var body: some View {
		List {
			clusteringWindowSection
			storyDotScopeSection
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

	/// Which new stories light the dot of the Stories and Coverage Gaps tabs.
	var storyDotScopeSection: some View {
		Section {
			ForEach(StoryDotScope.allCases, id: \.self) { scope in
				SettingsChoiceRow(title: Self.name(of: scope), isSelected: scope == storyDotScope) {
					storyDotScope = scope
					StorySettings.storyDotScope = scope
				}
			}
		} header: {
			Text("The tab’s dot shows new stories in", comment: "Stories settings: header of the choice of which new stories make the Stories and Coverage Gaps tabs show a dot")
		} footer: {
			Text("The dot appears when stories have arrived since you were last at the top of the list. Coverage Gaps uses the same choice.", comment: "Stories settings: explains the dot on the Stories and Coverage Gaps tabs")
		}
	}

	static func name(of scope: StoryDotScope) -> String {
		switch scope {
		case .currentFilter:
			NSLocalizedString("The Current Filter", comment: "Stories settings: the tab’s dot shows only new stories that pass the list’s filter")
		case .followedTopics:
			NSLocalizedString("Followed Topics", comment: "Stories settings: the tab’s dot shows only new stories in topics the reader follows")
		case .allStories:
			NSLocalizedString("All Stories", comment: "Stories settings: the tab’s dot shows every new story")
		}
	}
}
