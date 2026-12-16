//
//  CoverageGapModel.swift
//  Wireloom
//
//  The one source of truth the Coverage Gaps interface reads, on both
//  platforms (Technotes/CoverageGapsDesign.md sections 3–10): the lock and
//  the feed mix; for a story or an article, its gap or why it has none, each
//  side's sources, when each side reported, the text for rows, cards, the
//  panel and VoiceOver; the wording comparison without AI; and the AI
//  comparison, which is the story summary's GAP: line.
//
//  Everything here follows `StoryCoordinator` (stories, labels, feeds,
//  accounts, settings) and `StorySummaryController` (the AI comparison).
//  Observe `.CoverageGapsDidChange` and read again.
//

import Foundation
import Articles
import Account
import StoryKit
import StorySummarizer

extension Notification.Name {
	/// Posted on the main actor when anything `CoverageGapModel` answers
	/// may have changed: stories, labels, feeds, accounts, the lock, the
	/// settings, a story summary, or a wording comparison that finished.
	static let CoverageGapsDidChange = Notification.Name("CoverageGapsDidChange")
}

// MARK: - Values

/// One of the user's sources in the panel's lists and charts.
struct CoverageGapSource: Hashable, Sendable, Identifiable {
	/// The source ID: the feed's URL. `CoverageGapModel.feed(forSourceID:)` finds the feed.
	let id: String
	let name: String
	/// Nil for a source with no lean label.
	let position: LeanScalePosition?
	/// Covering sources: their first article in the story.
	let articleKey: ArticleKey?
	let headline: String?
	let firstReportDate: Date?
	/// Sources that have not covered the story: their most recent article
	/// the app knows of (the stories kept for 30 days), or nil.
	let latestArticleDate: Date?
}

/// One side of a story for the panel: Your Sources (Chart A), the source
/// lists, and When Each Side Reported (Chart B).
struct CoverageGapSideDetail: Hashable, Sendable, Identifiable {
	let side: CoverageGapSide
	/// Active labelled sources that covered the story, and all of them.
	let covering: Int
	let active: Int
	/// Whether the side has 2 or more active sources and the others do too.
	let isTestable: Bool
	/// The side's strength, whether or not it is listed; nil when it does not reach Slight.
	let strength: CoverageGapStrength?
	/// `E_s`, and rounded for "about 2".
	let expectedValue: Double
	let expected: Int
	let isPrimaryGapSide: Bool
	let isSecondaryGapSide: Bool
	/// Sources that covered it, earliest first.
	let coveringSources: [CoverageGapSource]
	/// Active sources that have not, by name.
	let notCoveringSources: [CoverageGapSource]
	/// When the side first reported the story.
	let firstReportDate: Date?

	var id: CoverageGapSide {
		side
	}

	/// "4 of 6".
	var countText: String {
		CoverageGapStrings.countText(covering: covering, active: active)
	}

	/// "Your Center Sources That Haven’t".
	var notCoveringTitle: String {
		CoverageGapStrings.sourcesThatHaventTitle(side: side)
	}

	/// "about 2 expected if coverage matched your mix of sources", for the primary gap side only.
	var expectedCaption: String? {
		isPrimaryGapSide ? CoverageGapStrings.expectedCaption(expected) : nil
	}
}

/// A covering source's first article, for When Each Side Reported.
struct CoverageGapReport: Hashable, Sendable {
	let side: CoverageGapSide
	let sourceID: String
	let date: Date
}

/// Where a story stands under the rule.
enum CoverageGapStatus: Hashable, Sendable {
	/// Coverage Gaps is locked: the panel shows the locked content (4.3).
	case locked(CoverageGapFeedMix)
	/// Younger than the 12-hour hold.
	case tooEarly(until: Date, ageHours: Int)
	/// Fewer than 3 labelled sources covered it.
	case tooFewLabelledSources(labelled: Int, unlabelled: Int)
	/// No side can be tested; `side` is the one the panel explains.
	case sideNotTestable(side: CoverageGapSide, activeCount: Int)
	/// Judged, and no side is thin enough at the listed strength.
	case noGap
	/// An open or closed gap at a listed strength.
	case gap(CoverageGapSummary)
}

