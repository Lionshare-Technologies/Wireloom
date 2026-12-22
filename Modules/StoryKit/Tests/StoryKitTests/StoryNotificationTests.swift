//
//  StoryNotificationTests.swift
//  StoryKitTests
//

import Foundation
import Testing
@testable import StoryKit

private let hour: TimeInterval = 60 * 60
private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func at(hours: Double) -> Date {
	start.addingTimeInterval(hours * hour)
}

private func sources(_ count: Int, prefix: String = "feed") -> Set<String> {
	Set((0..<count).map { "\(prefix)\($0)" })
}

private func candidate(_ id: String, sourceCount: Int = 3, followed: [String] = [], topics: [String]? = nil, gap: StoryNotificationGap? = nil, opened: Bool = false, saved: Bool = false, sourceIDs: Set<String>? = nil, names: [String: String] = [:], startHours: Double = 0) -> StoryNotificationCandidate {
	StoryNotificationCandidate(storyID: id, headline: "Headline \(id)", sourceIDs: sourceIDs ?? sources(sourceCount), startDate: at(hours: startHours), isOpened: opened, topicNames: topics ?? followed, followedTopicNames: followed, gap: gap, notifiesOfUpdates: saved, sourceNamesByID: names)
}

private func strongGap(_ side: LeanSide = .right, covering: Int = 0, active: Int = 5) -> StoryNotificationGap {
	StoryNotificationGap(side: side, coveringSourceCount: covering, activeSourceCount: active, strength: .strong, isClosed: false)
}

private func context(_ candidates: [StoryNotificationCandidate], hours: Double, settings: StoryNotificationSettings = StoryNotificationSettings(), activeSources: Int = 20, unlocked: Bool = true, quiet: Bool = false, available: Bool = true, baseline: Set<StoryNotificationKind> = []) -> StoryNotificationContext {
	var calendar = Calendar(identifier: .gregorian)
	calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
	return StoryNotificationContext(now: at(hours: hours), candidates: candidates, settings: settings, recentlyActiveSourceCount: activeSources, isCoverageGapsUnlocked: unlocked, storiesAreAvailable: available, isQuiet: quiet, baselineKinds: baseline, calendar: calendar)
}

private final class IDMaker {
	var next = 0
	func make() -> String {
		next += 1
		return "id\(next)"
	}
}

/// A seeded state: the first evaluation, with nothing in it.
private func seeded() -> StoryNotificationState {
	StoryNotificationEngine.evaluate(StoryNotificationState(), context: context([], hours: -1)).state
}

private func evaluate(_ state: inout StoryNotificationState, _ context: StoryNotificationContext, ids: IDMaker = IDMaker()) -> StoryNotificationEngine.Outcome {
	let outcome = StoryNotificationEngine.evaluate(state, context: context, makeID: ids.make)
	state = outcome.state
	return outcome
}

@Suite struct StoryNotificationQualificationTests {

	@Test func followedTopicNeedsThreeSources() {
		#expect(!StoryNotificationEngine.qualifiesForFollowedTopics(candidate("a", sourceCount: 2, followed: ["Economy"])))
		#expect(StoryNotificationEngine.qualifiesForFollowedTopics(candidate("a", sourceCount: 3, followed: ["Economy"])))
		#expect(!StoryNotificationEngine.qualifiesForFollowedTopics(candidate("a", sourceCount: 8, topics: ["Economy"])))
	}

	@Test func bigStoryNeedsFiveSourcesAndHalfOfActiveFeeds() {
		#expect(!StoryNotificationEngine.qualifiesAsBigStory(candidate("a", sourceCount: 4), recentlyActiveSourceCount: 4))
		#expect(StoryNotificationEngine.qualifiesAsBigStory(candidate("a", sourceCount: 5), recentlyActiveSourceCount: 10))
		#expect(!StoryNotificationEngine.qualifiesAsBigStory(candidate("a", sourceCount: 5), recentlyActiveSourceCount: 11))
		#expect(StoryNotificationEngine.qualifiesAsBigStory(candidate("a", sourceCount: 6), recentlyActiveSourceCount: 11))
	}

