//
//  ReadingModelTests.swift
//  StoryKitTests
//
//  New stories, the visit line, the new-stories count, the dot's scopes, the
//  Saved filter option and saved stories (Technotes/ReadingModel.md).
//

import Foundation
import Testing
import StoryKit

private func date(_ minutes: Double) -> Date {
	referenceDate.addingTimeInterval(minutes * 60)
}

private func story(_ id: String, feeds: [String], hours: Double = 0, articlePrefix: String? = nil) -> Story? {
	let prefix = articlePrefix ?? id
	let members = feeds.enumerated().map { index, feed in
		makeMember("\(prefix)-\(index)", feed: feed, title: id, hours: hours + Double(index) * 0.1)
	}
	return Story(id: id, members: members)
}

private func entries(_ datesByID: [String: Date]) -> StoryListEntries {
	StoryListEntries(enteredAtByStoryID: datesByID)
}

private func nothingOpened(_ storyID: String) -> Bool {
	false
}

@Suite struct StoryListEntriesTests {

	@Test func recordsOnlyStoriesWithoutATime() {
		var list = entries(["a": date(0)])
		let added = list.record(listedStoryIDs: ["a", "b"], now: date(10))
		#expect(added == ["b"])
		#expect(list.enteredAt("a") == date(0))
		#expect(list.enteredAt("b") == date(10))
	}

	@Test func aMergedStoryTakesTheEarliestTimeOfWhatItTookOver() {
		var list = entries(["old1": date(5), "old2": date(2)])
		list.record(listedStoryIDs: ["merged"], now: date(30)) { storyID in
			storyID == "merged" ? ["old1", "old2", "neverListed"] : []
		}
		#expect(list.enteredAt("merged") == date(2))
	}

	@Test func aStoryWithNoListedPredecessorIsNew() {
		var list = entries([:])
		list.record(listedStoryIDs: ["s"], now: date(30)) { _ in ["unknown"] }
		#expect(list.enteredAt("s") == date(30))
	}

	@Test func aStoryThatLeavesTheListKeepsItsTime() {
		var list = entries(["gap": date(1)])
		// The gap closed: it is no longer listed, but the story exists.
		list.record(listedStoryIDs: [], now: date(10))
		let removedAny = list.removeStories(notIn: { $0 == "gap" })
		#expect(!removedAny)
		list.record(listedStoryIDs: ["gap"], now: date(20))
		#expect(list.enteredAt("gap") == date(1))
	}

	@Test func removesStoriesThatNoLongerExist() {
		var list = entries(["a": date(0), "b": date(1)])
		let removedAny = list.removeStories(notIn: { $0 == "a" })
		#expect(removedAny)
		#expect(list.count == 1)
		#expect(list.enteredAt("b") == nil)
	}

	@Test func seededFileMakesNothingNew() {
		let file = StoryListEntriesFile.seeded(listedStoryIDsByList: ["stories": ["a", "b"], "coverageGaps": ["b"]])
		let stories = file.lists["stories"]
		#expect(stories?.enteredAt("a") == .distantPast)
		#expect(!StoryListNewness.isNew(enteredAt: stories?.enteredAt("a"), marker: nil))
		#expect(file.lists["coverageGaps"]?.count == 1)
		#expect(file.version == StoryListEntriesFile.currentVersion)
	}

	@Test func fileRoundTripsThroughJSON() throws {
		let file = StoryListEntriesFile(lists: ["stories": entries(["a": date(3)])])
		let decoded = try JSONDecoder().decode(StoryListEntriesFile.self, from: JSONEncoder().encode(file))
		#expect(decoded == file)
	}
}

@Suite struct StoryListNewnessTests {

	@Test func newMeansEnteredAfterTheMarker() {
		#expect(StoryListNewness.isNew(enteredAt: date(10), marker: date(5)))
		#expect(!StoryListNewness.isNew(enteredAt: date(5), marker: date(5)))
		#expect(!StoryListNewness.isNew(enteredAt: date(1), marker: date(5)))
		#expect(!StoryListNewness.isNew(enteredAt: nil, marker: date(5)))
		// Never visited: everything that entered since the update is new.
		#expect(StoryListNewness.isNew(enteredAt: date(1), marker: nil))
		#expect(!StoryListNewness.isNew(enteredAt: .distantPast, marker: nil))
	}

	@Test func newStoriesKeepListOrderAndSkipOpened() {
		let list = entries(["a": date(10), "b": date(1), "c": date(12), "d": date(11)])
		let result = StoryListNewness.newStoryIDs(orderedStoryIDs: ["c", "a", "b", "d"], entries: list, marker: date(5)) { $0 == "d" }
		#expect(result == ["c", "a"])
	}