/// Everything the Coverage Gap panel and the article's Coverage section show about one story's gap.
struct CoverageGapDetail: Hashable, Sendable {

	let storyID: String
	let status: CoverageGapStatus
	/// The gap, when `status` is `.gap`.
	let gap: CoverageGapSummary?
	/// Left, Center and Right, in that order.
	let sides: [CoverageGapSideDetail]
	/// Covering sources with no lean label: hollow grey marks and "+ 3 sources with no lean label".
	let unlabelledSources: [CoverageGapSource]
	/// Sides that cannot be tested (fewer than 2 active sources), in the order Left, Center, Right.
	let untestableSides: [CoverageGapSide]
	/// Every labelled covering source's first article, earliest first.
	let reports: [CoverageGapReport]
	let firstReportDate: Date
	/// The end of the observation window: the earlier of now and the first report plus the window.
	let observationEnd: Date
	/// When the hold ends: the first report plus 12 hours.
	let holdEnd: Date
	/// When the gap closed, for a closed gap.
	let closedAt: Date?
	/// When this was worked out: "Now" on Chart B.
	let date: Date

	func side(_ side: CoverageGapSide) -> CoverageGapSideDetail? {
		sides.first { $0.side == side }
	}

	var hasGap: Bool {
		gap != nil
	}

	var isOpenGap: Bool {
		guard let gap else {
			return false
		}
		return !gap.isClosed
	}

	/// The status capsule: "Strong Gap", "Strong Gap · 2 sides", or "Closed". Nil without a gap.
	var statusCapsule: String? {
		guard let gap else {
			return nil
		}
		if gap.isClosed {
			return CoverageGapStrings.closedTitle
		}
		return CoverageGapStrings.statusCapsule(strength: gap.strength, hasSecondarySide: gap.secondarySide != nil)
	}

	/// The status block's headline (8.3). Nil for a story judged with no gap.
	var headline: String? {
		switch status {
		case .locked:
			return CoverageGapStrings.lockedTitle
		case .tooEarly:
			return CoverageGapStrings.tooEarlyHeadline
		case .tooFewLabelledSources:
			return CoverageGapStrings.tooFewLabelledHeadline
		case .sideNotTestable(let side, let activeCount):
			return CoverageGapStrings.sideNotTestableHeadline(side: side, activeCount: activeCount)
		case .noGap:
			return nil
		case .gap(let gap):
			return gapHeadline(gap)
		}
	}

	/// The status block's sentence (8.3).
	var sentence: String? {
		switch status {
		case .locked(let mix):
			return CoverageGapStrings.lockedStatus(for: mix)
		case .tooEarly(_, let ageHours):
			let holdHours = Int((holdEnd.timeIntervalSince(firstReportDate) / 3600.0).rounded())
			return CoverageGapStrings.tooEarlySentence(holdHours: holdHours, ageHours: ageHours)
		case .tooFewLabelledSources(let labelled, let unlabelled):
			return CoverageGapStrings.tooFewLabelledSentence(minimum: CoverageGapConfiguration.standard.minimumLabelledCoverage, labelled: labelled, unlabelled: unlabelled)
		case .sideNotTestable(let side, _):
			return CoverageGapStrings.sideNotTestableSentence(side: side)
		case .noGap:
			return nil
		case .gap(let gap):
			return gapSentence(gap)
		}
	}

	/// The gap card's title: "Coverage Gap on the Right · Strong". Nil without a gap.
	var cardTitle: String? {
		guard let gap else {
			return nil
		}
		return CoverageGapStrings.cardTitle(side: gap.primarySide, strength: gap.strength, isClosed: gap.isClosed)
	}

	/// The sentence under the gap's title in the article's Coverage section (10.2). Nil without a gap.
	var cardSentence: String? {
		guard let gap else {
			return nil
		}
		if gap.isClosed {
			return CoverageGapStrings.closedCardSentence(side: gap.primarySide, covering: gap.primary.covering, active: gap.primary.active, hoursAfterFirstReport: closedSideFirstReportHours ?? 0)
		}
		return CoverageGapStrings.cardSentence(side: gap.primarySide, covering: gap.primary.covering, active: gap.primary.active, restCovering: gap.rest.covering, restActive: gap.rest.active)
	}

