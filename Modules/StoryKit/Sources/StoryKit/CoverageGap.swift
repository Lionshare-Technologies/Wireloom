//
//  CoverageGap.swift
//  StoryKit
//
//  The coverage gap rule (Technotes/CoverageGapsDesign.md section 3): for
//  each side, Left, Center and Right, compare how many of the user's active
//  labelled sources on that side covered a story with how the other two
//  sides' sources did.
//

import Foundation

/// How strong a coverage gap is. Sensitivity chooses which strengths are listed.
public enum CoverageGapStrength: Int, Sendable, Hashable, Codable, CaseIterable, Comparable {
	case slight = 1
	case clear = 2
	case strong = 3

	public static func < (lhs: CoverageGapStrength, rhs: CoverageGapStrength) -> Bool {
		lhs.rawValue < rhs.rawValue
	}

	/// The largest p-value that reaches this strength (design 3.2).
	public var maximumPValue: Double {
		switch self {
		case .strong:
			0.05
		case .clear:
			0.15
		case .slight:
			0.30
		}
	}

	/// The strongest strength `pValue` reaches, or nil above 0.30. The
	/// effect-size guard is checked separately.
	public static func strength(forPValue pValue: Double) -> CoverageGapStrength? {
		let strongestFirst: [CoverageGapStrength] = [.strong, .clear, .slight]
		for candidate in strongestFirst where pValue <= candidate.maximumPValue + pValueTolerance {
			return candidate
		}
		return nil
	}

	/// Absorbs rounding in the sum of the tail's terms at a boundary.
	static let pValueTolerance = 1e-12
}

/// The parameters of the coverage gap rule. The thresholds are fixed in
/// code (design decision 4); `minimumListedStrength` follows the Coverage
/// Gap Sensitivity setting, `includesClosedGaps` the Include Closed Gaps
/// setting, and `observationWindow` the story grouping window.
public struct CoverageGapConfiguration: Sendable, Hashable {

	/// A story is judged only when at least this many labelled sources cover it.
	public var minimumLabelledCoverage: Int
	/// A side is tested only when it, and the other two sides together, have
	/// at least this many active labelled sources.
	public var minimumSourcesOnSide: Int
	/// A story is judged only from this long after its first article.
	public var holdInterval: TimeInterval
	/// A gap that has closed is kept this long after it closed.
	public var closedGapRetention: TimeInterval
	/// A source is active when it published from this long before the
	/// story's first article through the end of the observation window.
	public var activityLeadInterval: TimeInterval
	/// The observation window runs from the story's first article for this
	/// long, or until now if that is earlier.
	public var observationWindow: TimeInterval
	/// The effect-size guard: a side's rate must be at most this fraction of
	/// the other sides' combined rate.
	public var maximumRateRatio: Double
	/// The weakest strength that is listed.
	public var minimumListedStrength: CoverageGapStrength
	/// Whether gaps that closed within `closedGapRetention` are kept.
	public var includesClosedGaps: Bool

	public init(minimumLabelledCoverage: Int = 3, minimumSourcesOnSide: Int = 2, holdInterval: TimeInterval = 12 * 60 * 60, closedGapRetention: TimeInterval = 24 * 60 * 60, activityLeadInterval: TimeInterval = 24 * 60 * 60, observationWindow: TimeInterval = 72 * 60 * 60, maximumRateRatio: Double = 0.5, minimumListedStrength: CoverageGapStrength = .clear, includesClosedGaps: Bool = true) {
		self.minimumLabelledCoverage = minimumLabelledCoverage
		self.minimumSourcesOnSide = minimumSourcesOnSide
		self.holdInterval = holdInterval
		self.closedGapRetention = closedGapRetention
		self.activityLeadInterval = activityLeadInterval
		self.observationWindow = observationWindow
		self.maximumRateRatio = maximumRateRatio
		self.minimumListedStrength = minimumListedStrength
		self.includesClosedGaps = includesClosedGaps
	}

	/// Standard sensitivity: Clear and Strong gaps are listed.
	public static let standard = CoverageGapConfiguration()