	@Test func coverageGapNeedsOpenStrongGapWhileUnlocked() {
		let clear = StoryNotificationGap(side: .left, coveringSourceCount: 0, activeSourceCount: 4, strength: .clear, isClosed: false)
		let closed = StoryNotificationGap(side: .left, coveringSourceCount: 0, activeSourceCount: 4, strength: .strong, isClosed: true)
		#expect(StoryNotificationEngine.qualifiesForCoverageGap(candidate("a", gap: strongGap()), isCoverageGapsUnlocked: true))
		#expect(!StoryNotificationEngine.qualifiesForCoverageGap(candidate("a", gap: strongGap()), isCoverageGapsUnlocked: false))
		#expect(!StoryNotificationEngine.qualifiesForCoverageGap(candidate("a", gap: clear), isCoverageGapsUnlocked: true))
		#expect(!StoryNotificationEngine.qualifiesForCoverageGap(candidate("a", gap: closed), isCoverageGapsUnlocked: true))
	}

	@Test func kindsAreInClaimingOrder() {
		let story = candidate("a", sourceCount: 10, followed: ["Economy"], gap: strongGap())
		let kinds = StoryNotificationEngine.qualifyingKinds(story, context: context([story], hours: 0))
		#expect(kinds == [.followedTopics, .coverageGap, .bigStory])
	}
}

@Suite struct StoryNotificationEvaluationTests {

	@Test func firstEvaluationSeedsSilently() {
		var state = StoryNotificationState()
		let story = candidate("a", sourceCount: 6, followed: ["Economy"])
		let first = evaluate(&state, context([story], hours: 0))
		#expect(first.immediate.isEmpty)
		#expect(state.isSeeded)
		let second = evaluate(&state, context([story], hours: 1))
		#expect(second.immediate.isEmpty)
	}

	@Test func restoringIsQuietAndDoesNotSeed() {
		var state = StoryNotificationState()
		let story = candidate("a", followed: ["Economy"])
		let outcome = evaluate(&state, context([story], hours: 0, quiet: true))
		#expect(outcome.immediate.isEmpty)
		#expect(!state.isSeeded)
		#expect(state.observed[StoryNotificationKind.followedTopics.rawValue]?["a"] != nil)
	}

	@Test func storiesNotAvailableChangesNoStoryBookkeeping() {
		var state = seeded()
		state.savedBaselines["s"] = StoryNotificationState.SavedBaseline(sourceIDs: ["x"], date: start)
		let outcome = evaluate(&state, context([], hours: 0, available: false))
		#expect(outcome.immediate.isEmpty)
		#expect(state.savedBaselines["s"] != nil)
	}

	@Test func newlyQualifyingStoryNotifiesOnce() {
		var state = seeded()
		let before = candidate("a", sourceCount: 2, followed: ["Economy"])
		#expect(evaluate(&state, context([before], hours: 0)).immediate.isEmpty)
		let after = candidate("a", sourceCount: 3, followed: ["Economy"])
		let outcome = evaluate(&state, context([after], hours: 1))
		#expect(outcome.immediate.count == 1)
		#expect(outcome.immediate.first?.kind == .followedTopics)
		#expect(outcome.immediate.first?.storyIDs == ["a"])
		#expect(evaluate(&state, context([after], hours: 5)).immediate.isEmpty)
	}

	@Test func oneStoryOneKind() {
		var state = seeded()
		let followed = candidate("a", sourceCount: 3, followed: ["Economy"])
		#expect(evaluate(&state, context([followed], hours: 0)).immediate.first?.kind == .followedTopics)
		// Later it becomes a big story and gets a strong gap: nothing more.
		let bigger = candidate("a", sourceCount: 12, followed: ["Economy"], gap: strongGap())
		let outcome = evaluate(&state, context([bigger], hours: 10))
		#expect(outcome.immediate.isEmpty)
		#expect(outcome.pending.isEmpty)
	}

