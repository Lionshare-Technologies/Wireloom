//
//  StorySettings.swift
//  Wireloom
//
//  The story settings the user can change: how long a story stays open to
//  new articles, which coverage gaps are listed (Coverage Gap Sensitivity),
//  and whether gaps that have closed stay listed for a day (Include Closed
//  Gaps). Technotes/CoverageGapsDesign.md section 11.
//

import Foundation
import StoryKit

/// How far apart in time two articles can be and still be grouped into one
/// story. The raw value is the number of hours.
enum StoryClusteringWindow: Int, CaseIterable, Sendable, Hashable {
	case oneDay = 24
	case twoDays = 48
	case threeDays = 72
	case fiveDays = 120
	case oneWeek = 168

	static let standard = StoryClusteringWindow.threeDays

	var timeInterval: TimeInterval {
		TimeInterval(rawValue) * 60.0 * 60.0
	}

	var name: String {
		switch self {
		case .oneDay:
			NSLocalizedString("1 day", comment: "Story grouping window")
		case .twoDays:
			NSLocalizedString("2 days", comment: "Story grouping window")
		case .threeDays:
			NSLocalizedString("3 days", comment: "Story grouping window")
		case .fiveDays:
			NSLocalizedString("5 days", comment: "Story grouping window")
		case .oneWeek:
			NSLocalizedString("1 week", comment: "Story grouping window")
		}
	}
}

/// Which coverage gaps are listed: Low lists Strong gaps, Standard Clear
/// and Strong, High also Slight (design 3.2). The thresholds are fixed.
enum CoverageGapSensitivity: String, CaseIterable, Sendable, Hashable {
	case low
	case standard
	case high

	/// The weakest strength listed at this sensitivity.
	var minimumListedStrength: CoverageGapStrength {
		switch self {
		case .low:
			.strong
		case .standard:
			.clear
		case .high:
			.slight
		}
	}

	var name: String {
		switch self {
		case .low:
			NSLocalizedString("Low", comment: "Coverage gap sensitivity")
		case .standard:
			NSLocalizedString("Standard", comment: "Coverage gap sensitivity")
		case .high:
			NSLocalizedString("High", comment: "Coverage gap sensitivity")
		}
	}

	/// One sentence that says what the setting does (design 11).
	var explanation: String {
		CoverageGapStrings.sensitivityExplanation(for: self)
	}
}

@MainActor enum StorySettings {

	private static let clusteringWindowKey = "storyClusteringWindowHours"
	private static let coverageGapSensitivityKey = "coverageGapSensitivity"
	private static let includesClosedCoverageGapsKey = "coverageGapsIncludeClosed"

	/// Changing it regroups recent articles with the new window.
	static var clusteringWindow: StoryClusteringWindow {
		get {
			StoryClusteringWindow(rawValue: UserDefaults.standard.integer(forKey: clusteringWindowKey)) ?? .standard
		}
		set {
			guard newValue != clusteringWindow else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: clusteringWindowKey)
			StoryCoordinator.shared.clusteringWindowDidChange()
		}
	}

	static var coverageGapSensitivity: CoverageGapSensitivity {
		get {
			UserDefaults.standard.string(forKey: coverageGapSensitivityKey).flatMap(CoverageGapSensitivity.init(rawValue:)) ?? .standard
		}
		set {
			guard newValue != coverageGapSensitivity else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: coverageGapSensitivityKey)
			StoryCoordinator.shared.coverageGapSettingsDidChange()
		}
	}

	/// Include Closed Gaps: whether a gap that has closed stays listed, marked
	/// "later", for a day after it closed. On by default.
	static var includesClosedCoverageGaps: Bool {
		get {
			guard UserDefaults.standard.object(forKey: includesClosedCoverageGapsKey) != nil else {
				return true
			}
			return UserDefaults.standard.bool(forKey: includesClosedCoverageGapsKey)
		}
		set {
			guard newValue != includesClosedCoverageGaps else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: includesClosedCoverageGapsKey)
			StoryCoordinator.shared.coverageGapSettingsDidChange()
		}
	}

	/// The coverage gap rule under the current settings: the sensitivity's
	/// strengths, Include Closed Gaps, and the grouping window as the
	/// observation window.
	static var coverageGapConfiguration: CoverageGapConfiguration {
		var configuration = CoverageGapConfiguration.standard
		configuration.minimumListedStrength = coverageGapSensitivity.minimumListedStrength
		configuration.includesClosedGaps = includesClosedCoverageGaps
		configuration.observationWindow = clusteringWindow.timeInterval
		return configuration
	}
}
