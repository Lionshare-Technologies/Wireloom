//
//  StoryCoverageProvider.swift
//  Wireloom
//
//  Coverage summaries for the timeline and the article view, cached per
//  story so a timeline can ask for every row without recomputing.
//

import Foundation
import Articles
import StoryKit

@MainActor final class StoryCoverageProvider {

	static let shared = StoryCoverageProvider()

	private var summariesByStoryID = [String: CoverageSummary]()
	private var cachedRevision = -1

	/// The coverage to show on an article's timeline row: nil unless the
	/// article's story has two or more sources.
	func timelineSummary(for article: Article) -> CoverageSummary? {
		guard let story = StoryCoordinator.shared.story(for: article), story.sourceCount > 1 else {
			return nil
		}
		return summary(for: story)
	}

	func summary(for story: Story) -> CoverageSummary {
		let coordinator = StoryCoordinator.shared
		if cachedRevision != coordinator.revision {
			summariesByStoryID.removeAll(keepingCapacity: true)
			cachedRevision = coordinator.revision
		}
		if let cachedSummary = summariesByStoryID[story.id] {
			return cachedSummary
		}
		let coverage = coordinator.coverage(for: story)
		// Gaps appear only while Coverage Gaps is unlocked (design 4.1).
		let assessment: CoverageGapAssessment? = coordinator.coverageGap(for: story) == nil ? nil : coordinator.assessment(for: story)
		let labels = coordinator.leanLabels
		let storySummary = CoverageSummary(distribution: coverage, assessment: assessment) { sourceID in
			guard let label = labels[sourceID], label.axisID == LeanScalePosition.axisID else {
				return nil
			}
			return LeanScalePosition(positionID: label.positionID)
		}
		summariesByStoryID[story.id] = storySummary
		return storySummary
	}
}