	@Test func firstKindInOrderWins() {
		var state = seeded()
		let story = candidate("a", sourceCount: 12, followed: ["Economy"], gap: strongGap())
		let outcome = evaluate(&state, context([story], hours: 0))
		#expect(outcome.immediate.map(\.kind) == [.followedTopics])
		#expect(state.claims["a"]?.kind == .followedTopics)
	}

	@Test func disabledKindGivesWayToTheNext() {
		var state = seeded()
		var settings = StoryNotificationSettings()
		settings.enabledKinds.remove(.followedTopics)
		let story = candidate("a", sourceCount: 12, followed: ["Economy"], gap: strongGap())
		let outcome = evaluate(&state, context([story], hours: 0, settings: settings))
		#expect(outcome.immediate.map(\.kind) == [.coverageGap])
	}

	@Test func openedStoryNeverNotifies() {
		var state = seeded()
		let story = candidate("a", sourceCount: 12, opened: true)
		#expect(evaluate(&state, context([story], hours: 0)).immediate.isEmpty)
		let reopened = candidate("a", sourceCount: 12)
		#expect(evaluate(&state, context([reopened], hours: 1)).immediate.isEmpty)
	}

	@Test func storyAlreadyQualifyingAtSeedLaterNewlyQualifiesForAnotherKind() {
		var state = StoryNotificationState()
		_ = evaluate(&state, context([candidate("a", sourceCount: 3, followed: ["Economy"])], hours: 0))
		let outcome = evaluate(&state, context([candidate("a", sourceCount: 10, followed: ["Economy"])], hours: 1))
		#expect(outcome.immediate.map(\.kind) == [.bigStory])
	}

	@Test func followingATopicIsABaseline() {
		var state = seeded()
		let story = candidate("a", sourceCount: 4)
		_ = evaluate(&state, context([story], hours: 0))
		let nowFollowed = candidate("a", sourceCount: 4, followed: ["Economy"])
		#expect(evaluate(&state, context([nowFollowed], hours: 1, baseline: [.followedTopics])).immediate.isEmpty)
		#expect(evaluate(&state, context([nowFollowed], hours: 2)).immediate.isEmpty)
	}

	@Test func unlockingCoverageGapsIsABaseline() {
		var state = seeded()
		let story = candidate("a", sourceCount: 4, gap: strongGap())
		#expect(evaluate(&state, context([story], hours: 0, unlocked: false)).immediate.isEmpty)
		#expect(evaluate(&state, context([story], hours: 1, unlocked: true)).immediate.isEmpty)
		let another = candidate("b", sourceCount: 4, gap: strongGap())
		#expect(evaluate(&state, context([story, another], hours: 2, unlocked: true)).immediate.map(\.storyIDs) == [["b"]])
	}

	@Test func storiesQualifyingTogetherAreOneNotification() {
		var state = seeded()
		let stories = [candidate("a", sourceCount: 3, followed: ["Economy"]), candidate("b", sourceCount: 4, followed: ["Health"])]
		let outcome = evaluate(&state, context(stories, hours: 0))
		#expect(outcome.immediate.count == 1)
		#expect(outcome.immediate.first?.storyIDs == ["b", "a"])
		#expect(outcome.immediate.first?.isCombined == true)
	}
}

@Suite struct StoryNotificationCooldownTests {