	/// The strengths that are listed, weakest first.
	public var listedStrengths: [CoverageGapStrength] {
		CoverageGapStrength.allCases.filter { $0 >= minimumListedStrength }
	}
}

/// The test of one side against the other two sides combined, from counts.
public struct CoverageSideTest: Sendable, Hashable {

	public let side: LeanSide
	/// `N_s`: active labelled sources on the side.
	public let activeSourceCount: Int
	/// `k_s`: those that covered the story.
	public let coveringSourceCount: Int
	/// `N − N_s`: active labelled sources on the other two sides.
	public let restActiveSourceCount: Int
	/// `K − k_s`: those that covered the story.
	public let restCoveringSourceCount: Int
	/// Whether the side has enough sources, and so do the others, to be tested.
	public let isTestable: Bool
	/// The one-sided Fisher exact test's p-value. Nil when not testable.
	public let pValue: Double?
	/// Whether the side's rate is at most the guard's fraction of the others' rate.
	public let passesEffectSizeGuard: Bool
	/// `E_s = K × N_s / N`: how many sources on the side would have covered
	/// the story if coverage matched the mix of sources.
	public let expectedCoveringCount: Double

	/// The strength the side reaches, or nil when it is not testable, fails
	/// the guard, or its p-value is above 0.30.
	public var strength: CoverageGapStrength? {
		guard isTestable, passesEffectSizeGuard, let pValue else {
			return nil
		}
		return CoverageGapStrength.strength(forPValue: pValue)
	}

	/// The expected count rounded for display ("about 2").
	public var roundedExpectedCoveringCount: Int {
		Int(expectedCoveringCount.rounded())
	}

	/// `r_s = k_s / N_s`, or 0 when the side has no active source.
	public var rate: Double {
		activeSourceCount > 0 ? Double(coveringSourceCount) / Double(activeSourceCount) : 0.0
	}

	/// The other two sides' combined rate, or 0 when they have no active source.
	public var restRate: Double {
		restActiveSourceCount > 0 ? Double(restCoveringSourceCount) / Double(restActiveSourceCount) : 0.0
	}
}

/// The rule's verdict on a story's counts, before time is considered.
public enum CoverageGapJudgement: Sendable, Hashable {
	/// Fewer labelled sources covered the story than the rule needs.
	case notJudged(labelledCoveringCount: Int)
	/// No side has enough sources to be tested.
	case noTestableSide
	/// No side reaches a listed strength.
	case noGap
	/// The side with the smallest p-value at a listed strength, and the next
	/// one when a second side also reaches a listed strength.
	case gap(primary: CoverageSideTest, secondary: CoverageSideTest?)
}

/// One side of a story under the rule, with the sources behind the counts.
public struct SideCoverage: Sendable, Hashable {

	public let test: CoverageSideTest
	/// The side's active labelled sources, sorted.
	public let activeSourceIDs: [String]
	/// The side's labelled sources that covered the story in the observation
	/// window, sorted.
	public let coveringSourceIDs: [String]
	/// When the side's first covering source first reported the story.
	public let firstReportDate: Date?
	/// Each covering source's first article in the story, by source ID.
	public let firstReportDatesBySourceID: [String: Date]

	public var side: LeanSide {
		test.side
	}

	public var activeSourceCount: Int {
		test.activeSourceCount
	}

	public var coveringSourceCount: Int {
		test.coveringSourceCount
	}

	/// The side's active labelled sources that have not covered the story, sorted.
	public var notCoveringSourceIDs: [String] {
		let covering = Set(coveringSourceIDs)
		return activeSourceIDs.filter { !covering.contains($0) }
	}

	public var isTestable: Bool {
		test.isTestable
	}

	public var strength: CoverageGapStrength? {
		test.strength
	}
}

/// A story that one side of the user's sources covered much less than the
/// others did.
public struct CoverageGap: Sendable, Hashable {