	/// Hours from the first report to the gap side's first report, for a
	/// closed gap: "31" in "the first 31 hours" and Chart B's "31 h".
	var closedSideFirstReportHours: Int? {
		guard let gap, gap.isClosed, let firstSideReport = side(gap.primarySide)?.firstReportDate else {
			return nil
		}
		return Int(firstSideReport.timeIntervalSince(firstReportDate) / 3600.0)
	}

	/// "+ 3 sources with no lean label", or nil.
	var unlabelledNote: String? {
		unlabelledSources.isEmpty ? nil : CoverageGapStrings.unlabelledNote(unlabelledSources.count)
	}

	/// Chart A for VoiceOver.
	var sourcesChartAccessibility: String {
		let rows = sides.map { (side: $0.side, covering: $0.covering, active: $0.active) }
		let expected = gap.flatMap { side($0.primarySide)?.expected } ?? 0
		return CoverageGapStrings.sourcesChartAccessibility(rows: rows, gapSide: gap?.primarySide, expected: expected)
	}

	/// Chart B is hidden under 3 covering sources (5.2).
	var showsTimeline: Bool {
		reports.count >= 3
	}

	/// Section 8.2 item 8: one card per gap side.
	var notCoveringSides: [CoverageGapSideDetail] {
		sides.filter { $0.isPrimaryGapSide || $0.isSecondaryGapSide }
	}

	/// Search for This Story: the first report's headline is a fair query.
	var searchHeadline: String? {
		var earliest: CoverageGapSource?
		for sideDetail in sides {
			for source in sideDetail.coveringSources {
				if let date = source.firstReportDate, date < (earliest?.firstReportDate ?? .distantFuture) {
					earliest = source
				}
			}
		}
		return earliest?.headline
	}
}

private extension CoverageGapDetail {

	func gapHeadline(_ gap: CoverageGapSummary) -> String {
		if gap.isClosed {
			return CoverageGapStrings.closedHeadline(side: gap.primarySide)
		}
		if let secondarySide = gap.secondarySide, let secondary = gap.secondary {
			return CoverageGapStrings.twoSidesHeadline(primary: gap.primarySide, primaryCovering: gap.primary.covering, primaryActive: gap.primary.active, secondary: secondarySide, secondaryCovering: secondary.covering, secondaryActive: secondary.active)
		}
		return CoverageGapStrings.sideCoveredSentence(side: gap.primarySide, covering: gap.primary.covering, active: gap.primary.active)
	}

	func gapSentence(_ gap: CoverageGapSummary) -> String {
		if gap.isClosed {
			return CoverageGapStrings.closedStatusSentence(side: gap.primarySide, covering: gap.primary.covering, active: gap.primary.active, hoursAfterFirstReport: closedSideFirstReportHours ?? 0)
		}
		if let secondarySide = gap.secondarySide {
			let remaining = CoverageGapSide.allCases.first { $0 != gap.primarySide && $0 != secondarySide }
			if let remaining, let remainingDetail = side(remaining) {
				return CoverageGapStrings.restCoveredSentence(sideText: remaining.name, covering: remainingDetail.covering, active: remainingDetail.active)
			}
		}
		if gap.primary.covering == 0 {
			let expected = side(gap.primarySide)?.expected ?? 0
			return CoverageGapStrings.noneStatusSentence(side: gap.primarySide, expected: expected, restCovering: gap.rest.covering, restActive: gap.rest.active)
		}
		return CoverageGapStrings.restCoveredSentence(excluding: gap.primarySide, covering: gap.rest.covering, active: gap.rest.active)
	}
}

// MARK: - Model

@MainActor final class CoverageGapModel {

	static let shared = CoverageGapModel()

	private var isChangeNotificationPending = false
	private var languageComparisons = [String: (revision: Int, comparison: SideLanguageComparison)]()
	private var languageTasks = Set<String>()
	private var languagePrior: (date: Date, prior: LanguagePrior)?
	private var isBuildingPrior = false

	/// The background for Words and Names is rebuilt this often.
	private static let priorLifetime: TimeInterval = 60 * 60
	/// The background is drawn from at most this many recent articles.
	private static let maximumPriorMembers = 5_000