	/// The worked timeline in Technotes/Notifications.md, with a 2-hour cooldown.
	@Test func workedTimeline() {
		var state = seeded()
		let ids = IDMaker()
		var stories = [StoryNotificationCandidate]()

		// 9:00 A qualifies: sent at once; the cooldown runs to 11:00.
		stories.append(candidate("a", followed: ["Economy"]))
		var outcome = evaluate(&state, context(stories, hours: 9), ids: ids)
		#expect(outcome.immediate.map(\.storyIDs) == [["a"]])
		#expect(outcome.pending.isEmpty)

		// 9:40 B qualifies: held; a combined notification is pending for 11:00.
		stories.append(candidate("b", followed: ["Economy"]))
		outcome = evaluate(&state, context(stories, hours: 9 + 40.0 / 60), ids: ids)
		#expect(outcome.immediate.isEmpty)
		#expect(outcome.pending.count == 1)
		let pendingID = outcome.pending.first?.id
		#expect(outcome.pending.first?.date == at(hours: 11))

		// 10:30 C qualifies: the same pending notification, now with B and C.
		stories.append(candidate("c", sourceCount: 5, followed: ["Health"]))
		outcome = evaluate(&state, context(stories, hours: 10.5), ids: ids)
		#expect(outcome.pending.count == 1)
		#expect(outcome.pending.first?.id == pendingID)
		#expect(outcome.pending.first?.storyIDs == ["c", "b"])

		// 11:20 the app runs again: the combined one was delivered at 11:00 and started a cooldown to 13:00.
		outcome = evaluate(&state, context(stories, hours: 11 + 20.0 / 60), ids: ids)
		#expect(outcome.delivered.count == 1)
		#expect(outcome.delivered.first?.id == pendingID)
		#expect(outcome.delivered.first?.date == at(hours: 11))
		#expect(outcome.pending.isEmpty)

		// 12:00 D qualifies: held until 13:00.
		stories.append(candidate("d", followed: ["Economy"]))
		outcome = evaluate(&state, context(stories, hours: 12), ids: ids)
		#expect(outcome.immediate.isEmpty)
		#expect(outcome.pending.first?.date == at(hours: 13))

		// 13:00 delivered; next cooldown to 15:00. 15:30 E qualifies: sent at once.
		outcome = evaluate(&state, context(stories, hours: 13), ids: ids)
		#expect(outcome.delivered.map(\.storyIDs) == [["d"]])
		stories.append(candidate("e", followed: ["Economy"]))
		outcome = evaluate(&state, context(stories, hours: 15.5), ids: ids)
		#expect(outcome.immediate.map(\.storyIDs) == [["e"]])
	}

	@Test func cooldownChoicesAreInOrderOfLength() {
		let intervals = StoryNotificationCooldown.allCases.map(\.timeInterval)
		#expect(intervals == [0.5, 1, 2, 3, 4, 6, 24].map { $0 * hour })
	}

	@Test func defaultCooldowns() {
		#expect(StoryNotificationKind.savedStoryUpdate.defaultCooldown == .oneHour)
		#expect(StoryNotificationKind.followedTopics.defaultCooldown == .twoHours)
		#expect(StoryNotificationKind.bigStory.defaultCooldown == .threeHours)
		#expect(StoryNotificationKind.coverageGap.defaultCooldown == .sixHours)
	}

	@Test func defaultCooldownHoldsUntilItsEnd() {
		var state = seeded()
		var stories = [candidate("a", sourceCount: 4, gap: strongGap())]
		_ = evaluate(&state, context(stories, hours: 0))
		stories.append(candidate("b", sourceCount: 4, gap: strongGap()))
		#expect(evaluate(&state, context(stories, hours: 1)).pending.first?.date == at(hours: 6))
	}

