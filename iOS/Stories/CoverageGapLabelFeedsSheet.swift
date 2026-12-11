//
//  CoverageGapLabelFeedsSheet.swift
//  Wireloom
//
//  Label Feeds… from Coverage Gaps (Technotes/CoverageGapsDesign.md 4.3):
//  the shared Feed Lean Labels list in a sheet with Done, showing only the
//  feeds with no label while there are any.
//

import SwiftUI

struct CoverageGapLabelFeedsSheet: View {

	let showsOnlyUnlabelled: Bool

	@Environment(\.dismiss) private var dismiss

	var body: some View {
		NavigationStack {
			FeedLeanLabelsView(showsOnlyUnlabelled: showsOnlyUnlabelled)
				.toolbar {
					ToolbarItem(placement: .confirmationAction) {
						Button {
							dismiss()
						} label: {
							Text("Done", comment: "Done")
						}
					}
				}
		}
		.settingsAccentTint()
	}
}