	private init() {
		NotificationCenter.default.addObserver(self, selector: #selector(sourceDidChange(_:)), name: .StoriesDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(sourceDidChange(_:)), name: .StorySummaryDidChange, object: nil)
	}

	// MARK: Lock (4)

	/// Whether Coverage Gaps is unlocked, with the user's feed mix.
	var access: CoverageGapsAccess {
		StoryCoordinator.shared.coverageGapsAccess
	}

	var isUnlocked: Bool {
		access.isUnlocked
	}

	/// The feeds the user follows by side, and the number with no label.
	var feedMix: CoverageGapFeedMix {
		StoryCoordinator.shared.feedMix
	}

	/// The Your Feeds chart's dots: labelled feeds per position.
	func feedCount(for position: LeanScalePosition) -> Int {
		feedMix.count(forPositionID: position.positionID)
	}

	// MARK: Stories and articles

	/// The article's story when it has two or more sources.
	func story(for article: Article) -> Story? {
		guard let articleStory = StoryCoordinator.shared.story(for: article), articleStory.sourceCount > 1 else {
			return nil
		}
		return articleStory
	}

	/// The gap summary rows and badges use: nil when there is no listed gap
	/// or Coverage Gaps is locked.
	func gapSummary(for article: Article) -> CoverageGapSummary? {
		StoryCoverageProvider.shared.timelineSummary(for: article)?.gap
	}

	/// True when the article's story has an open listed gap and Coverage
	/// Gaps is unlocked: the badge, the row's Show Coverage Gap item, the
	/// VoiceOver action, the Coverage section's link and the Mac menu item.
	func hasOpenGap(for article: Article) -> Bool {
		guard let articleStory = story(for: article) else {
			return false
		}
		return StoryCoordinator.shared.hasOpenCoverageGap(articleStory)
	}

	/// The panel's and the card's content for the article's story, or nil
	/// when it has fewer than two sources.
	func detail(for article: Article) -> CoverageGapDetail? {
		guard let articleStory = story(for: article) else {
			return nil
		}
		return detail(for: articleStory)
	}

	func detail(for story: Story) -> CoverageGapDetail {
		let coordinator = StoryCoordinator.shared
		let assessment = coordinator.assessment(for: story)
		let configuration = coordinator.coverageGapDetector.configuration
		let gapsAccess = coordinator.coverageGapsAccess
		let membersBySourceID = Self.firstMembersBySourceID(of: story)

		var summary: CoverageGapSummary?
		if gapsAccess.isUnlocked, let gap = assessment.gap {
			summary = CoverageGapSummary(gap: gap, sides: assessment.sides)
		}

		var sideDetails = [CoverageGapSideDetail]()
		var reports = [CoverageGapReport]()
		for sideCoverage in assessment.sides {
			guard let side = CoverageGapSide(leanSide: sideCoverage.side) else {
				continue
			}
			sideDetails.append(sideDetail(side: side, coverage: sideCoverage, gap: summary, membersBySourceID: membersBySourceID))
			for (sourceID, date) in sideCoverage.firstReportDatesBySourceID {
				reports.append(CoverageGapReport(side: side, sourceID: sourceID, date: date))
			}
		}
		reports.sort { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date < rhs.date
			}
			return lhs.sourceID < rhs.sourceID
		}

		let unlabelled = assessment.unlabelledCoveringSourceIDs.map { sourceID in
			coveringSource(sourceID: sourceID, member: membersBySourceID[sourceID])
		}
		let untestable = sideDetails.filter { !$0.isTestable }.map(\.side)
		let holdEnd = assessment.firstReportDate.addingTimeInterval(configuration.holdInterval)
		let status = Self.status(for: assessment, access: gapsAccess, gap: summary, sides: sideDetails)

		return CoverageGapDetail(storyID: story.id, status: status, gap: summary, sides: sideDetails, unlabelledSources: unlabelled, untestableSides: untestable, reports: reports, firstReportDate: assessment.firstReportDate, observationEnd: assessment.observationEnd, holdEnd: holdEnd, closedAt: assessment.gap?.closedAt, date: assessment.date)
	}

	// MARK: Feeds