	@Test func longAbsenceEndsTheCooldown() {
		var cooldown = StoryNotificationCooldownState(kind: .bigStory)
		let item = StoryNotificationItem(storyID: "a", headline: "A", sourceCount: 5, date: at(hours: 0))
		let ids = IDMaker()
		#expect(cooldown.add([item], now: at(hours: 0), interval: hour, makeID: ids.make) != nil)
		let later = StoryNotificationItem(storyID: "b", headline: "B", sourceCount: 5, date: at(hours: 0.5))
		#expect(cooldown.add([later], now: at(hours: 0.5), interval: hour, makeID: ids.make) == nil)
		let delivered = cooldown.advance(to: at(hours: 10), interval: hour)
		#expect(delivered?.date == at(hours: 1))
		#expect(cooldown.endDate == nil)
		#expect(cooldown.isFinished(at: at(hours: 10)))
	}

	@Test func changedCooldownAppliesToTheNext() {
		var state = seeded()
		var settings = StoryNotificationSettings()
		settings.cooldowns[.bigStory] = .oneHour
		var stories = [candidate("a", sourceCount: 10)]
		_ = evaluate(&state, context(stories, hours: 0, settings: settings))
		settings.cooldowns[.bigStory] = .fourHours
		stories.append(candidate("b", sourceCount: 10))
		let outcome = evaluate(&state, context(stories, hours: 0.5, settings: settings))
		#expect(outcome.pending.first?.date == at(hours: 1))
		_ = evaluate(&state, context(stories, hours: 1.5, settings: settings))
		#expect(state.cooldownIndex(kind: .bigStory, storyID: nil).map { state.cooldowns[$0].endDate } == at(hours: 5))
	}

	@Test func turningAKindOffDropsHeldItems() {
		var state = seeded()
		var settings = StoryNotificationSettings()
		var stories = [candidate("a", sourceCount: 10)]
		_ = evaluate(&state, context(stories, hours: 0, settings: settings))
		stories.append(candidate("b", sourceCount: 10))
		#expect(evaluate(&state, context(stories, hours: 0.5, settings: settings)).pending.count == 1)
		settings.enabledKinds.remove(.bigStory)
		let outcome = evaluate(&state, context(stories, hours: 0.6, settings: settings))
		#expect(outcome.pending.isEmpty)
		#expect(state.cooldowns.isEmpty)
		settings.enabledKinds.insert(.bigStory)
		stories.append(candidate("c", sourceCount: 10))
		#expect(evaluate(&state, context(stories, hours: 0.7, settings: settings)).immediate.map(\.storyIDs) == [["c"]])
	}

	@Test func heldStoryOpenedIsDropped() {
		var state = seeded()
		var stories = [candidate("a", sourceCount: 10), candidate("b", sourceCount: 4)]
		_ = evaluate(&state, context(stories, hours: 0))
		stories[1] = candidate("b", sourceCount: 10)
		#expect(evaluate(&state, context(stories, hours: 0.5)).pending.count == 1)
		stories[1] = candidate("b", sourceCount: 10, opened: true)
		#expect(evaluate(&state, context(stories, hours: 0.6)).pending.isEmpty)
	}
}

@Suite struct StoryNotificationSavedStoryTests {

	@Test func savedStoryUpdatesRepeatUnderTheirCooldown() {
		var state = seeded()
		let names = ["n1": "Capitol Ledger", "n2": "Harbor Standard", "n3": "Third", "n4": "Fourth"]
		let base = sources(2, prefix: "f")
		// Saving records the sources it has.
		#expect(evaluate(&state, context([candidate("s", saved: true, sourceIDs: base)], hours: 0)).immediate.isEmpty)
		// A new source: at once.
		let first = evaluate(&state, context([candidate("s", opened: true, saved: true, sourceIDs: base.union(["n1"]), names: names)], hours: 1))
		#expect(first.immediate.count == 1)
		#expect(first.immediate.first?.kind == .savedStoryUpdate)
		#expect(first.immediate.first?.items.first?.newSources.map(\.id) == ["n1"])
		// Two more within the hour: held together as one update of the same story.
		_ = evaluate(&state, context([candidate("s", saved: true, sourceIDs: base.union(["n1", "n2"]), names: names)], hours: 1.2))
		let held = evaluate(&state, context([candidate("s", saved: true, sourceIDs: base.union(["n1", "n2", "n3", "n4"]), names: names)], hours: 1.5))
		#expect(held.pending.count == 1)
		#expect(held.pending.first?.items.count == 1)
		#expect(held.pending.first?.items.first?.newSources.map(\.id) == ["n2", "n3", "n4"])
		#expect(held.pending.first?.wording.title == .savedStory(newSourceCount: 3))
		#expect(held.pending.first?.wording.detail == .sourceNames(["Harbor Standard", "Third"], moreCount: 1))
	}