	/// The side with the smallest p-value. For a closed gap, its counts are
	/// as they are now.
	public let primary: SideCoverage
	/// A second side that also reaches a listed strength. Never set for a
	/// closed gap.
	public let secondary: SideCoverage?
	/// The primary side's strength; for a closed gap, its strength while open.
	public let strength: CoverageGapStrength
	public let secondaryStrength: CoverageGapStrength?
	/// True when the gap was open earlier and the side has since covered the story.
	public let isClosed: Bool
	/// When the gap closed: the article or activity that ended it.
	public let closedAt: Date?

	public init(primary: SideCoverage, secondary: SideCoverage?, strength: CoverageGapStrength, secondaryStrength: CoverageGapStrength?, isClosed: Bool, closedAt: Date?) {
		self.primary = primary
		self.secondary = secondary
		self.strength = strength
		self.secondaryStrength = secondaryStrength
		self.isClosed = isClosed
		self.closedAt = closedAt
	}

	public var side: LeanSide {
		primary.side
	}

	public var secondarySide: LeanSide? {
		secondary?.side
	}

	/// The gap side, as earlier versions named it.
	public var missingSide: LeanSide {
		primary.side
	}
}

/// Everything the rule found about one story at one moment.
public struct CoverageGapAssessment: Sendable, Hashable {

	public enum Outcome: Sendable, Hashable {
		/// An open gap, or one that closed within the retention period.
		case gap(CoverageGap)
		/// The story is younger than the hold; it is judged from `until`.
		case tooEarly(until: Date)
		/// Fewer than the minimum number of labelled sources covered the story.
		case tooFewLabelledSources(labelled: Int, unlabelled: Int)
		/// No side has enough active labelled sources to be tested.
		case noTestableSide
		/// The story is judged and is not a gap.
		case noGap
	}

	public let outcome: Outcome
	/// Left, Center and Right, in that order, as they are now.
	public let sides: [SideCoverage]
	/// Sources with no lean label on the axis that covered the story in the
	/// observation window, sorted. Excluded from the test, but counted.
	public let unlabelledCoveringSourceIDs: [String]
	/// The story's first article.
	public let firstReportDate: Date
	/// The end of the observation window: the earlier of now and the first
	/// article plus the window.
	public let observationEnd: Date
	/// The moment of the assessment.
	public let date: Date

	/// The gap, open or closed, or nil.
	public var gap: CoverageGap? {
		if case .gap(let coverageGap) = outcome {
			return coverageGap
		}
		return nil
	}

	/// The gap when it is open, or nil.
	public var openGap: CoverageGap? {
		guard let gap, !gap.isClosed else {
			return nil
		}
		return gap
	}

	public func coverage(on side: LeanSide) -> SideCoverage? {
		sides.first { $0.side == side }
	}

	/// `K`: labelled sources that covered the story.
	public var labelledCoveringCount: Int {
		sides.reduce(0) { $0 + $1.coveringSourceCount }
	}

	/// `N`: active labelled sources.
	public var activeLabelledCount: Int {
		sides.reduce(0) { $0 + $1.activeSourceCount }
	}

	public var unlabelledCoveringCount: Int {
		unlabelledCoveringSourceIDs.count
	}
}

/// Applies the coverage gap rule.
public struct CoverageGapDetector: Sendable {

	public let configuration: CoverageGapConfiguration

	public init(configuration: CoverageGapConfiguration = .standard) {
		self.configuration = configuration
	}

	// MARK: - Counts

	/// Tests each of Left, Center and Right against the other two combined.
	/// Missing sides count as 0.
	public func sideTests(activeCounts: [LeanSide: Int], coveringCounts: [LeanSide: Int]) -> [CoverageSideTest] {
		var totalActive = 0
		var totalCovering = 0
		for side in LeanSide.allCases {
			totalActive += max(0, activeCounts[side] ?? 0)
			totalCovering += max(0, coveringCounts[side] ?? 0)
		}
		var tests = [CoverageSideTest]()
		for side in LeanSide.allCases {
			let active = max(0, activeCounts[side] ?? 0)
			let covering = min(active, max(0, coveringCounts[side] ?? 0))
			tests.append(sideTest(side: side, active: active, covering: covering, totalActive: totalActive, totalCovering: totalCovering))
		}
		return tests
	}