	@Test func seenStoryGainingASourceIsNotNew() {
		var list = entries(["a": date(1)])
		// The story gained a source at minute 20; it was already listed, so it keeps its time.
		list.record(listedStoryIDs: ["a"], now: date(20))
		#expect(StoryListNewness.newStoryIDs(orderedStoryIDs: ["a"], entries: list, marker: date(5), openedStoryIDs: nothingOpened).isEmpty)
	}

	@Test func boundaryIsTheFirstSeenStoryAfterTheLastNewOne() {
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: ["n1", "n2", "s1", "s2"], newStoryIDs: ["n1", "n2"]) == "s1")
		// A seen story that gained an article sorts above a new one: the line still goes below every new story.
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: ["s0", "n1", "s1", "s2"], newStoryIDs: ["n1"]) == "s1")
	}

	@Test func noBoundaryWithoutBothNewAndSeen() {
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: ["s1", "s2"], newStoryIDs: []) == nil)
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: ["n1", "n2"], newStoryIDs: ["n1", "n2"]) == nil)
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: [], newStoryIDs: ["gone"]) == nil)
		#expect(StoryListNewness.boundaryStoryID(orderedStoryIDs: ["s1"], newStoryIDs: ["gone"]) == nil)
	}

	@Test func pendingCountsArrivalsSinceTheTopOnlyWhenScrolledDown() {
		let list = entries(["a": date(30), "b": date(31), "c": date(1), "d": date(32)])
		let order = ["d", "b", "a", "c"]
		#expect(StoryListNewness.pendingCount(orderedStoryIDs: order, entries: list, since: date(20), isAtTop: false) { $0 == "d" } == 2)
		#expect(StoryListNewness.pendingCount(orderedStoryIDs: order, entries: list, since: date(20), isAtTop: true, openedStoryIDs: nothingOpened) == 0)
		#expect(StoryListNewness.pendingCount(orderedStoryIDs: order, entries: list, since: date(31), isAtTop: false, openedStoryIDs: nothingOpened) == 1)
	}

	@Test func dotUnderEachScope() {
		let list = entries(["filteredOut": date(10), "listed": date(1), "topic": date(11)])
		let listed = ["listed"]
		let all = ["topic", "filteredOut", "listed"]
		let followed: (String) -> Bool = { $0 == "topic" }
		let marker = date(5)

		#expect(!StoryListNewness.hasNewStories(scope: .currentFilter, listedStoryIDs: listed, allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: nothingOpened, hasFollowedTopic: followed))
		#expect(StoryListNewness.hasNewStories(scope: .followedTopics, listedStoryIDs: listed, allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: nothingOpened, hasFollowedTopic: followed))
		#expect(StoryListNewness.hasNewStories(scope: .allStories, listedStoryIDs: listed, allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: nothingOpened, hasFollowedTopic: followed))

		// The followed-topic story opened: only the filtered-out one is new.
		let opened: (String) -> Bool = { $0 == "topic" }
		#expect(!StoryListNewness.hasNewStories(scope: .followedTopics, listedStoryIDs: listed, allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: opened, hasFollowedTopic: followed))
		#expect(StoryListNewness.hasNewStories(scope: .allStories, listedStoryIDs: listed, allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: opened, hasFollowedTopic: followed))

		// The filter changed to list the new story: Current Filter follows at once.
		#expect(StoryListNewness.hasNewStories(scope: .currentFilter, listedStoryIDs: ["filteredOut", "listed"], allStoryIDs: all, entries: list, marker: marker, openedStoryIDs: nothingOpened, hasFollowedTopic: followed))
		// The marker moved past everything: no dot anywhere.
		for scope in StoryDotScope.allCases {
			#expect(!StoryListNewness.hasNewStories(scope: scope, listedStoryIDs: all, allStoryIDs: all, entries: list, marker: date(60), openedStoryIDs: nothingOpened, hasFollowedTopic: followed))
		}
	}

	@Test func dotScopeRawValuesAreStable() {
		#expect(StoryDotScope.allCases == [.currentFilter, .followedTopics, .allStories])
		#expect(StoryDotScope.currentFilter.rawValue == "currentFilter")
		#expect(StoryDotScope.followedTopics.rawValue == "followedTopics")
		#expect(StoryDotScope.allStories.rawValue == "allStories")
		#expect(StoryDotScope.standard == .currentFilter)
	}
}

@Suite struct SavedFilterTests {

	private let calendar = Calendar(identifier: .gregorian)