	@Test func savedStoryCooldownIsPerStory() {
		var state = seeded()
		let stories = [candidate("s", saved: true, sourceIDs: ["a"]), candidate("t", saved: true, sourceIDs: ["b"])]
		_ = evaluate(&state, context(stories, hours: 0))
		let outcome = evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a", "x"]), candidate("t", saved: true, sourceIDs: ["b", "y"])], hours: 1))
		#expect(outcome.immediate.count == 2)
	}

	@Test func unsavingForgetsTheSources() {
		var state = seeded()
		_ = evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a"])], hours: 0))
		_ = evaluate(&state, context([candidate("s", sourceIDs: ["a"])], hours: 1))
		#expect(state.savedBaselines.isEmpty)
		#expect(evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a", "b"])], hours: 2)).immediate.isEmpty)
	}

	@Test func savedUpdatesWhileOffAreNotSentWhenTurnedOn() {
		var state = seeded()
		var settings = StoryNotificationSettings()
		settings.enabledKinds.remove(.savedStoryUpdate)
		_ = evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a"])], hours: 0, settings: settings))
		#expect(evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a", "b"])], hours: 1, settings: settings)).immediate.isEmpty)
		settings.enabledKinds.insert(.savedStoryUpdate)
		#expect(evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a", "b"])], hours: 2, settings: settings)).immediate.isEmpty)
		#expect(evaluate(&state, context([candidate("s", saved: true, sourceIDs: ["a", "b", "c"])], hours: 3, settings: settings)).immediate.count == 1)
	}

	@Test func savedUpdateDoesNotStopAnotherKind() {
		var state = seeded()
		_ = evaluate(&state, context([candidate("s", sourceCount: 2, saved: true)], hours: 0))
		let outcome = evaluate(&state, context([candidate("s", sourceCount: 6, saved: true)], hours: 1, activeSources: 10))
		#expect(Set(outcome.immediate.map(\.kind)) == [.savedStoryUpdate, .bigStory])
	}
}

@Suite struct StoryNotificationDigestTests {

	private func digestSettings(hour: Int = 7) -> StoryNotificationSettings {
		StoryNotificationSettings(digestTime: DateComponents(hour: hour, minute: 0))
	}

	@Test func nextDigestDate() {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
		let date = StoryNotificationEngine.nextDigestDate(after: start, time: DateComponents(hour: 7, minute: 30), calendar: calendar)
		#expect(date.map { calendar.component(.hour, from: $0) } == 7)
		#expect(date.map { calendar.component(.minute, from: $0) } == 30)
		#expect((date ?? start) > start)
		#expect((date ?? start).timeIntervalSince(start) <= 24 * hour)
	}

	@Test func digestCountsRecentUnopenedMultiSourceStories() throws {
		var state = seeded()
		let stories = [
			candidate("a", sourceCount: 2),
			candidate("b", sourceCount: 6),
			candidate("c", sourceCount: 4, opened: true),
			candidate("d", sourceCount: 1),
			candidate("old", sourceCount: 9, startHours: -60)
		]
		let outcome = evaluate(&state, context(stories, hours: 0, settings: digestSettings()))
		let digest = try #require(outcome.pending.first { $0.kind == .digest })
		#expect(digest.digestStoryCount == 2)
		#expect(digest.storyIDs == ["b", "a"])
		#expect(digest.wording.headline == .digestStoryCount(2))
	}