	/// The verdict on a story's tests, before time is considered.
	public func judgement(for tests: [CoverageSideTest]) -> CoverageGapJudgement {
		let labelledCovering = tests.reduce(0) { $0 + $1.coveringSourceCount }
		guard labelledCovering >= configuration.minimumLabelledCoverage else {
			return .notJudged(labelledCoveringCount: labelledCovering)
		}
		guard tests.contains(where: \.isTestable) else {
			return .noTestableSide
		}
		let listed = tests.filter { test in
			guard let strength = test.strength else {
				return false
			}
			return strength >= configuration.minimumListedStrength
		}
		let ordered = listed.sorted(by: Self.isMoreSignificant)
		guard let primary = ordered.first else {
			return .noGap
		}
		let secondary: CoverageSideTest? = ordered.count > 1 ? ordered[1] : nil
		return .gap(primary: primary, secondary: secondary)
	}

	/// The verdict on counts alone, as `judgement(for:)` gives it.
	public func judgement(activeCounts: [LeanSide: Int], coveringCounts: [LeanSide: Int]) -> CoverageGapJudgement {
		judgement(for: sideTests(activeCounts: activeCounts, coveringCounts: coveringCounts))
	}

	// MARK: - Stories

	/// Assesses `story` at `now`.
	///
	/// - Parameters:
	///   - labels: Lean labels by source ID, for the sources the user
	///     follows. A source missing from it, or labelled on another axis or
	///     at a position with no side, is unlabelled.
	///   - activity: When each source published.
	public func assess(story: Story, axis: LeanAxis, labels: [String: LeanLabel], activity: SourceActivityIndex, now: Date) -> CoverageGapAssessment {
		let start = story.startDate
		let windowEnd = start.addingTimeInterval(configuration.observationWindow)
		let observationEnd = max(start, min(now, windowEnd))
		let timelines = sourceTimelines(story: story, axis: axis, labels: labels, activity: activity, windowEnd: windowEnd)
		let unlabelled = unlabelledCoveringSourceIDs(story: story, axis: axis, labels: labels, through: observationEnd)
		let currentSides = sideCoverages(timelines, at: observationEnd)
		let tests = currentSides.map(\.test)

		let holdEnd = start.addingTimeInterval(configuration.holdInterval)
		let outcome: CoverageGapAssessment.Outcome
		if now < holdEnd {
			outcome = .tooEarly(until: holdEnd)
		} else {
			switch judgement(for: tests) {
			case .notJudged(let labelledCoveringCount):
				outcome = .tooFewLabelledSources(labelled: labelledCoveringCount, unlabelled: unlabelled.count)
			case .noTestableSide:
				outcome = .noTestableSide
			case .gap(let primary, let secondary):
				outcome = .gap(openGap(primary: primary, secondary: secondary, sides: currentSides))
			case .noGap:
				if configuration.includesClosedGaps, let closed = closedGap(timelines, sides: currentSides, holdEnd: holdEnd, observationEnd: observationEnd, now: now) {
					outcome = .gap(closed)
				} else {
					outcome = .noGap
				}
			}
		}
		return CoverageGapAssessment(outcome: outcome, sides: currentSides, unlabelledCoveringSourceIDs: unlabelled, firstReportDate: start, observationEnd: observationEnd, date: now)
	}
}

// MARK: - Private

private extension CoverageGapDetector {

	/// One labelled source over the story's time span.
	struct SourceTimeline {
		let sourceID: String
		let side: LeanSide
		/// The source's first article from the activity lead-in through the
		/// window's end; nil when it published nothing then.
		let activeFrom: Date?
		/// Its first article in the story inside the window; nil when it did not cover it.
		let coveredFrom: Date?
	}

	static func isMoreSignificant(_ lhs: CoverageSideTest, _ rhs: CoverageSideTest) -> Bool {
		let lhsValue = lhs.pValue ?? 1.0
		let rhsValue = rhs.pValue ?? 1.0
		if lhsValue != rhsValue {
			return lhsValue < rhsValue
		}
		return sideOrder(lhs.side) < sideOrder(rhs.side)
	}