	@Test func savedListsOnlySavedStories() {
		let stories = [story("a", feeds: ["f1", "f2"]), story("b", feeds: ["f1", "f2"]), story("c", feeds: ["f1", "f2"])].compactMap { $0 }
		let result = StoryListFilter.saved.filteredStories(stories, topicIDsByStoryID: [:], followedTopicIDs: [], savedStoryIDs: ["c", "a", "elsewhere"], now: referenceDate, calendar: calendar)
		#expect(result.map(\.id) == ["a", "c"])
	}

	@Test func savedWithNothingSavedIsEmpty() {
		let stories = [story("a", feeds: ["f1", "f2"])].compactMap { $0 }
		#expect(StoryListFilter.saved.filteredStories(stories, topicIDsByStoryID: [:], followedTopicIDs: [], savedStoryIDs: [], now: referenceDate, calendar: calendar).isEmpty)
	}

	@Test func savedCombinesWithTopics() {
		let stories = [story("a", feeds: ["f1", "f2"]), story("b", feeds: ["f1", "f2"])].compactMap { $0 }
		let filter: StoryListFilter = [.saved, .followedTopics]
		let result = filter.filteredStories(stories, topicIDsByStoryID: ["a": ["t"], "b": ["t"]], followedTopicIDs: ["t"], savedStoryIDs: ["b"], now: referenceDate, calendar: calendar)
		#expect(result.map(\.id) == ["b"])
	}

	@Test func theOlderCallIgnoresSaved() {
		let stories = [story("a", feeds: ["f1", "f2"])].compactMap { $0 }
		#expect(StoryListFilter.saved.filteredStories(stories, topicIDsByStoryID: [:], followedTopicIDs: [], now: referenceDate, calendar: calendar).map(\.id) == ["a"])
	}

	@Test func retentionTrimsOnlyTheOldTail() {
		let stories = [story("new", feeds: ["f1"], hours: 0), story("mid", feeds: ["f1"], hours: -100), story("old", feeds: ["f1"], hours: -1000)].compactMap { $0 }
		let cutoff = referenceDate.addingTimeInterval(-200 * 60 * 60)
		#expect(StoryRetention.storiesEndingOnOrAfter(cutoff, in: stories).map(\.id) == ["new", "mid"])
		#expect(StoryRetention.storiesEndingOnOrAfter(.distantPast, in: stories).count == 3)
		#expect(StoryRetention.storiesEndingOnOrAfter(.distantFuture, in: stories).isEmpty)
		#expect(StoryRetention.storiesEndingOnOrAfter(cutoff, in: []).isEmpty)
	}
}

@Suite struct SavedStoriesStateTests {

	private func savedState(_ story: Story, starring articleKey: ArticleKey, forSave: Bool = true, at minutes: Double = 0) -> SavedStoriesState {
		var state = SavedStoriesState()
		state.save(story, starredArticleKeys: [articleKey], articleKeysStarredForSave: forSave ? [articleKey] : [], now: date(minutes))
		return state
	}