	@Test func noStoriesNoDigest() {
		var state = seeded()
		let outcome = evaluate(&state, context([candidate("d", sourceCount: 1)], hours: 0, settings: digestSettings()))
		#expect(outcome.pending.isEmpty)
	}

	@Test func digestIsRebuiltWithTheSameIDThenDeliveredThenTheNextScheduled() throws {
		var state = seeded()
		let ids = IDMaker()
		let first = evaluate(&state, context([candidate("a", sourceCount: 2)], hours: 0, settings: digestSettings()), ids: ids)
		let digest = try #require(first.pending.first)
		let rebuilt = evaluate(&state, context([candidate("a", sourceCount: 2), candidate("b", sourceCount: 3, startHours: 1)], hours: 1, settings: digestSettings()), ids: ids)
		#expect(rebuilt.pending.first?.id == digest.id)
		#expect(rebuilt.pending.first?.digestStoryCount == 2)
		let hoursToDigest = digest.date.timeIntervalSince(start) / hour
		let after = evaluate(&state, context([candidate("c", sourceCount: 2, startHours: hoursToDigest)], hours: hoursToDigest + 0.1, settings: digestSettings()), ids: ids)
		#expect(after.delivered.map(\.id) == [digest.id])
		#expect(after.pending.first.map { $0.date.timeIntervalSince(digest.date) } == 24 * hour)
	}

	@Test func digestOffCancelsIt() {
		var state = seeded()
		_ = evaluate(&state, context([candidate("a", sourceCount: 2)], hours: 0, settings: digestSettings()))
		#expect(state.pendingDigest != nil)
		_ = evaluate(&state, context([candidate("a", sourceCount: 2)], hours: 0.5))
		#expect(state.pendingDigest == nil)
	}
}

@Suite struct StoryNotificationWordingTests {

	private func item(_ id: String, sources: Int = 3, followed: [String] = [], topics: [String] = [], gap: StoryNotificationGap? = nil) -> StoryNotificationItem {
		StoryNotificationItem(storyID: id, headline: "Headline \(id)", sourceCount: sources, topicNames: topics, followedTopicNames: followed, gap: gap, date: start)
	}

	@Test func singleStories() {
		let topic = StoryNotificationDraft(id: "1", kind: .followedTopics, date: start, items: [item("a", sources: 6, followed: ["Economy"])]).wording
		#expect(topic == StoryNotificationWording(title: .followedTopic("Economy"), headline: .headline("Headline a"), detail: .sourcesCovering(6)))
		let gap = StoryNotificationDraft(id: "2", kind: .coverageGap, date: start, items: [item("a", gap: strongGap(.right))]).wording
		#expect(gap.title == .coverageGap)
		#expect(gap.detail == .notCovered(.right))
		let partial = StoryNotificationDraft(id: "3", kind: .coverageGap, date: start, items: [item("a", gap: strongGap(.left, covering: 1, active: 8))]).wording
		#expect(partial.detail == .partlyCovered(.left, covering: 1, active: 8))
		let big = StoryNotificationDraft(id: "4", kind: .bigStory, date: start, items: [item("a", sources: 9)]).wording
		#expect(big == StoryNotificationWording(title: .bigStory, headline: .headline("Headline a"), detail: .sourcesCovering(9)))
	}

	@Test func combinedNamesTheTopics() {
		let items = [item("a", sources: 3, followed: ["Health"]), item("b", sources: 5, followed: ["Economy"]), item("c", sources: 4, followed: ["Economy", "Elections"])]
		let wording = StoryNotificationDraft(id: "1", kind: .followedTopics, date: start, items: items).wording
		#expect(wording.title == .combined(.followedTopics, storyCount: 3))
		#expect(wording.headline == .topics(["Economy", "Elections", "Health"]))
		#expect(wording.detail == .headline("Headline b"))
	}