	static func sideOrder(_ side: LeanSide) -> Int {
		LeanSide.allCases.firstIndex(of: side) ?? 0
	}

	func sideTest(side: LeanSide, active: Int, covering: Int, totalActive: Int, totalCovering: Int) -> CoverageSideTest {
		let restActive = totalActive - active
		let restCovering = totalCovering - covering
		let minimum = configuration.minimumSourcesOnSide
		let isTestable = active >= minimum && restActive >= minimum
		var pValue: Double?
		if isTestable {
			pValue = hypergeometricLowerTail(population: totalActive, successes: active, draws: totalCovering, observed: covering)
		}
		// r_s ≤ ratio × (K − k_s) / (N − N_s), multiplied out so that it is exact for whole counts.
		var passesGuard = false
		if active > 0 && restActive > 0 {
			let sideProduct = Double(covering * restActive)
			let restProduct = configuration.maximumRateRatio * Double(restCovering * active)
			passesGuard = sideProduct <= restProduct
		}
		let expected: Double = totalActive > 0 ? Double(totalCovering) * Double(active) / Double(totalActive) : 0.0
		return CoverageSideTest(side: side, activeSourceCount: active, coveringSourceCount: covering, restActiveSourceCount: restActive, restCoveringSourceCount: restCovering, isTestable: isTestable, pValue: pValue, passesEffectSizeGuard: passesGuard, expectedCoveringCount: expected)
	}

	func sourceTimelines(story: Story, axis: LeanAxis, labels: [String: LeanLabel], activity: SourceActivityIndex, windowEnd: Date) -> [SourceTimeline] {
		var coveredFromBySourceID = [String: Date]()
		for member in story.members where member.date <= windowEnd {
			if let existing = coveredFromBySourceID[member.feedID], existing <= member.date {
				continue
			}
			coveredFromBySourceID[member.feedID] = member.date
		}

		let leadStart = story.startDate.addingTimeInterval(-configuration.activityLeadInterval)
		var timelines = [SourceTimeline]()
		for (sourceID, label) in labels {
			guard let labelSide = Self.side(of: label, on: axis) else {
				continue
			}
			let coveredFrom = coveredFromBySourceID[sourceID]
			var activeFrom = activity.firstDate(of: sourceID, onOrAfter: leadStart, onOrBefore: windowEnd)
			// A covering source is active, whatever the index holds.
			if let coveredFrom {
				if let published = activeFrom {
					activeFrom = min(published, coveredFrom)
				} else {
					activeFrom = coveredFrom
				}
			}
			timelines.append(SourceTimeline(sourceID: sourceID, side: labelSide, activeFrom: activeFrom, coveredFrom: coveredFrom))
		}
		return timelines
	}

	func unlabelledCoveringSourceIDs(story: Story, axis: LeanAxis, labels: [String: LeanLabel], through end: Date) -> [String] {
		var sourceIDs = Set<String>()
		for member in story.members where member.date <= end {
			let isLabelled = labels[member.feedID].flatMap { Self.side(of: $0, on: axis) } != nil
			if !isLabelled {
				sourceIDs.insert(member.feedID)
			}
		}
		return sourceIDs.sorted()
	}

	static func side(of label: LeanLabel, on axis: LeanAxis) -> LeanSide? {
		guard label.axisID == axis.id else {
			return nil
		}
		return axis.position(withID: label.positionID)?.side
	}