	@Test func savingRecordsTheStarAndTheSources() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		let state = savedState(saved, starring: key("s-1"))
		let record = try #require(state.record(forStoryID: "s"))
		#expect(state.isSaved(storyID: "s"))
		#expect(record.starredArticleKeys == [key("s-1")])
		#expect(record.articleKeysStarredForSave == [key("s-1")])
		#expect(record.seenSourceIDs == ["f1", "f2"])
		#expect(!record.hasUpdate(saved))
		#expect(state.storyID(starredFor: key("s-1")) == "s")
		#expect(state.storyID(starredFor: key("s-0")) == nil)
	}

	@Test func anArticleStarredBeforeTheSaveStaysStarred() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"), forSave: false)
		let unsaved = state.unsave(storyID: "s")
		let record = try #require(unsaved)
		#expect(record.articleKeysStarredForSave.isEmpty)
		#expect(!state.isSaved(storyID: "s"))
	}

	@Test func savingAgainAddsTheStarWithoutChangingTheRest() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"))
		state.setNotifiesOfUpdates(true, storyID: "s")
		let changedBySecondSave = state.save(saved, starredArticleKeys: [key("s-0")], articleKeysStarredForSave: [], now: date(50))
		#expect(changedBySecondSave)
		let record = try #require(state.record(forStoryID: "s"))
		#expect(record.starredArticleKeys == [key("s-0"), key("s-1")])
		#expect(record.notifiesOfUpdates)
		#expect(record.savedAt == date(0))
		let changedByThirdSave = state.save(saved, starredArticleKeys: [key("s-0")], articleKeysStarredForSave: [], now: date(60))
		#expect(!changedByThirdSave)
	}

	@Test func aNewSourceIsAnUpdateUntilOpened() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"))
		// The story gains an article from f3 (same IDs, one more member), and another from f1.
		let grown = try #require(story("s", feeds: ["f1", "f2", "f3", "f1"]))
		let changed = state.update(storyWithID: { $0 == "s" ? grown : nil }, storyContaining: { _ in nil }, now: date(30))
		#expect(changed)
		let record = try #require(state.record(forStoryID: "s"))
		#expect(record.hasUpdate(grown))
		#expect(record.sourceIDs(firstSeenAfter: date(10)) == ["f3"])
		#expect(record.sourceIDs(firstSeenAfter: date(30)).isEmpty)
		let markedSeen = state.markSeen(grown)
		#expect(markedSeen)
		#expect(state.record(forStoryID: "s")?.hasUpdate(grown) == false)
		let markedSeenAgain = state.markSeen(grown)
		#expect(!markedSeenAgain)
	}

	@Test func anotherArticleFromAKnownSourceIsNotAnUpdate() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		let state = savedState(saved, starring: key("s-1"))
		let grown = try #require(story("s", feeds: ["f1", "f2", "f2"]))
		#expect(state.record(forStoryID: "s")?.hasUpdate(grown) == false)
	}

	@Test func theSaveFollowsAMergedStory() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"))
		// "s" was absorbed by "t", which now holds s's articles.
		let survivor = try #require(Story(id: "t", members: saved.members + [makeMember("t-0", feed: "f3", title: "t", hours: 1)]))
		let changed = state.update(storyWithID: { $0 == "t" ? survivor : nil }, storyContaining: { survivor.contains($0) ? survivor : nil }, now: date(40))
		#expect(changed)
		#expect(!state.isSaved(storyID: "s"))
		let record = try #require(state.record(forStoryID: "t"))
		#expect(record.starredArticleKeys == [key("s-1")])
		#expect(record.hasUpdate(survivor))
		#expect(state.storyID(starredFor: key("s-1")) == "t")
	}

	@Test func twoSavesThatMergeBecomeOne() throws {
		let first = try #require(story("a", feeds: ["f1", "f2"]))
		let second = try #require(story("b", feeds: ["f2", "f3"]))
		var state = SavedStoriesState()
		state.save(first, starredArticleKeys: [key("a-1")], articleKeysStarredForSave: [key("a-1")], now: date(5))
		state.save(second, starredArticleKeys: [key("b-1")], articleKeysStarredForSave: [], now: date(1))
		state.setNotifiesOfUpdates(true, storyID: "b")
		let merged = try #require(Story(id: "a", members: first.members + second.members))
		state.update(storyWithID: { $0 == "a" ? merged : nil }, storyContaining: { merged.contains($0) ? merged : nil }, now: date(9))
		#expect(state.savedStoryIDs == ["a"])
		let record = try #require(state.record(forStoryID: "a"))
		#expect(record.starredArticleKeys == [key("a-1"), key("b-1")])
		#expect(record.articleKeysStarredForSave == [key("a-1")])
		#expect(record.notifiesOfUpdates)
		#expect(record.savedAt == date(1))
		// Sources seen in both saves only.
		#expect(record.seenSourceIDs == ["f2"])
	}

	@Test func aSaveWhoseStoryIsGoneIsKept() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"))
		let changed = state.update(storyWithID: { _ in nil }, storyContaining: { _ in nil }, now: date(5))
		#expect(!changed)
		#expect(state.isSaved(storyID: "s"))
	}

	@Test func theSaveStaysWithTheStoryWhenItsLeadChanges() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		var state = savedState(saved, starring: key("s-1"))
		// A newer article becomes the lead; the save and its star stay as they were.
		let grown = try #require(Story(id: "s", members: saved.members + [makeMember("s-new", feed: "f1", title: "s", hours: 5)]))
		state.update(storyWithID: { $0 == "s" ? grown : nil }, storyContaining: { _ in nil }, now: date(5))
		#expect(state.isSaved(storyID: "s"))
		#expect(state.record(forStoryID: "s")?.starredArticleKeys == [key("s-1")])
	}

	@Test func notifyOnlyWhileSaved() {
		var state = SavedStoriesState()
		let changed = state.setNotifiesOfUpdates(true, storyID: "nothing")
		#expect(!changed)
	}

	@Test func stateRoundTripsThroughJSON() throws {
		let saved = try #require(story("s", feeds: ["f1", "f2"]))
		let state = savedState(saved, starring: key("s-1"))
		let decoded = try JSONDecoder().decode(SavedStoriesState.self, from: JSONEncoder().encode(state))
		#expect(decoded == state)
	}
}