	@Test func combinedWithoutTopics() {
		let wording = StoryNotificationDraft(id: "1", kind: .bigStory, date: start, items: [item("a", sources: 6), item("b", sources: 8)]).wording
		#expect(wording.headline == .headline("Headline b"))
		#expect(wording.detail == .moreStories(1))
	}

	@Test func sourceNames() {
		let one = [StoryNotificationSource(id: "1", name: "Capitol Ledger")]
		#expect(StoryNotificationWording.sourceNamesDetail(one) == .sourceNames(["Capitol Ledger"], moreCount: 0))
		let four = one + [StoryNotificationSource(id: "2", name: "Harbor Standard"), StoryNotificationSource(id: "3", name: nil), StoryNotificationSource(id: "4", name: "Fourth")]
		#expect(StoryNotificationWording.sourceNamesDetail(four) == .sourceNames(["Capitol Ledger", "Harbor Standard"], moreCount: 2))
		#expect(StoryNotificationWording.sourceNamesDetail([StoryNotificationSource(id: "1", name: nil)]) == nil)
	}
}

@Suite struct StoryNotificationStorageTests {

	@Test func recordsArePrunedAndSorted() {
		let old = StoryNotificationRecord(id: "old", kind: .bigStory, date: at(hours: -24 * 31), title: "", headline: "", detail: nil, storyIDs: [])
		let a = StoryNotificationRecord(id: "a", kind: .bigStory, date: at(hours: -2), title: "", headline: "", detail: nil, storyIDs: [])
		let b = StoryNotificationRecord(id: "b", kind: .bigStory, date: at(hours: -1), title: "", headline: "", detail: nil, storyIDs: [])
		#expect(StoryNotificationRecords.pruned([old, a, b], now: start).map(\.id) == ["b", "a"])
		#expect(StoryNotificationRecords.adding([a], to: [b], now: start).map(\.id) == ["b", "a"])
		var seen = a
		seen.isSeen = true
		#expect(StoryNotificationRecords.adding([a], to: [seen], now: start).first?.isSeen == true)
	}

	@Test func archiveRoundTrips() throws {
		var state = seeded()
		_ = evaluate(&state, context([candidate("a", sourceCount: 10)], hours: 0))
		_ = evaluate(&state, context([candidate("a", sourceCount: 10), candidate("b", sourceCount: 10)], hours: 0.5))
		let record = StoryNotificationRecord(id: "r", kind: .bigStory, date: at(hours: 0), title: "Big Story", headline: "H", detail: "6 of your sources are covering this.", storyIDs: ["a"])
		let archive = StoryNotificationArchive(records: [record], state: state)
		let decoded = try StoryNotificationArchive.decoded(from: archive.encoded(), now: at(hours: 1))
		#expect(decoded == archive)
	}

	@Test func corruptArchiveThrows() {
		#expect(throws: (any Error).self) {
			try StoryNotificationArchive.decoded(from: Data("{ not json".utf8), now: start)
		}
	}

	@Test func missingStateFieldsDecodeAsDefaults() throws {
		let data = Data(#"{"version":1,"records":[],"state":{}}"#.utf8)
		let archive = try StoryNotificationArchive.decoded(from: data, now: start)
		#expect(!archive.state.isSeeded)
		#expect(archive.state.cooldowns.isEmpty)
	}

	@Test func goneStoriesAreForgottenAfterThirtyDays() {
		var state = seeded()
		_ = evaluate(&state, context([candidate("a", sourceCount: 10)], hours: 0))
		#expect(state.claims["a"] != nil)
		_ = evaluate(&state, context([], hours: 24 * 10))
		#expect(state.claims["a"] != nil)
		_ = evaluate(&state, context([], hours: 24 * 31))
		#expect(state.claims["a"] == nil)
		#expect(state.observed.isEmpty)
	}
}