	/// The feed for a source ID, in the first active account that has it.
	func feed(forSourceID sourceID: String) -> Feed? {
		for account in AccountManager.shared.activeAccounts {
			if let feed = account.existingFeed(withURL: sourceID) {
				return feed
			}
		}
		return nil
	}

	/// The feed's name, or the URL's host when the feed cannot be found.
	func sourceName(forSourceID sourceID: String) -> String {
		if let sourceFeed = feed(forSourceID: sourceID) {
			return sourceFeed.nameForDisplay
		}
		return URL(string: sourceID)?.host() ?? sourceID
	}

	// MARK: Words and Names (9.2)

	/// Headlines by side and the words and names each compared side uses.
	/// Worked out off the main actor: nil until the first result, then
	/// `.CoverageGapsDidChange` is posted. A result from before the stories
	/// last changed is returned while a new one is worked out.
	func languageComparison(for story: Story) -> SideLanguageComparison? {
		let coordinator = StoryCoordinator.shared
		let cached = languageComparisons[story.id]
		if let cached, cached.revision == coordinator.revision {
			return cached.comparison
		}
		startLanguageComparison(for: story)
		return cached?.comparison
	}

	// MARK: Compare Coverage with AI (9.3–9.5)

	/// The AI section's state for the article's story.
	func aiState(for article: Article) -> CoverageGapAIState {
		StorySummaryController.shared.coverageGapAIState(for: article)
	}

	/// Compare Coverage with AI and Try Again.
	func compareCoverage(article: Article) {
		StorySummaryController.shared.compareCoverage(article: article)
	}

	/// The one-time confirmation's button, shown in the AI section.
	func confirmAndCompareCoverage(article: Article) {
		StorySummaryController.shared.confirmFullTextAndCompareCoverage(article: article)
	}

	/// Stop.
	func stopComparison(article: Article) {
		StorySummaryController.shared.stopCoverageComparison(article: article)
	}

	// MARK: Notifications

	@objc func sourceDidChange(_ note: Notification) {
		postChange()
	}
}

// MARK: - Private

private extension CoverageGapModel {

	static func status(for assessment: CoverageGapAssessment, access: CoverageGapsAccess, gap: CoverageGapSummary?, sides: [CoverageGapSideDetail]) -> CoverageGapStatus {
		guard access.isUnlocked else {
			return .locked(access.feedMix)
		}
		switch assessment.outcome {
		case .tooEarly(let until):
			let ageHours = Int(assessment.date.timeIntervalSince(assessment.firstReportDate) / 3600.0)
			return .tooEarly(until: until, ageHours: max(0, ageHours))
		case .tooFewLabelledSources(let labelled, let unlabelled):
			return .tooFewLabelledSources(labelled: labelled, unlabelled: unlabelled)
		case .noTestableSide:
			// Explain the side with one source first, as the design's example does.
			let untestable = sides.filter { !$0.isTestable }
			let explained = untestable.first { $0.active == 1 } ?? untestable.first
			guard let explained else {
				return .noGap
			}
			return .sideNotTestable(side: explained.side, activeCount: explained.active)
		case .noGap:
			return .noGap
		case .gap:
			guard let gap else {
				return .noGap
			}
			return .gap(gap)
		}
	}

	static func firstMembersBySourceID(of story: Story) -> [String: StoryMember] {
		var members = [String: StoryMember]()
		// Members are in date order, so the first seen is the earliest.
		for member in story.members where members[member.feedID] == nil {
			members[member.feedID] = member
		}
		return members
	}

	func sideDetail(side: CoverageGapSide, coverage: SideCoverage, gap: CoverageGapSummary?, membersBySourceID: [String: StoryMember]) -> CoverageGapSideDetail {
		var covering = coverage.coveringSourceIDs.map { sourceID in
			coveringSource(sourceID: sourceID, member: membersBySourceID[sourceID])
		}
		covering.sort { lhs, rhs in
			(lhs.firstReportDate ?? .distantFuture) < (rhs.firstReportDate ?? .distantFuture)
		}
		var notCovering = coverage.notCoveringSourceIDs.map { sourceID in
			notCoveringSource(sourceID: sourceID)
		}
		notCovering.sort { lhs, rhs in
			lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
		}
		let test = coverage.test
		return CoverageGapSideDetail(side: side, covering: test.coveringSourceCount, active: test.activeSourceCount, isTestable: test.isTestable, strength: test.strength, expectedValue: test.expectedCoveringCount, expected: test.roundedExpectedCoveringCount, isPrimaryGapSide: gap?.primarySide == side, isSecondaryGapSide: gap?.secondarySide == side, coveringSources: covering, notCoveringSources: notCovering, firstReportDate: coverage.firstReportDate)
	}