	/// Each side as it was at `date`: sources active and covering by then.
	func sideCoverages(_ timelines: [SourceTimeline], at date: Date) -> [SideCoverage] {
		var activeIDs = [LeanSide: [String]]()
		var coveringIDs = [LeanSide: [String]]()
		var firstReports = [LeanSide: [String: Date]]()
		for timeline in timelines {
			if let activeFrom = timeline.activeFrom, activeFrom <= date {
				activeIDs[timeline.side, default: []].append(timeline.sourceID)
			}
			if let coveredFrom = timeline.coveredFrom, coveredFrom <= date {
				coveringIDs[timeline.side, default: []].append(timeline.sourceID)
				firstReports[timeline.side, default: [:]][timeline.sourceID] = coveredFrom
			}
		}
		var activeCounts = [LeanSide: Int]()
		var coveringCounts = [LeanSide: Int]()
		for side in LeanSide.allCases {
			activeCounts[side] = activeIDs[side]?.count ?? 0
			coveringCounts[side] = coveringIDs[side]?.count ?? 0
		}
		let tests = sideTests(activeCounts: activeCounts, coveringCounts: coveringCounts)
		return tests.map { test in
			let sideReports = firstReports[test.side] ?? [:]
			let active = (activeIDs[test.side] ?? []).sorted()
			let covering = (coveringIDs[test.side] ?? []).sorted()
			return SideCoverage(test: test, activeSourceIDs: active, coveringSourceIDs: covering, firstReportDate: sideReports.values.min(), firstReportDatesBySourceID: sideReports)
		}
	}

	func openGap(primary: CoverageSideTest, secondary: CoverageSideTest?, sides: [SideCoverage]) -> CoverageGap {
		let primaryCoverage = coverage(on: primary.side, in: sides, fallback: primary)
		var secondaryCoverage: SideCoverage?
		if let secondary {
			secondaryCoverage = coverage(on: secondary.side, in: sides, fallback: secondary)
		}
		let strength: CoverageGapStrength = primary.strength ?? configuration.minimumListedStrength
		return CoverageGap(primary: primaryCoverage, secondary: secondaryCoverage, strength: strength, secondaryStrength: secondary?.strength, isClosed: false, closedAt: nil)
	}

	func coverage(on side: LeanSide, in sides: [SideCoverage], fallback test: CoverageSideTest) -> SideCoverage {
		if let found = sides.first(where: { $0.side == side }) {
			return found
		}
		return SideCoverage(test: test, activeSourceIDs: [], coveringSourceIDs: [], firstReportDate: nil, firstReportDatesBySourceID: [:])
	}

	/// The most recent gap that closed less than `closedGapRetention` ago,
	/// because its side has since covered the story. Worked out from the
	/// members' and sources' dates; nothing is stored.
	func closedGap(_ timelines: [SourceTimeline], sides: [SideCoverage], holdEnd: Date, observationEnd: Date, now: Date) -> CoverageGap? {
		guard observationEnd > holdEnd else {
			return nil
		}
		// The state changes only when a source becomes active or covers the story.
		var eventDates = Set<Date>()
		eventDates.insert(holdEnd)
		for timeline in timelines {
			if let activeFrom = timeline.activeFrom, activeFrom > holdEnd, activeFrom <= observationEnd {
				eventDates.insert(activeFrom)
			}
			if let coveredFrom = timeline.coveredFrom, coveredFrom > holdEnd, coveredFrom <= observationEnd {
				eventDates.insert(coveredFrom)
			}
		}
		let checkpoints = eventDates.sorted()
		guard checkpoints.count > 1 else {
			return nil
		}
		let retentionStart = now.addingTimeInterval(-configuration.closedGapRetention)
		var index = checkpoints.count - 2
		while index >= 0 {
			let closedAt = checkpoints[index + 1]
			guard closedAt > retentionStart else {
				return nil
			}
			let earlierSides = sideCoverages(timelines, at: checkpoints[index])
			if case .gap(let earlierPrimary, _) = judgement(for: earlierSides.map(\.test)) {
				guard let current = sides.first(where: { $0.side == earlierPrimary.side }), current.coveringSourceCount > earlierPrimary.coveringSourceCount else {
					return nil
				}
				let strength: CoverageGapStrength = earlierPrimary.strength ?? configuration.minimumListedStrength
				return CoverageGap(primary: current, secondary: nil, strength: strength, secondaryStrength: nil, isClosed: true, closedAt: closedAt)
			}
			index -= 1
		}
		return nil
	}
}