	func coveringSource(sourceID: String, member: StoryMember?) -> CoverageGapSource {
		CoverageGapSource(id: sourceID, name: sourceName(forSourceID: sourceID), position: position(forSourceID: sourceID), articleKey: member?.id, headline: member?.title, firstReportDate: member?.date, latestArticleDate: nil)
	}

	func notCoveringSource(sourceID: String) -> CoverageGapSource {
		let latest = StoryCoordinator.shared.latestArticleDate(forSourceID: sourceID)
		return CoverageGapSource(id: sourceID, name: sourceName(forSourceID: sourceID), position: position(forSourceID: sourceID), articleKey: nil, headline: nil, firstReportDate: nil, latestArticleDate: latest)
	}

	func position(forSourceID sourceID: String) -> LeanScalePosition? {
		guard let label = StoryCoordinator.shared.leanLabel(forSourceID: sourceID), label.axisID == LeanScalePosition.axisID else {
			return nil
		}
		return LeanScalePosition(positionID: label.positionID)
	}

	func postChange() {
		guard !isChangeNotificationPending else {
			return
		}
		isChangeNotificationPending = true
		Task {
			self.isChangeNotificationPending = false
			NotificationCenter.default.post(name: .CoverageGapsDidChange, object: self)
		}
	}

	func startLanguageComparison(for story: Story) {
		guard !languageTasks.contains(story.id) else {
			return
		}
		guard let prior = currentPrior() else {
			// The background is being built; the comparison follows it.
			return
		}
		languageTasks.insert(story.id)
		let coordinator = StoryCoordinator.shared
		let revision = coordinator.revision
		let labels = coordinator.leanLabels
		let assessment = coordinator.assessment(for: story)
		let axis = coordinator.axis
		Task {
			let comparison = await CoverageGapLanguageWorker.compare(story: story, axis: axis, labels: labels, assessment: assessment, prior: prior)
			self.languageTasks.remove(story.id)
			self.languageComparisons[story.id] = (revision: revision, comparison: comparison)
			self.postChange()
		}
	}

	/// The background for the prior, rebuilt from recent articles at most hourly.
	/// Nil while it is first built; a change is posted when it is ready.
	func currentPrior() -> LanguagePrior? {
		if let languagePrior, Date().timeIntervalSince(languagePrior.date) < Self.priorLifetime {
			return languagePrior.prior
		}
		if !isBuildingPrior {
			isBuildingPrior = true
			let members = recentMembers()
			Task {
				let prior = await CoverageGapLanguageWorker.buildPrior(members)
				self.languagePrior = (date: Date(), prior: prior)
				self.isBuildingPrior = false
				self.postChange()
			}
		}
		return languagePrior?.prior
	}

	func recentMembers() -> [StoryMember] {
		var members = [StoryMember]()
		for story in StoryCoordinator.shared.snapshot.stories {
			members.append(contentsOf: story.members)
			if members.count >= Self.maximumPriorMembers {
				break
			}
		}
		return members
	}
}

/// The wording comparison's work, off the main actor.
struct CoverageGapLanguageWorker {

	@concurrent static func buildPrior(_ members: [StoryMember]) async -> LanguagePrior {
		LanguagePrior(members: members)
	}

	@concurrent static func compare(story: Story, axis: LeanAxis, labels: [String: LeanLabel], assessment: CoverageGapAssessment, prior: LanguagePrior) async -> SideLanguageComparison {
		let comparator = SideLanguageComparator(entityExtractor: NaturalLanguageEntityExtractor())
		return comparator.compare(story: story, axis: axis, labels: labels, assessment: assessment, prior: prior)
	}
}
